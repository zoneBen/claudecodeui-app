import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/chat_message.dart';

/// Merges persisted history, live events, and the in-flight stream into the
/// rows the chat renders.
///
/// The server streams both deltas and whole assistant rows, and a refresh can
/// land while a live event is still in memory, so the merge dedupes by id and
/// by text. Keeping that logic here leaves the controller to protocol and
/// lifecycle concerns.
class ChatTranscript {
  final List<ChatMessage> _history = [];
  final List<ChatMessage> _realtime = [];
  String _liveText = '';
  DateTime? _streamStartedAt;
  int _localIdCounter = 0;

  bool get hasLiveText => _liveText.trim().isNotEmpty;
  DateTime? get streamStartedAt => _streamStartedAt;

  List<ChatMessage> get messages {
    final result = <ChatMessage>[..._history];
    final live = _liveText.trim();

    for (final message in _realtime) {
      if (_isDuplicate(result, message, live)) {
        continue;
      }
      result.add(message);
    }

    if (live.isNotEmpty && !_containsAssistantText(result, live)) {
      result.add(
        ChatMessage.assistant(
          id: '__streaming',
          text: _liveText,
          timestamp: _streamStartedAt ?? DateTime.now(),
          isStreaming: true,
        ),
      );
    }

    return List.unmodifiable(result);
  }

  void clear() {
    _history.clear();
    _realtime.clear();
    clearLive();
  }

  void replaceHistory(List<ChatMessage> messages) {
    // The persisted transcript is authoritative: drop the optimistic or
    // steered user bubbles it already contains so they do not render twice.
    final persistedUserTexts = messages
        .where(
          (message) =>
              message.kind == ChatItemKind.text &&
              message.role == ChatRole.user,
        )
        .map((message) => message.text.trim())
        .where((text) => text.isNotEmpty)
        .toSet();
    if (persistedUserTexts.isNotEmpty) {
      _realtime.removeWhere(
        (message) =>
            message.kind == ChatItemKind.text &&
            message.role == ChatRole.user &&
            persistedUserTexts.contains(message.text.trim()),
      );
    }

    _history
      ..clear()
      ..addAll(messages);
  }

  void clearLive() {
    _liveText = '';
    _streamStartedAt = null;
  }

  void appendLiveDelta(String text) {
    _streamStartedAt ??= DateTime.now();
    _liveText += text;
  }

  ChatMessage? finalizeLive() {
    final text = _liveText.trim();
    clearLive();
    if (text.isEmpty) {
      return null;
    }
    final message = ChatMessage.assistant(
      id: nextLocalId(),
      text: text,
      timestamp: DateTime.now(),
    );
    _realtime.add(message);
    return message;
  }

  ChatMessage appendUserText(String text, {String? id}) {
    final message = ChatMessage.user(id: id ?? nextLocalId(), text: text);
    _realtime.add(message);
    return message;
  }

  ChatMessage appendAssistantText(String text, {String? id}) {
    final message = ChatMessage.assistant(id: id ?? nextLocalId(), text: text);
    _realtime.add(message);
    return message;
  }

  ChatMessage appendTool({
    required String toolName,
    required String toolId,
    required String inputSummary,
    String? id,
  }) {
    final message = ChatMessage.tool(
      id: id ?? nextLocalId(),
      toolName: toolName,
      toolId: toolId,
      inputSummary: inputSummary,
    );
    _realtime.add(message);
    return message;
  }

  ChatMessage appendError(String text) {
    final message = ChatMessage.error(id: nextLocalId(), text: text);
    _realtime.add(message);
    return message;
  }

  void removeById(String id) {
    _realtime.removeWhere((item) => item.id == id);
  }

  bool markToolDone(String toolId, String result) {
    for (var index = 0; index < _realtime.length; index++) {
      final message = _realtime[index];
      if (message.kind == ChatItemKind.tool && message.toolId == toolId) {
        _realtime[index] = message.copyWith(
          toolDone: true,
          toolResultSummary: oneLine(result, maxChars: 400),
        );
        return true;
      }
    }
    for (var index = 0; index < _history.length; index++) {
      final message = _history[index];
      if (message.kind == ChatItemKind.tool && message.toolId == toolId) {
        _history[index] = message.copyWith(
          toolDone: true,
          toolResultSummary: oneLine(result, maxChars: 400),
        );
        return true;
      }
    }
    return false;
  }

  String nextLocalId() {
    _localIdCounter++;
    return 'local_${DateTime.now().microsecondsSinceEpoch}_$_localIdCounter';
  }

  bool _isDuplicate(
    List<ChatMessage> existing,
    ChatMessage candidate,
    String live,
  ) {
    if (candidate.id.isNotEmpty &&
        existing.any((message) => message.id == candidate.id)) {
      return true;
    }
    if (candidate.kind != ChatItemKind.text) {
      return false;
    }
    final text = candidate.text.trim();
    if (text.isEmpty) {
      return true;
    }
    if (candidate.role != ChatRole.assistant) {
      return false;
    }
    if (text == live) {
      return true;
    }
    // Only the adjacent row is the same assistant turn echoed a second time
    // (a streamed reply and its persisted row). An identical sentence earlier
    // in the conversation is a legitimate repeat.
    if (existing.isEmpty) {
      return false;
    }
    final last = existing.last;
    return last.kind == ChatItemKind.text &&
        last.role == ChatRole.assistant &&
        last.text.trim() == text;
  }

  bool _containsAssistantText(List<ChatMessage> messages, String text) {
    if (messages.isEmpty) {
      return false;
    }
    final last = messages.last;
    return last.kind == ChatItemKind.text &&
        last.role == ChatRole.assistant &&
        last.text.trim() == text;
  }
}
