import 'package:flutter_test/flutter_test.dart';
import 'package:lecture_sync/core/models.dart';
import 'package:lecture_sync/core/text_cleanup.dart';

void main() {
  test('removes filler and repeated phrases and splits sentences', () {
    final sentences = cleanAndSplit(
      'Um we we should go now. Uh Let us begin!',
      const CleanupOptions(
        splitSentences: true,
        removeRepeats: true,
        removeFillers: true,
      ),
    );

    expect(
      sentences.map((sentence) => sentence.map((word) => word.text).join(' ')),
      ['we should go now.', 'Let us begin!'],
    );
  });

  test('retains source timings for cleaned words', () {
    final source = [
      Word(text: 'hello', start: 0.1, end: 0.4),
      Word(text: 'there.', start: 0.5, end: 0.9),
    ];

    final sentences = cleanAndSplit(
      'hello there.',
      const CleanupOptions(splitSentences: true),
      sourceWords: source,
    );

    expect(sentences.single[0].start, 0.1);
    expect(sentences.single[1].end, 0.9);
  });
}
