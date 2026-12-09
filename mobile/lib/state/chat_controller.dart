import 'dart:async';

import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/chat_history.dart';
import 'package:cloudcli_mobile/models/chat_message.dart';
import 'package:cloudcli_mobile/models/permission_request.dart';
import 'package:cloudcli_mobile/models/project.dart';
import 'package:cloudcli_mobile/services/chat_socket.dart';
import 'package:cloudcli_mobile/state/chat_transcript.dart';
import 'package:cloudcli_mobile/state/permission_source.dart';
import 'package:flutter/foundation.dart';

/// Drives one conversation: history, live `/ws` events, sending, and progress.
///
/// The controller deliberately mirrors the server's unified envelope rather
/// than provider-specific shapes, so switching the provider only changes the
/// `provider` string sent when a new session is allocated.
class ChatController extends ChangeNotifier implements PermissionSource {
  ChatController(
    this._api,
    this._provider, {
    required this.project,
    this.onSessionCreated,
  }) {
    _socket = ChatSocket(
      buildUrl: () => chatSocketUri(_api.baseUrl, _api.token ?? ''),
      onEvent: _onEvent,
      onStatusChanged: _onSocketStatus,
      onConnected: _onSocketConnected,
    );
  }

  final ApiClient _api;
  final Project project;
  final void Function(String sessionId, String provider)? onSessionCreated;

  late final ChatSocket _socket;

  final ChatTranscript _transcript = ChatTranscript();
  final List<PermissionRequest> _permissions = [];
  final Map<String, String> _backgroundTasks = {};

  String? _sessionId;
  String _provider;
  String? _model;
  String? _effort;
  // New conversations run unrestricted by default. Existing sessions replace
  // this with the mode recorded on their row.
  String? _permissionMode = 'bypassPermissions';
  String? _statusText;
  String? _error;
  DateTime? _processingStartedAt;
  int _lastSeq = 0;
  bool _isProcessing = false;
  bool _loadingHistory = false;
  bool _historyLoaded = false;
  bool _disposed = false;
  SocketStatus _socketStatus = SocketStatus.idle;
  Timer? _streamFlushTimer;

  String? get sessionId => _sessionId;
  String get provider => _provider;
  bool get isProcessing => _isProcessing;
  bool get loadingHistory => _loadingHistory;
  bool get historyLoaded => _historyLoaded;
  bool get isConnected => _socket.isConnected;
  SocketStatus get socketStatus => _socketStatus;
  String? get statusText => _statusText;
  String? get error => _error;
  String? get permissionMode => _permissionMode;
  DateTime? get processingStartedAt => _processingStartedAt;
  int get lastSeq => _lastSeq;
  bool get hasSession => _sessionId != null;

  @override
  List<PermissionRequest> get permissions => List.unmodifiable(_permissions);

  List<String> get backgroundTasks =>
      List.unmodifiable(_backgroundTasks.values);

  /// The transcript, merged from persisted history and live events.
  List<ChatMessage> get messages => _transcript.messages;

  void start() {
    unawaited(_socket.connect());
    unawaited(_loadProjectSelection());
  }

  /// Opens an existing session and attaches its live stream.
  Future<void> openSession(String id, {String? sessionProvider}) async {
    final changed = _sessionId != id;
    _sessionId = id;
    if (sessionProvider != null && sessionProvider.isNotEmpty) {
      _provider = sessionProvider;
    }
    if (changed) {
      _transcript.clear();
      _permissions.clear();
      _backgroundTasks.clear();
      _historyLoaded = false;
      _lastSeq = 0;
      _isProcessing = false;
      _processingStartedAt = null;
      _statusText = null;
      _error = null;
      _model = null;
      _effort = null;
      _permissionMode = null;
    }

    _notify();
    final wasConnected = _socket.isConnected;
    await Future.wait<void>([_loadHistory(), _loadSessionSelection(id)]);
    try {
      await _socket.ensureConnected();
      // A connection opened by ensureConnected() subscribes from its own
      // onConnected callback; subscribing here too would replay the same
      // run twice and duplicate streamed text.
      if (wasConnected) {
        _subscribe();
      }
    } on StateError {
      // History is still usable while the socket retries in the background.
    }
  }

