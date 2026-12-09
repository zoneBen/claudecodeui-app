import 'dart:convert';

/// Collapses whitespace so a tool summary stays on one line.
String oneLine(String value, {int maxChars = 160}) {
  final collapsed = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  return truncate(collapsed, maxChars: maxChars);
}

String truncate(String value, {int maxChars = 160}) {
  if (value.length <= maxChars) {
    return value;
  }
  return '${value.substring(0, maxChars).trimRight()}…';
}

String prettyJson(Object? value, {int maxChars = 1200}) {
  if (value == null) {
    return '';
  }
  if (value is String) {
    return truncate(value, maxChars: maxChars);
  }

  try {
    return truncate(
      const JsonEncoder.withIndent('  ').convert(value),
      maxChars: maxChars,
    );
  } on JsonUnsupportedObjectError {
    return truncate(value.toString(), maxChars: maxChars);
  }
}

/// A short, human-readable preview of a tool call.
String summarizeToolInput(String toolName, Object? input) {
  if (input is Map) {
    const preferredKeys = <String>[
      'command',
      'file_path',
      'path',
      'pattern',
      'url',
      'query',
      'description',
      'prompt',
      'task',
      'content',
      'plan',
      'message',
      'title',
    ];
    for (final key in preferredKeys) {
      final value = input[key];
      if (value is String && value.trim().isNotEmpty) {
        return oneLine(value, maxChars: 160);
      }
      if (value is List && value.isNotEmpty) {
        return '${value.length} 项';
      }
    }
    return oneLine(prettyJson(input, maxChars: 160), maxChars: 160);
  }

  if (input is String) {
    return oneLine(input, maxChars: 160);
  }
  if (input != null) {
    return oneLine(input.toString(), maxChars: 160);
  }
  return '';
}

/// The textual payload of a normalized `tool_result` message.
String readToolResultText(Map<String, dynamic> message) {
  final toolResult = message['toolResult'];
  if (toolResult is Map) {
    final content = toolResult['content'];
    if (content is String) {
      return content;
    }
    if (content != null) {
      return prettyJson(content, maxChars: 4000);
    }
    final result = toolResult['toolUseResult'];
    if (result != null) {
      return prettyJson(result, maxChars: 4000);
    }
  }

  final content = message['content'];
  if (content is String) {
    return content;
  }
  if (content != null) {
    return prettyJson(content, maxChars: 4000);
  }
  return '';
}

String formatElapsed(Duration duration) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
  }
  return '$mm:$ss';
}

String formatRelativeTime(DateTime? value) {
  if (value == null) {
    return '';
  }
  final delta = DateTime.now().difference(value);
  if (delta.isNegative || delta.inSeconds < 45) {
    return '刚刚';
  }
  if (delta.inMinutes < 60) {
    return '${delta.inMinutes} 分钟前';
  }
  if (delta.inHours < 24) {
    return '${delta.inHours} 小时前';
  }
  if (delta.inDays == 1) {
    return '昨天';
  }
  if (delta.inDays < 7) {
    return '${delta.inDays} 天前';
  }
  final local = value.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}

String shortSessionId(String id) {
  if (id.length <= 8) {
    return id;
  }
  return id.substring(0, 8);
}

String providerLabel(String provider) {
  return switch (provider) {
    'claude' => 'Claude',
    'codex' => 'Codex',
    'cursor' => 'Cursor',
    'opencode' => 'OpenCode',
    _ => provider,
  };
}
