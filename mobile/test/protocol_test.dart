import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/core/format.dart';
import 'package:cloudcli_mobile/models/chat_history.dart';
import 'package:cloudcli_mobile/models/chat_message.dart';
import 'package:cloudcli_mobile/models/project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('server address helpers', () {
    test('adds a scheme and strips trailing slashes', () {
      expect(
        normalizeBaseUrl('192.168.1.10:3001/'),
        'http://192.168.1.10:3001',
      );
      expect(
        normalizeBaseUrl('https://cloudcli.example.com///'),
        'https://cloudcli.example.com',
      );
    });

    test('rejects an empty address', () {
      expect(() => normalizeBaseUrl('   '), throwsA(isA<ApiException>()));
    });

    test('builds the chat websocket URL from the REST address', () {
      expect(
        chatSocketUri('http://host:3001', 'abc').toString(),
        'ws://host:3001/ws?token=abc',
      );
      expect(
        chatSocketUri('https://host', 'a b').toString(),
        'wss://host/ws?token=a+b',
      );
    });
  });

  group('project parsing', () {
    test('reads sessions and pagination metadata', () {
      final project = Project.fromJson({
        'projectId': 'p1',
        'displayName': 'demo',
        'fullPath': '/work/demo',
        'isStarred': true,
        'sessions': [
          {
            'id': 's1',
            'provider': 'claude',
            'summary': '修复登录',
            'lastActivity': '2026-12-01T10:00:00Z',
          },
        ],
        'sessionMeta': {'total': 4, 'hasMore': false},
      });

      expect(project.displayName, 'demo');
      expect(project.fullPath, '/work/demo');
      expect(project.isStarred, isTrue);
      expect(project.sessionTotal, 4);
      expect(project.sessions.single.title, '修复登录');
      expect(project.sessions.single.provider, 'claude');
    });
  });

  group('history parsing', () {
    test('pairs tool results with their tool calls', () {
      final messages = ChatHistoryParser.parse([
        {
          'id': 'm1',
          'kind': 'text',
          'role': 'user',
          'content': '看看目录',
          'timestamp': '2026-12-01T10:00:00Z',
        },
        {
          'id': 'm2',
          'kind': 'tool_use',
          'toolName': 'Bash',
          'toolId': 't1',
          'toolInput': {'command': 'ls -la'},
          'timestamp': '2026-12-01T10:00:01Z',
        },
        {
          'id': 'm3',
          'kind': 'tool_result',
          'toolId': 't1',
          'content': 'README.md\nsrc',
          'timestamp': '2026-12-01T10:00:02Z',
        },
        {
          'id': 'm4',
          'kind': 'thinking',
          'content': 'internal',
          'timestamp': '2026-12-01T10:00:03Z',
        },
      ]);

      expect(messages, hasLength(2));
      expect(messages.first.kind, ChatItemKind.text);
      expect(messages.first.role, ChatRole.user);

      final tool = messages.last;
      expect(tool.kind, ChatItemKind.tool);
      expect(tool.toolName, 'Bash');
      expect(tool.toolInputSummary, 'ls -la');
      expect(tool.toolDone, isTrue);
      expect(tool.toolResultSummary, contains('README.md'));
    });

    test('keeps context-cleared rows visible', () {
      final messages = ChatHistoryParser.parse([
        {
          'id': 'clear',
          'kind': 'text',
          'role': 'assistant',
          'content': 'Context cleared',
          'contextCleared': true,
        },
      ]);
      expect(messages.single.contextCleared, isTrue);
    });
  });

  group('tool summaries', () {
    test('prefers a readable input field', () {
      expect(
        summarizeToolInput('Read', {'file_path': '/work/demo/lib/main.dart'}),
        '/work/demo/lib/main.dart',
      );
      expect(summarizeToolInput('Bash', {'command': 'npm test'}), 'npm test');
    });

    test('maps provider ids to display names', () {
      expect(providerLabel('claude'), 'Claude');
      expect(providerLabel('codex'), 'Codex');
      expect(providerLabel('custom'), 'custom');
    });
  });
}