  /// Starts an empty conversation with the same project.
  void newConversation({String? nextProvider}) {
    _sessionId = null;
    if (nextProvider != null && nextProvider.isNotEmpty) {
      _provider = nextProvider;
    }
    _transcript.clear();
    _permissions.clear();
    _backgroundTasks.clear();
    _historyLoaded = false;
    _lastSeq = 0;
    _isProcessing = false;
    _processingStartedAt = null;
    _statusText = null;
    _error = null;
    _model = null;
    _effort = null;
    _permissionMode = 'bypassPermissions';
    _notify();
    unawaited(_loadProjectSelection());
  }

  /// Allocates a session on first send, then streams the turn.
  Future<bool> sendMessage(String rawText) async {
    final content = rawText.trim();
    if (content.isEmpty || _isProcessing) {
      return false;
    }

    _error = null;
    _isProcessing = true;
    _processingStartedAt = DateTime.now();
    _transcript.clearLive();
    _statusText = _sessionId == null ? '正在创建会话…' : '正在发送…';
    final optimistic = _transcript.appendUserText(content);
    _notify();

    var delivered = false;
    try {
      await _socket.ensureConnected();

      if (_sessionId == null) {
        final response = await _api.postJson(
          '/api/providers/sessions',
          body: {
            'provider': _provider,
            'projectPath': project.fullPath,
            'initialMessage': content,
            ..._sendOptions(),
          },
        );
        final data = _unwrapData(response);
        final sessionId = data['sessionId']?.toString() ?? '';
        if (sessionId.isEmpty) {
          throw const ApiException(
            code: 'SESSION_CREATE_FAILED',
            message: '服务器未返回会话 ID',
          );
        }
        _sessionId = sessionId;
        _lastSeq = 0;
        onSessionCreated?.call(sessionId, _provider);
      }

      _socket.send({
        'type': 'chat.send',
        'sessionId': _sessionId,
        'content': content,
        'options': _sendOptions(),
      });
      delivered = true;
      _statusText = null;
      _notify();
      return true;
    } on ApiException catch (error) {
      _failSend(error.message, optimisticId: delivered ? null : optimistic.id);
      return false;
    } on StateError catch (error) {
      _failSend(
        '无法连接实时通道：${error.message}',
        optimisticId: delivered ? null : optimistic.id,
      );
      return false;
    } on Exception catch (error) {
      _failSend('发送失败：$error', optimisticId: delivered ? null : optimistic.id);
      return false;
    }
  }

  Map<String, dynamic> _sendOptions() {
    return <String, dynamic>{
      if (_model != null) 'model': _model,
      if (_effort != null) 'effort': _effort,
      if (_permissionMode != null) 'permissionMode': _permissionMode,
    };
  }

  void abort() {
    final sessionId = _sessionId;
    if (sessionId == null) {
      return;
    }
    if (!_socket.isConnected) {
      _error = '连接已断开，无法停止当前运行';
      _notify();
      return;
    }
    _statusText = '正在停止…';
    _notify();
    try {
      _socket.send({'type': 'chat.abort', 'sessionId': sessionId});
    } on StateError catch (error) {
      _error = error.message;
      _notify();
    }
  }

  @override
  void respondPermission(
    PermissionRequest request, {
    required bool allow,
    Object? updatedInput,
    String? message,
    String? rememberEntry,
  }) {
    if (!_socket.isConnected) {
      _error = '连接已断开，无法提交权限决定';
      _notify();
      return;
    }
    try {
      final payload = <String, dynamic>{
        'type': 'chat.permission-response',
        'requestId': request.requestId,
        'allow': allow,
      };
      if (updatedInput != null) {
        payload['updatedInput'] = updatedInput;
      }
      if (message != null) {
        payload['message'] = message;
      } else if (!allow) {
        payload['message'] = '用户拒绝了该工具调用';
      }
      if (rememberEntry != null) {
        payload['rememberEntry'] = rememberEntry;
      }
      _socket.send(payload);
      _permissions.removeWhere((item) => item.requestId == request.requestId);
      _notify();
    } on StateError catch (error) {
      _error = error.message;
      _notify();
    }
  }

