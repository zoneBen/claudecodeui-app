import 'dart:async';

import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/project.dart';
import 'package:cloudcli_mobile/screens/chat_screen.dart';
import 'package:cloudcli_mobile/state/auth_controller.dart';
import 'package:cloudcli_mobile/state/projects_controller.dart';
import 'package:cloudcli_mobile/widgets/brand_mark.dart';
import 'package:cloudcli_mobile/widgets/empty_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  late final ProjectsController _controller;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthController>();
    _controller = ProjectsController(
      context.read<ApiClient>(),
      onAuthExpired: () => unawaited(auth.logout()),
    );
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openProject(Project project) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          project: project,
          initialSession: project.sessions.isEmpty
              ? null
              : project.sessions.first,
        ),
      ),
    );
    if (mounted) {
      unawaited(_controller.load());
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('退出登录？'),
          content: const Text('本机保存的登录令牌将被删除。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('退出'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      await context.read<AuthController>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            const BrandMark(size: 34),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('项目'),
                Text(
                  _hostLabel(auth.serverUrl),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () => unawaited(_controller.load()),
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            tooltip: '账户',
            onSelected: (value) {
              if (value == 'logout') {
                unawaited(_confirmLogout());
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      auth.user?.username ?? '已登录',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      auth.serverUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 18),
                    SizedBox(width: 10),
                    Text('退出登录'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final projects = _filteredProjects();
          final hasProjects = _controller.projects.isNotEmpty;

          if (_controller.loading && !_controller.hasLoaded) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!hasProjects && _controller.error != null) {
            return EmptyState(
              icon: Icons.cloud_off_outlined,
              title: '无法加载项目',
              message: _controller.error!,
              action: FilledButton.tonal(
                onPressed: () => unawaited(_controller.load()),
                child: const Text('重试'),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => _controller.load(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (_controller.loading && hasProjects)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                if (_controller.error != null && hasProjects)
                  _InlineError(
                    message: _controller.error!,
                    onRetry: () => unawaited(_controller.load()),
                  ),
                Text('选择一个项目', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  hasProjects
                      ? '${_controller.projects.length} 个工作区 · '
                            '继续最近的对话或开始新的任务'
                      : '服务器上还没有发现项目',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: '搜索项目名称或路径',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清除',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close),
                          ),
                  ),
                ),
                const SizedBox(height: 18),
                if (!hasProjects)
                  EmptyState(
                    icon: Icons.folder_open_outlined,
                    title: '还没有项目',
                    message:
                        '在 CloudCLI 服务器上创建或打开一个项目后，'
                        '下拉刷新即可在这里看到。',
                    action: FilledButton.tonal(
                      onPressed: () => unawaited(_controller.load()),
                      child: const Text('重新加载'),
                    ),
                  )
                else if (projects.isEmpty)
                  EmptyState(
                    icon: Icons.search_off_outlined,
                    title: '没有匹配的项目',
                    message: '换一个关键词试试。',
                  )
                else
                  ...projects.map(
                    (project) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ProjectCard(
                        project: project,
                        onTap: () => unawaited(_openProject(project)),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Project> _filteredProjects() {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return _controller.projects;
    }
    return _controller.projects.where((project) {
      return project.displayName.toLowerCase().contains(query) ||
          project.fullPath.toLowerCase().contains(query);
    }).toList();
  }

  String _hostLabel(String serverUrl) {
    final uri = Uri.tryParse(serverUrl);
    if (uri == null || uri.host.isEmpty) {
      return serverUrl;
    }
    return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project, required this.onTap});

  final Project project;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sessionCount = project.sessionTotal;
    final activity = formatRelativeTime(project.lastActivity);

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.folder_open_rounded,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            project.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (project.isStarred) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.star_rounded,
                            size: 18,
                            color: scheme.secondary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      project.fullPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _MetaChip(
                          icon: Icons.chat_bubble_outline,
                          label: sessionCount == 0
                              ? '暂无会话'
                              : '$sessionCount 个会话',
                        ),
                        if (activity.isNotEmpty)
                          _MetaChip(icon: Icons.schedule, label: activity),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onErrorContainer),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
