class QuestionOption {
  const QuestionOption({required this.label, this.description});

  factory QuestionOption.fromJson(Map<String, dynamic> json) {
    return QuestionOption(
      label: json['label']?.toString() ?? '',
      description: json['description']?.toString(),
    );
  }

  final String label;
  final String? description;
}

/// One question from an `AskUserQuestion` permission request.
class Question {
  const Question({
    required this.question,
    required this.options,
    this.header,
    this.multiSelect = false,
    this.custom = true,
  });

  factory Question.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final options = rawOptions is List
        ? rawOptions
              .whereType<Map>()
              .map(
                (entry) =>
                    QuestionOption.fromJson(Map<String, dynamic>.from(entry)),
              )
              .where((option) => option.label.isNotEmpty)
              .toList()
        : <QuestionOption>[];

    return Question(
      question: json['question']?.toString() ?? '',
      header: json['header']?.toString(),
      options: List.unmodifiable(options),
      multiSelect: json['multiSelect'] == true,
      custom: json['custom'] != false,
    );
  }

  final String question;
  final String? header;
  final List<QuestionOption> options;
  final bool multiSelect;

  /// Whether a typed answer is offered in addition to the listed options.
  final bool custom;
}
