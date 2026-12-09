import 'package:cloudcli_mobile/models/permission_request.dart';
import 'package:cloudcli_mobile/state/permission_source.dart';
import 'package:cloudcli_mobile/widgets/permission_card.dart';
import 'package:cloudcli_mobile/widgets/question_card.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom sheet that surfaces pending tool approvals.
///
/// It listens to the controller directly so a decision made in another tab,
/// or a run that ends, removes the card and closes the sheet without the chat
/// screen having to coordinate it.
class PermissionSheet extends StatelessWidget {
  const PermissionSheet({super.key, required this.controller});

  final PermissionSource controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final permissions = controller.permissions;
        if (permissions.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) {
              return;
            }
            final route = ModalRoute.of(context);
            // Only dismiss this sheet. Streaming updates keep rebuilding the
            // sheet while it closes, which schedules more callbacks; without
            // this guard a later callback pops the chat screen underneath.
            if (route?.isCurrent ?? false) {
              Navigator.of(context).maybePop();
            }
          });
        }

        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final hasQuestions = permissions.any(
          (request) =>
              request.isAskUserQuestion && request.questions.isNotEmpty,
        );

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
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
                  Text(
                    hasQuestions ? '代理需要你的选择' : '需要你的确认',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasQuestions
                        ? '回答以下问题后，代理会继续执行。'
                        : '代理想使用以下工具。允许后它会继续执行当前任务。',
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
                                (request) =>
                                    _buildRequestCard(context, request),
                              )
                              .toList(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRequestCard(BuildContext context, PermissionRequest request) {
    if (request.isAskUserQuestion && request.questions.isNotEmpty) {
      return QuestionCard(
        key: ValueKey(request.requestId),
        request: request,
        onDecision: ({required bool allow, Object? updatedInput}) {
          controller.respondPermission(
            request,
            allow: allow,
            updatedInput: updatedInput,
          );
        },
      );
    }

    final isPlan = request.isExitPlanMode;
    return PermissionCard(
      key: ValueKey(request.requestId),
      request: request,
      title: isPlan
          ? '计划待确认'
          : (request.isMcpElicitation ? 'MCP 请求' : '工具请求权限'),
      allowLabel: isPlan ? '开始执行' : '允许',
      denyLabel: isPlan ? '继续规划' : '拒绝',
      onAllow: () => controller.respondPermission(request, allow: true),
      onDeny: () => controller.respondPermission(
        request,
        allow: false,
        message: isPlan ? '用户要求继续完善计划' : null,
      ),
    );
  }
}
