import 'models.dart';

class CleanupOptions {
  const CleanupOptions({
    this.splitSentences = false,
    this.removeRepeats = false,
    this.removeFillers = false,
  });

  final bool splitSentences;
  final bool removeRepeats;
  final bool removeFillers;
}

const _fillers = {'um', 'uh', 'erm', 'er', 'ah'};

/// Cleans transcript text and returns its words grouped by sentence.
///
/// [sourceWords] preserves ASR timings when the supplied text is based on the
/// same recognition result. Words without a matching source time are spread
/// across the source range.
List<List<Word>> cleanAndSplit(
  String transcript,
  CleanupOptions options, {
  List<Word> sourceWords = const [],
  double? duration,
}) {
  var tokens = transcript
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList();

  if (options.removeFillers) {
    tokens.removeWhere((token) => _fillers.contains(_normalize(token)));
  }
  if (options.removeRepeats) tokens = _removeRepeatedPhrases(tokens);
  if (tokens.isEmpty) return [];

  final fullStart = sourceWords.isEmpty ? 0.0 : sourceWords.first.start;
  final fullEnd = sourceWords.isEmpty
      ? (duration ?? tokens.length * 0.3)
      : sourceWords.last.end;
  final totalSpan = (fullEnd - fullStart).clamp(0.0, double.infinity).toDouble();
  var sourceIndex = 0;
  final words = <Word>[];
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    final normalized = _normalize(token);
    var match = -1;
    for (var j = sourceIndex; j < sourceWords.length; j++) {
      if (_normalize(sourceWords[j].text) == normalized) {
        match = j;
        break;
      }
    }
    if (match >= 0) {
      final source = sourceWords[match];
      words.add(Word(
        text: token,
        start: source.start,
        end: source.end,
        edited: source.edited,
      ));
      sourceIndex = match + 1;
    } else {
      final start = fullStart + totalSpan * i / tokens.length;
      final end = fullStart + totalSpan * (i + 1) / tokens.length;
      words.add(Word(text: token, start: start, end: end));
    }
  }

  if (!options.splitSentences) return [words];

  final sentences = <List<Word>>[];
  var sentence = <Word>[];
  for (final word in words) {
    sentence.add(word);
    if (RegExp(r"""[.!?]["')\]]*$""").hasMatch(word.text)) {
      sentences.add(sentence);
      sentence = [];
    }
  }
  if (sentence.isNotEmpty) sentences.add(sentence);
  return sentences;
}

List<String> _removeRepeatedPhrases(List<String> input) {
  final tokens = [...input];
  var changed = true;
  while (changed) {
    changed = false;
    for (var size = (tokens.length ~/ 2).clamp(1, 8).toInt();
        size >= 1;
        size--) {
      var i = 0;
      while (i + size * 2 <= tokens.length) {
        var repeated = true;
        for (var j = 0; j < size; j++) {
          if (_normalize(tokens[i + j]) !=
              _normalize(tokens[i + size + j])) {
            repeated = false;
            break;
          }
        }
        if (repeated) {
          tokens.removeRange(i + size, i + size * 2);
          changed = true;
        } else {
          i++;
        }
      }
      if (changed) break;
    }
  }
  return tokens;
}

String _normalize(String token) =>
    token.toLowerCase().replaceAll(RegExp(r'^[^a-z0-9]+|[^a-z0-9]+$'), '');
