import 'package:cloudcli_mobile/models/permission_request.dart';
import 'package:cloudcli_mobile/models/question.dart';
import 'package:material_ui/material_ui.dart';

typedef QuestionDecision = void Function({
  required bool allow,
  Object? updatedInput,
});

/// Renders an `AskUserQuestion` request as selectable options.
///
/// The backend expects the chosen labels back as `updatedInput.answers`; the
/// generic allow button cannot carry them, which is why this panel exists.
class QuestionCard extends StatefulWidget {
  const QuestionCard({
    super.key,
    required this.request,
    required this.onDecision,
  });

  final PermissionRequest request;
  final QuestionDecision onDecision;

  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> {
  late final List<Question> _questions;
  late final List<Set<String>> _selections;
  late final List<TextEditingController> _otherControllers;

  @override
  void initState() {
    super.initState();
    _questions = widget.request.questions;
    _selections = List.generate(_questions.length, (_) => <String>{});
    _otherControllers = List.generate(
      _questions.length,
      (_) => TextEditingController(),
    );
  }

  @override
  void dispose() {
    for (final controller in _otherControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _hasAnswer {
    for (var index = 0; index < _questions.length; index++) {
      if (_selections[index].isNotEmpty ||
          _otherControllers[index].text.trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  void _toggle(int index, String label) {
    final question = _questions[index];
    setState(() {
      final selected = _selections[index];
      if (question.multiSelect) {
        if (!selected.add(label)) {
          selected.remove(label);
        }
      } else {
        selected
          ..clear()
          ..add(label);
      }
    });
  }

  List<String> _labelsFor(int index) {
    final question = _questions[index];
    final selected = _selections[index];
    final labels = question.options
        .map((option) => option.label)
        .where(selected.contains)
        .toList();
    final custom = _otherControllers[index].text.trim();
    if (question.custom && custom.isNotEmpty) {
      labels.add(custom);
    }
    return labels;
  }

  Map<String, String> _answers() {
    final answers = <String, String>{};
    for (var index = 0; index < _questions.length; index++) {
      final labels = _labelsFor(index);
      if (labels.isNotEmpty) {
        answers[_questions[index].question] = labels.join(', ');
      }
    }
    return answers;
  }

  List<List<String>> _labelLists() {
    return List.generate(_questions.length, _labelsFor);
  }

  void _submit() {
    if (widget.request.answersAsLabelLists) {
      widget.onDecision(allow: true, updatedInput: {'answers': _labelLists()});
      return;
    }
    widget.onDecision(
      allow: true,
      updatedInput: {...widget.request.inputMap, 'answers': _answers()},
    );
  }

  void _skip() {
    if (widget.request.answersAsLabelLists) {
      widget.onDecision(allow: false);
      return;
    }
    widget.onDecision(
      allow: true,
      updatedInput: {
        ...widget.request.inputMap,
        'answers': <String, dynamic>{},
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '请选择答案',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_questions.length > 1)
                Text(
                  '${_questions.length} 个问题',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (var index = 0; index < _questions.length; index++)
            _QuestionBlock(
              question: _questions[index],
              selections: _selections[index],
              otherController: _otherControllers[index],
              onToggle: (label) => _toggle(index, label),
              onOtherChanged: (value) {
                setState(() {
                  if (!_questions[index].multiSelect &&
                      value.trim().isNotEmpty) {
                    _selections[index].clear();
                  }
                });
              },
              showDivider: index < _questions.length - 1,
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: _skip,
                child: Text(widget.request.answersAsLabelLists ? '拒绝' : '跳过'),
              ),
              const Spacer(),
              FilledButton.tonal(
                onPressed: _hasAnswer ? _submit : null,
                child: const Text('提交'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuestionBlock extends StatelessWidget {
  const _QuestionBlock({
    required this.question,
    required this.selections,
    required this.otherController,
    required this.onToggle,
    required this.onOtherChanged,
    required this.showDivider,
  });

  final Question question;
  final Set<String> selections;
  final TextEditingController otherController;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onOtherChanged;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (question.header != null && question.header!.trim().isNotEmpty) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                question.header!.trim(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        Text(
          question.question,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
        ),
        if (question.multiSelect) ...[
          const SizedBox(height: 2),
          Text(
            '可多选',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 8),
        for (final option in question.options)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _OptionTile(
              option: option,
              selected: selections.contains(option.label),
              multiSelect: question.multiSelect,
              onTap: () => onToggle(option.label),
            ),
          ),
        if (question.custom)
          TextField(
            controller: otherController,
            minLines: 1,
            maxLines: 2,
            onChanged: onOtherChanged,
            decoration: const InputDecoration(
              hintText: '其他答案（可选）',
              isDense: true,
            ),
          ),
        if (showDivider) ...[
          const SizedBox(height: 10),
          Divider(color: scheme.outlineVariant),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.selected,
    required this.multiSelect,
    required this.onTap,
  });

  final QuestionOption option;
  final bool selected;
  final bool multiSelect;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.55)
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : (multiSelect
                          ? Icons.check_box_outline_blank
                          : Icons.radio_button_unchecked),
                size: 18,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    if ((option.description ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        option.description!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
