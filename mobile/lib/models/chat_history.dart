import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/chat_message.dart';

/// Converts the normalized history rows from
/// `GET /api/providers/sessions/:id/messages` into transcript rows.
class ChatHistoryParser {
  const ChatHistoryParser._();

  static List<ChatMessage> parse(List<dynamic> rawMessages) {
    final messages = <ChatMessage>[];
    final toolIndexes = <String, int>{};
    var generatedId = 0;

    for (final raw in rawMessages) {
      if (raw is! Map) {
        continue;
      }
      final row = Map<String, dynamic>.from(raw);
      final kind = row['kind']?.toString() ?? '';
      final id = _readId(row, generatedId++);
      final timestamp = _readTimestamp(row);

      switch (kind) {
        case 'text':
          final content = row['content']?.toString() ?? '';
          final role = row['role']?.toString();
          if (content.trim().isEmpty) {
            // Image-only or attachment-only rows have no text this client
            // can render yet.
            break;
          }
          if (role == 'user') {
            messages.add(
              ChatMessage.user(id: id, text: content, timestamp: timestamp),
            );
          } else if (role == 'assistant') {
            messages.add(
              ChatMessage.assistant(
                id: id,
                text: content,
                timestamp: timestamp,
                contextCleared: row['contextCleared'] == true,
              ),
            );
          }
        case 'tool_use':
          final toolId = row['toolId']?.toString() ?? '';
          final toolName = row['toolName']?.toString() ?? '工具';
          final input = row['toolInput'];
          if (toolId.isNotEmpty) {
            toolIndexes[toolId] = messages.length;
          }
          messages.add(
            ChatMessage.tool(
              id: id,
              toolName: toolName,
              toolId: toolId,
              inputSummary: summarizeToolInput(toolName, input),
              timestamp: timestamp,
            ),
          );
        case 'tool_result':
          final toolId = row['toolId']?.toString() ?? '';
          final result = readToolResultText(row);
          final index = toolIndexes[toolId];
          if (index != null && index < messages.length) {
            messages[index] = messages[index].copyWith(
              toolDone: true,
              toolResultSummary: oneLine(result, maxChars: 400),
            );
          }
        case 'error':
          final content =
              row['content']?.toString() ?? row['text']?.toString() ?? '发生错误';
          messages.add(
            ChatMessage.error(id: id, text: content, timestamp: timestamp),
          );
        case 'thinking':
        case 'stream_delta':
        case 'stream_end':
        default:
          // Thinking and stream bookkeeping rows are not part of the visible
          // transcript; prose is read from the persisted `text` rows.
          break;
      }
    }

    return messages;
  }

  static String _readId(Map<String, dynamic> row, int fallbackIndex) {
    final id = row['id']?.toString() ?? '';
    return id.isEmpty ? 'history_$fallbackIndex' : id;
  }

  static DateTime _readTimestamp(Map<String, dynamic> row) {
    final raw = row['timestamp']?.toString();
    return DateTime.tryParse(raw ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0);
  }
}
