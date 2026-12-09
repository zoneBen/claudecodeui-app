import 'dart:async';

import 'package:cloudcli_mobile/core/format.dart';
import 'package:material_ui/material_ui.dart';

class LiveProgressPanel extends StatelessWidget {
  const LiveProgressPanel({
    super.key,
    required this.isProcessing,
    required this.statusText,
    required this.startedAt,
    required this.backgroundTasks,
    required this.onAbort,
  });

  final bool isProcessing;
  final String? statusText;
  final DateTime? startedAt;
  final List<String> backgroundTasks;
  final VoidCallback onAbort;

  @override
  Widget build(BuildContext context) {
    if (!isProcessing && backgroundTasks.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (!isProcessing) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.loop_rounded, size: 18, color: scheme.secondary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('后台任务仍在运行', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 4),
                  ...backgroundTasks
                      .take(3)
                      .map(
                        (task) => Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '· $task',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final label = (statusText ?? '').trim();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label.isEmpty ? '代理正在工作' : label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (startedAt != null) _ElapsedLabel(startedAt: startedAt!),
                  ],
                ),
                if (backgroundTasks.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '后台任务 ${backgroundTasks.length} 个',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          TextButton(
            onPressed: onAbort,
            style: TextButton.styleFrom(
              foregroundColor: scheme.error,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('停止'),
          ),
        ],
      ),
    );
  }
}

class _ElapsedLabel extends StatefulWidget {
  const _ElapsedLabel({required this.startedAt});

  final DateTime startedAt;

  @override
  State<_ElapsedLabel> createState() => _ElapsedLabelState();
}

class _ElapsedLabelState extends State<_ElapsedLabel> {
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    final elapsed = DateTime.now().difference(widget.startedAt);
    if (mounted) {
      setState(() {
        _elapsed = elapsed.isNegative ? Duration.zero : elapsed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      formatElapsed(_elapsed),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: scheme.onSurfaceVariant,
        fontFamily: 'monospace',
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
