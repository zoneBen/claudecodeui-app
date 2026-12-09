import 'dart:async';

import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/chat_message.dart';
import 'package:cloudcli_mobile/models/project.dart';
import 'package:cloudcli_mobile/screens/session_sheet.dart';
import 'package:cloudcli_mobile/services/chat_socket.dart';
import 'package:cloudcli_mobile/state/chat_controller.dart';
import 'package:cloudcli_mobile/widgets/chat_composer.dart';
import 'package:cloudcli_mobile/widgets/chat_message_view.dart';
import 'package:cloudcli_mobile/widgets/empty_state.dart';
import 'package:cloudcli_mobile/widgets/live_progress.dart';
import 'package:cloudcli_mobile/widgets/permission_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.project, this.initialSession});

  final Project project;
  final ProjectSession? initialSession;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatController _controller;
  final _scrollController = ScrollController();
  final _composerController = TextEditingController();

  int _lastMessageCount = 0;
  int _lastTextLength = 0;
  int _lastPermissionCount = 0;
  bool _forceScroll = false;
  bool _permissionSheetOpen = false;

  @override
  void initState() {
    super.initState();
    _controller = ChatController(
      context.read<ApiClient>(),
      widget.initialSession?.provider ??
          (widget.project.sessions.isEmpty
              ? 'claude'
              : widget.project.sessions.first.provider),
      project: widget.project,
    );
    _controller.addListener(_onChatChanged);
    _controller.start();

    final initialSession = widget.initialSession;
    if (initialSession != null) {
      _forceScroll = true;
      unawaited(
        _controller.openSession(
          initialSession.id,
          sessionProvider: initialSession.provider,
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChatChanged);
    _controller.dispose();
    _scrollController.dispose();
    _composerController.dispose();
    super.dispose();
  }

  void _onChatChanged() {
    final permissionCount = _controller.permissions.length;
    if (permissionCount > 0 && _lastPermissionCount == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_openPermissionSheet());
        }
      });
    }
    _lastPermissionCount = permissionCount;

    final messages = _controller.messages;
    final count = messages.length;
    final textLength = messages.isEmpty ? 0 : messages.last.text.length;
    if (count == _lastMessageCount && textLength == _lastTextLength) {
      return;
    }
    _lastMessageCount = count;
    _lastTextLength = textLength;
    _scheduleScroll(force: _forceScroll);
    _forceScroll = false;
  }

  Future<void> _openPermissionSheet() async {
    if (_permissionSheetOpen || !mounted) {
      return;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    _permissionSheetOpen = true;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => PermissionSheet(controller: _controller),
    );

    _permissionSheetOpen = false;
  }

  void _scheduleScroll({required bool force}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      final position = _scrollController.position;
      final distance = position.maxScrollExtent - position.pixels;
      if (!force && distance > 180) {
        return;
      }
      unawaited(
        _scrollController.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  Future<void> _send() async {
    final text = _composerController.text;
    if (text.trim().isEmpty) {
      return;
    }
    _forceScroll = true;
    final accepted = await _controller.sendMessage(text);
    if (!mounted) {
      return;
    }
    if (accepted) {
      _composerController.clear();
    }
  }

  Future<void> _showSessions() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) {
        return FractionallySizedBox(
          heightFactor: 0.86,
          child: SessionSheet(
            api: context.read<ApiClient>(),
            project: widget.project,
            currentSessionId: _controller.sessionId,
            currentProvider: _controller.provider,
            onSelect: (session) {
              Navigator.of(sheetContext).pop();
              _resetScrollTracking(force: true);
              unawaited(
                _controller.openSession(
                  session.id,
                  sessionProvider: session.provider,
                ),
              );
            },
            onNewConversation: (provider) {
              Navigator.of(sheetContext).pop();
              unawaited(_startNewConversation(provider));
            },
          ),
        );
      },
    );
  }

  Future<void> _startNewConversation(String provider) async {
    if (_controller.isProcessing) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('开始新对话？'),
            content: const Text('当前对话仍在运行，切换后它会在服务器上继续，之后可从历史会话回到这里。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('开始新对话'),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }
    _controller.newConversation(nextProvider: provider);
    _composerController.clear();
    _resetScrollTracking(force: true);
  }

  void _resetScrollTracking({required bool force}) {
    _lastMessageCount = 0;
    _lastTextLength = 0;
    _forceScroll = force;
  }

  void _resumeRecentSession() {
    final sessions = widget.project.sessions;
    if (sessions.isEmpty) {
      return;
    }
    final session = sessions.first;
    _resetScrollTracking(force: true);
    unawaited(
      _controller.openSession(session.id, sessionProvider: session.provider),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final messages = _controller.messages;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.project.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    _StatusDot(color: _statusColor(scheme)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _statusLabel(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '历史会话',
                onPressed: _showSessions,
                icon: const Icon(Icons.forum_outlined),
              ),
              IconButton(
                tooltip: '新对话',
                onPressed: () =>
                    unawaited(_startNewConversation(_controller.provider)),
                icon: const Icon(Icons.add_comment_outlined),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: Column(
            children: [
              if (_controller.socketStatus == SocketStatus.disconnected)
                _ReconnectBanner(onRetry: _controller.retryConnection),
              Expanded(child: _buildTranscript(messages)),
              if (_controller.error != null)
                _ErrorBanner(
                  message: _controller.error!,
                  onDismiss: _controller.clearError,
                ),
              if (_controller.permissions.isNotEmpty)
                _PermissionBar(
                  count: _controller.permissions.length,
                  onTap: () => unawaited(_openPermissionSheet()),
                ),
              LiveProgressPanel(
                isProcessing: _controller.isProcessing,
                statusText: _controller.statusText,
                startedAt: _controller.processingStartedAt,
                backgroundTasks: _controller.backgroundTasks,
                onAbort: _controller.abort,
              ),
              ChatComposer(
                controller: _composerController,
                isProcessing: _controller.isProcessing,
                onSend: () => unawaited(_send()),
                onAbort: _controller.abort,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTranscript(List<ChatMessage> messages) {
    if (_controller.loadingHistory && messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (messages.isEmpty) {
      return EmptyState(
        icon: Icons.terminal_rounded,
        title: _controller.hasSession ? '会话已就绪' : '开始新的对话',
        message: _controller.permissionMode == 'bypassPermissions'
            ? '代理会在 ${widget.project.fullPath} 中工作。'
                  '新会话默认使用无限制模式，命令会自动执行。'
            : '代理会在 ${widget.project.fullPath} 中工作，'
                  '你可以随时查看工具调用与运行进度。',
        action: widget.project.sessions.isEmpty || _controller.hasSession
            ? null
            : OutlinedButton.icon(
                onPressed: _resumeRecentSession,
                icon: const Icon(Icons.history),
                label: const Text('继续最近的会话'),
              ),
      );
    }

    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: messages.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        return ChatMessageView(message: messages[index]);
      },
    );
  }

  String _statusLabel() {
    switch (_controller.socketStatus) {
      case SocketStatus.idle:
      case SocketStatus.connecting:
        return '正在连接实时通道…';
      case SocketStatus.disconnected:
        return '实时连接已断开';
      case SocketStatus.connected:
        final parts = <String>[
          _controller.isProcessing ? '正在处理' : '已连接',
          providerLabel(_controller.provider),
          if (_controller.permissionMode == 'bypassPermissions') '无限制模式',
        ];
        final sessionId = _controller.sessionId;
        if (sessionId != null) {
          parts.add('会话 ${shortSessionId(sessionId)}');
        }
        return parts.join(' · ');
    }
  }

  Color _statusColor(ColorScheme scheme) {
    switch (_controller.socketStatus) {
      case SocketStatus.idle:
      case SocketStatus.connecting:
        return scheme.secondary;
      case SocketStatus.disconnected:
        return scheme.error;
      case SocketStatus.connected:
        return _controller.isProcessing ? scheme.secondary : scheme.primary;
    }
  }
}

class _PermissionBar extends StatelessWidget {
  const _PermissionBar({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: scheme.secondary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.secondary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, size: 18, color: scheme.secondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$count 个工具请求等待确认',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(onPressed: onTap, child: const Text('处理')),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _ReconnectBanner extends StatelessWidget {
  const _ReconnectBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.errorContainer,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 16,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '实时连接已断开，正在自动重连…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
                height: 1.4,
              ),
            ),
          ),
          IconButton(
            tooltip: '关闭',
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            icon: Icon(Icons.close, size: 18, color: scheme.onErrorContainer),
          ),
        ],
      ),
    );
  }
}