  void retryConnection() {
    unawaited(_socket.connect());
  }

  void clearError() {
    if (_error == null) {
      return;
    }
    _error = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _streamFlushTimer?.cancel();
    _streamFlushTimer = null;
    _socket.dispose();
    super.dispose();
  }

  Future<void> _loadHistory({bool showSpinner = true}) async {
    final sessionId = _sessionId;
    if (sessionId == null) {
      return;
    }

    if (showSpinner) {
      _loadingHistory = true;
      _notify();
    }

    try {
      final response = await _api.getJson(
        '/api/providers/sessions/$sessionId/messages',
        query: const {'limit': '200'},
      );
      if (_disposed || _sessionId != sessionId) {
        return;
      }
      final data = _unwrapData(response);
      final rawMessages = data['messages'];
      final parsed = rawMessages is List
          ? ChatHistoryParser.parse(rawMessages)
          : <ChatMessage>[];
      _transcript.replaceHistory(parsed);
      _historyLoaded = true;
    } on ApiException catch (error) {
      if (!_disposed && _sessionId == sessionId) {
        _error = error.message;
      }
    } finally {
      if (!_disposed && _sessionId == sessionId) {
        _loadingHistory = false;
        _notify();
      }
    }
  }

  Future<void> _loadProjectSelection() async {
    final targetProvider = _provider;
    final targetSession = _sessionId;
    try {
      final response = await _api.getJson(
        '/api/providers/$targetProvider/project-selection',
        query: {'workspacePath': project.fullPath},
      );
      if (_disposed ||
          _sessionId != targetSession ||
          _provider != targetProvider) {
        return;
      }
      final data = _unwrapData(response);
      _model = _readNullableString(data['model']);
      _effort = _readNullableString(data['effort']);
      // New conversations stay in unrestricted mode even when the project's
      // last session used a more restrictive one.
      _notify();
    } on ApiException {
      // Defaults are fine when the project has no recorded selection.
    }
  }

  Future<void> _loadSessionSelection(String sessionId) async {
    final targetProvider = _provider;
    try {
      final response = await _api.getJson(
        '/api/providers/$targetProvider/sessions/$sessionId/active-model',
      );
      if (_disposed || _sessionId != sessionId || _provider != targetProvider) {
        return;
      }
      final data = _unwrapData(response);
      _model = _readNullableString(data['model']);
      _effort = _readNullableString(data['effort']);
      _permissionMode = _readNullableString(data['permissionMode']);
      _notify();
    } on ApiException {
      // Older servers or providers without a selection keep the defaults.
    }
  }

  Future<void> _refreshHistoryAfterRun() async {
    final sessionId = _sessionId;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (_disposed || sessionId == null || _sessionId != sessionId) {
      return;
    }
    if (_isProcessing) {
      return;
    }
    await _loadHistory(showSpinner: false);
  }

  void _subscribe() {
    final sessionId = _sessionId;
    if (sessionId == null || !_socket.isConnected) {
      return;
    }
    try {
      _socket.send({
        'type': 'chat.subscribe',
        'sessions': [
          {'sessionId': sessionId, 'lastSeq': _lastSeq},
        ],
      });
    } on StateError {
      // The reconnect path subscribes again.
    }
  }

  void _onSocketStatus(SocketStatus status) {
    if (_disposed) {
      return;
    }
    _socketStatus = status;
    _notify();
  }

  void _onSocketConnected(bool isReconnect) {
    if (_disposed) {
      return;
    }
    _socketStatus = SocketStatus.connected;
    _subscribe();
    _notify();
  }

