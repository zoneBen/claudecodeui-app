import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/models/project.dart';
import 'package:cloudcli_mobile/state/chat_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('new conversations default to unrestricted permissions', () {
    final project = Project(
      projectId: 'p1',
      displayName: 'demo',
      fullPath: '/work/demo',
      isStarred: false,
      sessions: const [],
      sessionTotal: 0,
    );
    final controller = ChatController(ApiClient(), 'claude', project: project);

    expect(controller.permissionMode, 'bypassPermissions');
    expect(controller.sessionId, isNull);

    controller.dispose();
  });
}
