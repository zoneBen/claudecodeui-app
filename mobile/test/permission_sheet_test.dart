import 'package:cloudcli_mobile/core/theme.dart';
import 'package:cloudcli_mobile/models/permission_request.dart';
import 'package:cloudcli_mobile/state/permission_source.dart';
import 'package:cloudcli_mobile/widgets/permission_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakePermissionSource extends ChangeNotifier implements PermissionSource {
  _FakePermissionSource(this._permissions);

  List<PermissionRequest> _permissions;

  @override
  List<PermissionRequest> get permissions => List.unmodifiable(_permissions);

  @override
  void respondPermission(
    PermissionRequest request, {
    required bool allow,
    Object? updatedInput,
    String? message,
    String? rememberEntry,
  }) {
    _permissions = const [];
    notifyListeners();
  }

  void emitStreamEvent() {
    notifyListeners();
  }
}

void main() {
  testWidgets('dismissing the sheet does not pop the chat screen', (
    tester,
  ) async {
    final source = _FakePermissionSource([
      PermissionRequest.fromJson({
        'requestId': 'q1',
        'toolName': 'AskUserQuestion',
        'input': {
          'questions': [
            {
              'question': '选择方案',
              'options': [
                {'label': '方案 A'},
              ],
            },
          ],
        },
      }),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: _ProjectPage(source: source),
      ),
    );

    await tester.tap(find.text('打开会话'));
    await tester.pumpAndSettle();
    expect(find.text('会话页面'), findsOneWidget);

    await tester.tap(find.text('显示权限请求'));
    await tester.pumpAndSettle();
    expect(find.text('请选择答案'), findsOneWidget);

    await tester.tap(find.text('方案 A'));
    await tester.pump();
    await tester.tap(find.text('提交'));
    await tester.pump();

    // The sheet starts closing, but the agent keeps streaming events. Each
    // rebuild used to schedule another pop, which then hit the chat screen.
    for (var index = 0; index < 5; index++) {
      source.emitStreamEvent();
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(find.text('请选择答案'), findsNothing);
    expect(find.text('会话页面'), findsOneWidget);
  });
}

class _ProjectPage extends StatelessWidget {
  const _ProjectPage({required this.source});

  final PermissionSource source;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _SessionPage(source: source),
              ),
            );
          },
          child: const Text('打开会话'),
        ),
      ),
    );
  }
}

class _SessionPage extends StatelessWidget {
  const _SessionPage({required this.source});

  final PermissionSource source;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('会话页面'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => PermissionSheet(controller: source),
                );
              },
              child: const Text('显示权限请求'),
            ),
          ],
        ),
      ),
    );
  }
}