  void _onEvent(Map<String, dynamic> event) {
    if (_disposed) {
      return;
    }

    final kind = event['kind']?.toString() ?? '';
    if (kind.isEmpty) {
      return;
    }

    final eventSessionId = event['sessionId']?.toString() ?? '';
    final currentSessionId = _sessionId;
    if (eventSessionId.isNotEmpty &&
        currentSessionId != null &&
        eventSessionId != currentSessionId) {
      return;
    }

    final seq = event['seq'];
    if (seq is num) {
      final value = seq.toInt();
      if (value > _lastSeq) {
        _lastSeq = value;
      }
    }

    switch (kind) {
      case 'stream_delta':
        final content = event['content']?.toString() ?? '';
        if (content.isEmpty) {
          return;
        }
        _isProcessing = true;
        _processingStartedAt ??= DateTime.now();
        _transcript.appendLiveDelta(content);
        _scheduleStreamNotify();
        return;
      case 'stream_end':
        _finalizeLiveText();
        _notify();
        return;
      case 'chat_subscribed':
        _handleSubscribed(event);
        _notify();
        return;
      case 'text':
        _handleText(event);
        _notify();
        return;
      case 'tool_use':
        _handleToolUse(event);
        _notify();
        return;
      case 'tool_result':
        _handleToolResult(event);
        _notify();
        return;
      case 'status':
        _handleStatus(event);
        _notify();
        return;
      case 'permission_request':
        _handlePermissionRequest(event);
        _notify();
        return;
      case 'permission_resolved':
      case 'permission_cancelled':
        _removePermission(event['requestId']?.toString() ?? '');
        _notify();
        return;
      case 'complete':
        _handleComplete(event);
        _notify();
        return;
      case 'error':
        final content =
            event['content']?.toString() ??
            event['text']?.toString() ??
            '运行过程中发生错误';
        _transcript.appendError(content);
        _notify();
        return;
      case 'protocol_error':
        _handleProtocolError(event);
        _notify();
        return;
      case 'task_status':
        _handleTaskStatus(event);
        _notify();
        return;
      case 'thinking':
      case 'side_question':
      case 'session_created':
      case 'session_upserted':
      case 'loading_progress':
      case 'history_truncated':
      case 'scheduled_messages_changed':
        return;
      default:
        return;
    }
  }

  void _handleSubscribed(Map<String, dynamic> event) {
    final wasProcessing = _isProcessing;
    _isProcessing = event['isProcessing'] == true;
    if (_isProcessing) {
      _processingStartedAt ??= DateTime.now();
    } else {
      _processingStartedAt = null;
      _statusText = null;
      if (wasProcessing) {
        // The run ended while this socket was away, so its terminal event was
        // missed. Settle the streamed text and reconcile with the transcript.
        _finalizeLiveText();
        unawaited(_refreshHistoryAfterRun());
      }
    }

    _permissions.clear();
    final pending = event['pendingPermissions'];
    if (pending is List) {
      for (final entry in pending) {
        if (entry is Map) {
          final request = PermissionRequest.fromJson(
            Map<String, dynamic>.from(entry),
          );
          if (request.requestId.isNotEmpty &&
              !_permissions.any(
                (item) => item.requestId == request.requestId,
              )) {
            _permissions.add(request);
          }
        }
      }
    }
  }

  void _handleText(Map<String, dynamic> event) {
    final content = event['content']?.toString() ?? '';
    if (content.trim().isEmpty) {
      return;
    }
    final role = event['role']?.toString();
    final id = _readEventId(event);
    if (role == 'user') {
      _transcript.appendUserText(content, id: id);
      return;
    }
    if (role == 'assistant') {
      _transcript.appendAssistantText(content, id: id);
    }
  }

  void _handleToolUse(Map<String, dynamic> event) {
    final toolName = event['toolName']?.toString() ?? '工具';
    final toolId = event['toolId']?.toString() ?? '';
    final input = event['toolInput'];
    final summary = summarizeToolInput(toolName, input);
    _transcript.appendTool(
      id: _readEventId(event),
      toolName: toolName,
      toolId: toolId,
      inputSummary: summary,
    );
    _statusText = summary.isEmpty
        ? '正在执行 $toolName'
        : '正在执行 $toolName · $summary';
  }

