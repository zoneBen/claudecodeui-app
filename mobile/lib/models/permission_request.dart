import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/question.dart';

class PermissionRequest {
  const PermissionRequest({
    required this.requestId,
    required this.toolName,
    required this.input,
    this.context,
  });

  factory PermissionRequest.fromJson(Map<String, dynamic> json) {
    return PermissionRequest(
      requestId: json['requestId']?.toString() ?? '',
      toolName: json['toolName']?.toString() ?? '未知工具',
      input: json['input'],
      context: json['context'],
    );
  }

  final String requestId;
  final String toolName;
  final Object? input;
  final Object? context;

  bool get isAskUserQuestion => toolName == 'AskUserQuestion';

  bool get isExitPlanMode =>
      toolName == 'ExitPlanMode' || toolName == 'exit_plan_mode';

  bool get isMcpElicitation => toolName == 'McpElicitation';

  /// OpenCode asks for one label list per question instead of Claude's
  /// question-text-keyed answer map.
  bool get answersAsLabelLists =>
      context is Map && (context as Map)['answerFormat'] == 'label-lists';

  Map<String, dynamic> get inputMap {
    final value = input;
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{};
  }

  List<Question> get questions {
    final rawQuestions = inputMap['questions'];
    if (rawQuestions is! List) {
      return const [];
    }
    return rawQuestions
        .whereType<Map>()
        .map((entry) => Question.fromJson(Map<String, dynamic>.from(entry)))
        .where((question) => question.question.isNotEmpty)
        .toList();
  }

  String get inputPreview => prettyJson(input, maxChars: 1200);

  String get summary {
    if (isAskUserQuestion) {
      final questions = this.questions;
      if (questions.isNotEmpty) {
        return questions.first.question;
      }
    }
    final value = summarizeToolInput(toolName, input);
    return value.isEmpty ? '模型请求使用该工具' : value;
  }
}
