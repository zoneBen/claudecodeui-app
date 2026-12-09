import 'package:cloudcli_mobile/models/permission_request.dart';
import 'package:cloudcli_mobile/widgets/question_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('submits the selected option as Claude answers', (tester) async {
    Map<String, dynamic>? decision;
    final request = PermissionRequest.fromJson({
      'requestId': 'q1',
      'toolName': 'AskUserQuestion',
      'input': {
        'questions': [
          {
            'question': '选择方案',
            'header': '方案',
            'options': [
              {'label': '方案 A', 'description': '快速'},
              {'label': '方案 B', 'description': '稳定'},
            ],
          },
        ],
      },
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: QuestionCard(
              request: request,
              onDecision: ({required bool allow, Object? updatedInput}) {
                decision = {'allow': allow, 'updatedInput': updatedInput};
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('请选择答案'), findsOneWidget);
    expect(find.text('方案 A'), findsOneWidget);
    expect(find.text('方案 B'), findsOneWidget);

    await tester.tap(find.text('方案 A'));
    await tester.pump();
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pump();

    expect(decision, isNotNull);
    expect(decision!['allow'], isTrue);
    final updatedInput = decision!['updatedInput'] as Map;
    final answers = updatedInput['answers'] as Map;
    expect(answers['选择方案'], '方案 A');
  });

  testWidgets('submits label lists for OpenCode multi-select', (tester) async {
    Map<String, dynamic>? decision;
    final request = PermissionRequest.fromJson({
      'requestId': 'q2',
      'toolName': 'AskUserQuestion',
      'input': {
        'questions': [
          {
            'question': 'Pick tools',
            'multiSelect': true,
            'options': [
              {'label': 'lint'},
              {'label': 'test'},
            ],
          },
        ],
      },
      'context': {'answerFormat': 'label-lists'},
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: QuestionCard(
              request: request,
              onDecision: ({required bool allow, Object? updatedInput}) {
                decision = {'allow': allow, 'updatedInput': updatedInput};
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('lint'));
    await tester.pump();
    await tester.tap(find.text('test'));
    await tester.pump();
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pump();

    expect(decision!['allow'], isTrue);
    final updatedInput = decision!['updatedInput'] as Map;
    expect(updatedInput['answers'], [
      ['lint', 'test'],
    ]);
  });

  testWidgets('includes a typed custom answer', (tester) async {
    Map<String, dynamic>? decision;
    final request = PermissionRequest.fromJson({
      'requestId': 'q3',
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
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: QuestionCard(
              request: request,
              onDecision: ({required bool allow, Object? updatedInput}) {
                decision = {'allow': allow, 'updatedInput': updatedInput};
              },
            ),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '方案 C');
    await tester.pump();
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pump();

    final updatedInput = decision!['updatedInput'] as Map;
    final answers = updatedInput['answers'] as Map;
    expect(answers['选择方案'], '方案 C');
  });
}