  void _handleToolResult(Map<String, dynamic> event) {
    final toolId = event['toolId']?.toString() ?? '';
    final result = readToolResultText(event);
    if (toolId.isNotEmpty) {
      _transcript.markToolDone(toolId, result);
    }
    _statusText = null;
  }

  void _handleStatus(Map<String, dynamic> event) {
    final text = event['text']?.toString() ?? '';
    if (text.isEmpty || text == 'token_budget') {
      return;
    }
    _statusText = text;
    _isProcessing = true;
    _processingStartedAt ??= DateTime.now();
  }

  void _handlePermissionRequest(Map<String, dynamic> event) {
    final request = PermissionRequest.fromJson(event);
    if (request.requestId.isEmpty) {
      return;
    }
    if (!_permissions.any((item) => item.requestId == request.requestId)) {
      _permissions.add(request);
    }
    _isProcessing = true;
    _processingStartedAt ??= DateTime.now();
  }

  void _handleComplete(Map<String, dynamic> event) {
    _finalizeLiveText();
    _isProcessing = false;
    _statusText = null;
    _processingStartedAt = null;
    _permissions.clear();

    final aborted = event['aborted'] == true;
    final success = event['success'] != false;
    if (!success && !aborted) {
      final exitCode = event['exitCode']?.toString() ?? '?';
      _error = '本次运行失败（退出码 $exitCode）';
    }

    unawaited(_refreshHistoryAfterRun());
  }

  void _handleProtocolError(Map<String, dynamic> event) {
    final code = event['code']?.toString() ?? '';
    final text = event['error']?.toString() ?? '请求失败（$code）';
    _error = text;

    if (code == 'NO_ACTIVE_RUN' || code == 'SESSION_NOT_FOUND') {
      _isProcessing = false;
      _statusText = null;
      _processingStartedAt = null;
      _permissions.clear();
    } else if (code == 'RUN_IN_PROGRESS') {
      // The server is running a turn this client thought was idle. Show the
      // stop control so the user can cancel it.
      _isProcessing = true;
      _processingStartedAt ??= DateTime.now();
    }
  }

  void _handleTaskStatus(Map<String, dynamic> event) {
    final taskId = event['taskId']?.toString() ?? '';
    if (taskId.isEmpty) {
      return;
    }
    final status = event['status']?.toString() ?? '';
    final summary = event['summary']?.toString() ?? '';
    final terminal =
        status == 'completed' ||
        status == 'failed' ||
        status == 'stopped' ||
        status == 'cancelled';

    if (terminal) {
      _backgroundTasks.remove(taskId);
      return;
    }
    _backgroundTasks[taskId] = summary.isEmpty
        ? (status.isEmpty ? '后台任务运行中' : '后台任务：$status')
        : oneLine(summary, maxChars: 120);
  }

  void _finalizeLiveText() {
    _streamFlushTimer?.cancel();
    _streamFlushTimer = null;
    _transcript.finalizeLive();
  }

  void _scheduleStreamNotify() {
    _streamFlushTimer ??= Timer(const Duration(milliseconds: 80), () {
      _streamFlushTimer = null;
      _notify();
    });
  }

  void _removePermission(String requestId) {
    if (requestId.isEmpty) {
      return;
    }
    _permissions.removeWhere((item) => item.requestId == requestId);
  }

  void _failSend(String message, {String? optimisticId}) {
    if (optimisticId != null) {
      _transcript.removeById(optimisticId);
    }
    _isProcessing = false;
    _statusText = null;
    _processingStartedAt = null;
    _error = message;
    _notify();
  }

  String? _readNullableString(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Map<String, dynamic> _unwrapData(dynamic response) {
    if (response is Map) {
      final data = response['data'];
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return Map<String, dynamic>.from(response);
    }
    throw const ApiException(
      code: 'INVALID_RESPONSE',
      message: '服务器返回了无法识别的响应',
    );
  }

  String _readEventId(Map<String, dynamic> event) {
    final id = event['id']?.toString() ?? '';
    return id.isEmpty ? _transcript.nextLocalId() : id;
  }

  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }
}
