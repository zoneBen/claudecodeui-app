import 'package:cloudcli_mobile/models/chat_message.dart';
import 'package:cloudcli_mobile/state/chat_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('streamed deltas become one assistant row after finalize', () {
    final transcript = ChatTranscript();
    transcript.appendLiveDelta('你好');
    transcript.appendLiveDelta('，世界');

    expect(transcript.messages, hasLength(1));
    expect(transcript.messages.single.isStreaming, isTrue);
    expect(transcript.messages.single.text, '你好，世界');

    final finalized = transcript.finalizeLive();
    expect(finalized, isNotNull);
    expect(transcript.messages, hasLength(1));
    expect(transcript.messages.single.isStreaming, isFalse);
    expect(transcript.messages.single.text, '你好，世界');
  });

  test('history refresh drops the optimistic user echo', () {
    final transcript = ChatTranscript();
    transcript.appendUserText('修复登录');
    transcript.appendLiveDelta('好的');
    transcript.finalizeLive();

    transcript.replaceHistory([
      ChatMessage.user(
        id: 'persisted-user',
        text: '修复登录',
        timestamp: DateTime(2026, 12, 1),
      ),
      ChatMessage.assistant(
        id: 'persisted-assistant',
        text: '好的',
        timestamp: DateTime(2026, 12, 1, 0, 0, 1),
      ),
    ]);

    expect(transcript.messages, hasLength(2));
    expect(
      transcript.messages.where((message) => message.role == ChatRole.user),
      hasLength(1),
    );
    expect(
      transcript.messages.where(
        (message) => message.role == ChatRole.assistant,
      ),
      hasLength(1),
    );
  });

  test('tool results mark the matching live tool card done', () {
    final transcript = ChatTranscript();
    transcript.appendTool(
      toolName: 'Bash',
      toolId: 't1',
      inputSummary: 'npm test',
    );
    expect(transcript.messages.single.toolDone, isFalse);

    expect(transcript.markToolDone('t1', 'all tests passed'), isTrue);
    final tool = transcript.messages.single;
    expect(tool.toolDone, isTrue);
    expect(tool.toolResultSummary, 'all tests passed');
  });

  test('adjacent assistant echoes collapse but a later repeat survives', () {
    final transcript = ChatTranscript();
    transcript.replaceHistory([
      ChatMessage.assistant(
        id: 'h1',
        text: '继续',
        timestamp: DateTime(2026, 12, 1),
      ),
    ]);

    // The streamed reply and its persisted row are the same turn.
    transcript.appendAssistantText('继续', id: 'streamed');
    expect(
      transcript.messages.where(
        (message) => message.role == ChatRole.assistant && message.text == '继续',
      ),
      hasLength(1),
    );

    // A later turn may legitimately answer with the same sentence.
    transcript.appendUserText('再来一次');
    transcript.appendAssistantText('继续', id: 'later');
    expect(
      transcript.messages.where(
        (message) => message.role == ChatRole.assistant && message.text == '继续',
      ),
      hasLength(2),
    );
  });
}
