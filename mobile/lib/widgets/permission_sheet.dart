import 'package:cloudcli_mobile/state/chat_controller.dart';
import 'package:cloudcli_mobile/widgets/permission_card.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom sheet that surfaces pending tool approvals.
///
/// It listens to the controller directly so a decision made in another tab,
/// or a run that ends, removes the card and closes the sheet without the chat
/// screen having to coordinate it.
class PermissionSheet extends StatelessWidget {
  const PermissionSheet({super.key, required this.controller});

  final ChatController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final permissions = controller.permissions;
        if (permissions.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              Navigator.of(context).maybePop();
            }
          });
        }

        final theme = Theme.of(context);
        final scheme = theme.colorScheme;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('需要你的确认', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  '代理想使用以下工具。允许后它会继续执行当前任务。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                if (permissions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      '权限请求已处理',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: permissions
                            .map(
                              (request) => PermissionCard(
                                request: request,
                                onAllow: () => controller.respondPermission(
                                  request,
                                  allow: true,
                                ),
                                onDeny: () => controller.respondPermission(
                                  request,
                                  allow: false,
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
