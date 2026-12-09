import 'dart:async';

import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/project.dart';
import 'package:material_ui/material_ui.dart';

class SessionSheet extends StatefulWidget {
  const SessionSheet({
    super.key,
    required this.api,
    required this.project,
    required this.currentSessionId,
    required this.currentProvider,
    required this.onSelect,
    required this.onNewConversation,
  });

  final ApiClient api;
  final Project project;
  final String? currentSessionId;
  final String currentProvider;
  final void Function(ProjectSession session) onSelect;
  final void Function(String provider) onNewConversation;

  @override
  State<SessionSheet> createState() => _SessionSheetState();
}

class _SessionSheetState extends State<SessionSheet> {
  List<ProjectSession> _sessions = const [];
  List<String> _providers = const ['claude'];
  String _selectedProvider = 'claude';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedProvider = widget.currentProvider;
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait<Object>([
        _fetchSessions(),
        _fetchProviders(),
      ]);
      if (!mounted) {
        return;
      }
      setState(() {
        _sessions = results[0] as List<ProjectSession>;
        final providers = results[1] as List<String>;
        if (providers.isNotEmpty) {
          _providers = providers;
          if (!providers.contains(_selectedProvider)) {
            _selectedProvider = providers.first;
          }
        }
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<List<ProjectSession>> _fetchSessions() async {
    final response = await widget.api.getJson(
      '/api/projects/${widget.project.projectId}/sessions',
      query: const {'limit': '50', 'offset': '0'},
    );
    if (response is! Map) {
      return const [];
    }
    final raw = response['sessions'];
    if (raw is! List) {
      return const [];
    }
    return raw
        .whereType<Map>()
        .map(
          (entry) => ProjectSession.fromJson(Map<String, dynamic>.from(entry)),
        )
        .where((session) => session.id.isNotEmpty)
        .toList();
  }

  Future<List<String>> _fetchProviders() async {
    try {
      final response = await widget.api.getJson('/api/providers/capabilities');
      final data = response is Map ? response['data'] : null;
      final providers = data is Map ? data['providers'] : null;
      if (providers is! List) {
        return const ['claude'];
      }
      final ids = providers
          .whereType<Map>()
          .map((entry) => entry['provider']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
      return ids.isEmpty ? const ['claude'] : ids;
    } on ApiException {
      return const ['claude'];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('会话', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        widget.project.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.add_comment_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text('新对话', style: theme.textTheme.titleSmall),
                    ],
                  ),
                  if (_providers.length > 1) ...[
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _providers
                            .map(
                              (provider) => Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(providerLabel(provider)),
                                  selected: provider == _selectedProvider,
                                  onSelected: (_) {
                                    setState(() {
                                      _selectedProvider = provider;
                                    });
                                  },
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () =>
                          widget.onNewConversation(_selectedProvider),
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text('使用 ${providerLabel(_selectedProvider)} 开始'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text('历史会话', style: theme.textTheme.titleSmall),
                const Spacer(),
                Text(
                  '${_sessions.length} 个',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Flexible(child: _buildSessionList(theme)),
        ],
      ),
    );
  }

  Widget _buildSessionList(ThemeData theme) {
    final scheme = theme.colorScheme;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => unawaited(_load()),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_sessions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Text(
          '还没有历史会话，发送第一条消息即可开始。',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      itemCount: _sessions.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        final session = _sessions[index];
        final selected = session.id == widget.currentSessionId;
        return ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          selected: selected,
          selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.4),
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.forum_outlined,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ),
          title: Text(
            session.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          subtitle: Text(
            '${providerLabel(session.provider)} · '
            '${formatRelativeTime(session.lastActivity)}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          trailing: selected
              ? Icon(Icons.check_circle, color: scheme.primary, size: 20)
              : const Icon(Icons.chevron_right, size: 20),
          onTap: () => widget.onSelect(session),
        );
      },
    );
  }
}
