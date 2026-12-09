import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

enum SocketStatus { idle, connecting, connected, disconnected }

/// Small reconnecting wrapper around the `/ws` chat gateway.
///
/// It owns transport concerns only: JSON frames, exponential backoff, and
/// telling the controller when a fresh connection (including a reconnect)
/// is ready to subscribe.
class ChatSocket {
  ChatSocket({
    required this.buildUrl,
    required this.onEvent,
    required this.onStatusChanged,
    required this.onConnected,
  });

  final Uri Function() buildUrl;
  final void Function(Map<String, dynamic> event) onEvent;
  final void Function(SocketStatus status) onStatusChanged;
  final void Function(bool isReconnect) onConnected;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retryTimer;
  SocketStatus _status = SocketStatus.idle;
  bool _connected = false;
  bool _everConnected = false;
  bool _closedByUser = false;
  int _attempt = 0;

  SocketStatus get status => _status;
  bool get isConnected => _connected;

  Future<void> connect() async {
    if (_closedByUser || _connected || _status == SocketStatus.connecting) {
      return;
    }
    _retryTimer?.cancel();
    _retryTimer = null;

    _setStatus(SocketStatus.connecting);

    final channel = WebSocketChannel.connect(buildUrl());
    _channel = channel;

    try {
      await channel.ready.timeout(const Duration(seconds: 12));
    } on Exception {
      if (identical(_channel, channel)) {
        await _dropChannel(channel);
      } else {
        await channel.sink.close();
      }
      return;
    }

    if (_closedByUser || !identical(_channel, channel)) {
      await channel.sink.close();
      return;
    }

    _connected = true;
    _attempt = 0;
    _setStatus(SocketStatus.connected);

    _subscription = channel.stream.listen(
      _handleFrame,
      onError: (Object _) => _handleLoss(channel),
      onDone: () => _handleLoss(channel),
      cancelOnError: false,
    );

    final isReconnect = _everConnected;
    _everConnected = true;
    onConnected(isReconnect);
  }

  /// Waits until the socket is open, starting a connection when needed.
  Future<void> ensureConnected({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (_connected) {
      return;
    }
    if (_status != SocketStatus.connecting) {
      unawaited(connect());
    }

    final deadline = DateTime.now().add(timeout);
    while (!_connected) {
      if (_closedByUser) {
        throw StateError('连接已关闭');
      }
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('无法连接实时通道');
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }

  void send(Map<String, dynamic> frame) {
    final channel = _channel;
    if (!_connected || channel == null) {
      throw StateError('实时连接未建立');
    }
    channel.sink.add(jsonEncode(frame));
  }

  void dispose() {
    _closedByUser = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    final channel = _channel;
    _channel = null;
    _connected = false;
    if (channel != null) {
      unawaited(channel.sink.close());
    }
    _setStatus(SocketStatus.disconnected);
  }

  void _handleFrame(dynamic raw) {
    if (raw is! String) {
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        onEvent(Map<String, dynamic>.from(decoded));
      }
    } on FormatException {
      // A malformed frame is not actionable; the next valid frame still
      // renders. The server reports protocol errors in-band.
    }
  }

  void _handleLoss(WebSocketChannel channel) {
    if (!identical(_channel, channel)) {
      return;
    }
    unawaited(_dropChannel(channel));
  }

  Future<void> _dropChannel(WebSocketChannel channel) async {
    _connected = false;
    _channel = null;
    await _subscription?.cancel();
    _subscription = null;
    await channel.sink.close();
    _setStatus(SocketStatus.disconnected);

    if (!_closedByUser) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_retryTimer != null || _closedByUser) {
      return;
    }
    const delays = <int>[1, 2, 4, 8, 15];
    final index = _attempt.clamp(0, delays.length - 1);
    _attempt++;
    _retryTimer = Timer(Duration(seconds: delays[index]), () {
      _retryTimer = null;
      unawaited(connect());
    });
  }

  void _setStatus(SocketStatus status) {
    if (_status == status) {
      return;
    }
    _status = status;
    onStatusChanged(status);
  }
}
