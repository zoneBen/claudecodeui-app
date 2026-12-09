import 'package:cloudcli_mobile/core/format.dart';

enum ChatRole { user, assistant, system }

enum ChatItemKind { text, tool, error, thinking }

/// One rendered row in the transcript.
///
/// Live WebSocket rows and REST history rows share this shape so the UI never
/// branches on where a row came from.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.kind,
    required this.text,
    required this.timestamp,
    this.toolName,
    this.toolId,
    this.toolInputSummary,
    this.toolResultSummary,
    this.toolDone = false,
    this.isError = false,
    this.contextCleared = false,
    this.isStreaming = false,
  });

  factory ChatMessage.user({
    required String id,
    required String text,
    DateTime? timestamp,
  }) {
    return ChatMessage(
      id: id,
      role: ChatRole.user,
      kind: ChatItemKind.text,
      text: text,
      timestamp: timestamp ?? DateTime.now(),
    );
  }

  factory ChatMessage.assistant({
    required String id,
    required String text,
    DateTime? timestamp,
    bool contextCleared = false,
    bool isStreaming = false,
  }) {
    return ChatMessage(
      id: id,
      role: ChatRole.assistant,
      kind: ChatItemKind.text,
      text: text,
      timestamp: timestamp ?? DateTime.now(),
      contextCleared: contextCleared,
      isStreaming: isStreaming,
    );
  }

  factory ChatMessage.tool({
    required String id,
    required String toolName,
    String? toolId,
    String? inputSummary,
    DateTime? timestamp,
  }) {
    return ChatMessage(
      id: id,
      role: ChatRole.assistant,
      kind: ChatItemKind.tool,
      text: toolName,
      timestamp: timestamp ?? DateTime.now(),
      toolName: toolName,
      toolId: toolId,
      toolInputSummary: inputSummary,
    );
  }

  factory ChatMessage.error({
    required String id,
    required String text,
    DateTime? timestamp,
  }) {
    return ChatMessage(
      id: id,
      role: ChatRole.system,
      kind: ChatItemKind.error,
      text: text,
      timestamp: timestamp ?? DateTime.now(),
      isError: true,
    );
  }

  final String id;
  final ChatRole role;
  final ChatItemKind kind;
  final String text;
  final DateTime timestamp;
  final String? toolName;
  final String? toolId;
  final String? toolInputSummary;
  final String? toolResultSummary;
  final bool toolDone;
  final bool isError;
  final bool contextCleared;
  final bool isStreaming;

  ChatMessage copyWith({
    String? text,
    String? toolResultSummary,
    bool? toolDone,
    bool? isError,
    bool? isStreaming,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      kind: kind,
      text: text ?? this.text,
      timestamp: timestamp,
      toolName: toolName,
      toolId: toolId,
      toolInputSummary: toolInputSummary,
      toolResultSummary: toolResultSummary ?? this.toolResultSummary,
      toolDone: toolDone ?? this.toolDone,
      isError: isError ?? this.isError,
      contextCleared: contextCleared,
      isStreaming: isStreaming ?? this.isStreaming,
    );
  }

  /// One-line label under a tool card's title.
  String get toolSubtitle {
    final summary = toolInputSummary?.trim() ?? '';
    if (summary.isNotEmpty) {
      return truncate(summary, maxChars: 180);
    }
    return toolDone ? '已完成' : '执行中…';
  }
}
