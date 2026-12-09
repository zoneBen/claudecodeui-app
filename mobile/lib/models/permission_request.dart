import 'package:cloudcli_mobile/core/format.dart';

class PermissionRequest {
  const PermissionRequest({
    required this.requestId,
    required this.toolName,
    required this.input,
  });

  factory PermissionRequest.fromJson(Map<String, dynamic> json) {
    return PermissionRequest(
      requestId: json['requestId']?.toString() ?? '',
      toolName: json['toolName']?.toString() ?? '未知工具',
      input: json['input'],
    );
  }

  final String requestId;
  final String toolName;
  final Object? input;

  String get inputPreview => prettyJson(input, maxChars: 1200);

  String get summary {
    final value = summarizeToolInput(toolName, input);
    return value.isEmpty ? '模型请求使用该工具' : value;
  }
}
