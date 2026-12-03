import 'models.dart';

/// A correction made by a student: [wrong] words were replaced by [right].
class Correction {
  Correction(this.wrong, this.right);
  final String wrong;
  final String right;
}

/// Applies learned replace rules (e.g. "photo synthesis" -> "photosynthesis")
/// to freshly recognised words. Longer rules first.
List<Word> applyRules(List<Word> words, List<Rule> rules) {
  if (rules.isEmpty || words.isEmpty) return words;
  final sorted = [...rules]
    ..sort((a, b) =>
        b.wrong.split(' ').length.compareTo(a.wrong.split(' ').length));
  var out = words;
  for (final r in sorted) {
    final pat = r.wrong.split(' ').where((s) => s.isNotEmpty).toList();
    if (pat.isEmpty) continue;
    final res = <Word>[];
    var i = 0;
    while (i < out.length) {
      var match = i + pat.length <= out.length;
      for (var k = 0; match && k < pat.length; k++) {
        if (out[i + k].text.toLowerCase() != pat[k]) match = false;
      }
      if (match) {
        res.add(Word(
          text: r.right,
          start: out[i].start,
          end: out[i + pat.length - 1].end,
          edited: true,
        ));
        i += pat.length;
      } else {
        res.add(out[i]);
        i++;
      }
    }
    out = res;
  }
  return out;
}

/// Re-aligns a segment after the user rewrote its text.
/// Unchanged words keep their timestamps (LCS match); new words get times
/// spread between their neighbours. Returns the corrections found.
List<Correction> realignSegment(Segment seg, String newText) {
  final oldW = seg.words;
  final newT = newText
      .trim()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
  final n = oldW.length, m = newT.length;

  // LCS table on lowercase text
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = oldW[i].text.toLowerCase() == newT[j].toLowerCase()
          ? dp[i + 1][j + 1] + 1
          : (dp[i + 1][j] > dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }

  final result = <Word>[];
  final corrections = <Correction>[];
  final segLen = seg.lEnd - seg.lStart;
  var i = 0, j = 0;
  final oldRun = <Word>[];
  final newRun = <String>[];

  void flush(double rightAnchor) {
    if (oldRun.isEmpty && newRun.isEmpty) return;
    final left = result.isNotEmpty
        ? result.last.end
        : (oldRun.isNotEmpty ? oldRun.first.start : 0.0);
    final right = oldRun.isNotEmpty ? oldRun.last.end : rightAnchor;
    final span = (right - left).clamp(0.2, 1e9);
    for (var k = 0; k < newRun.length; k++) {
      final s = left + span * k / newRun.length;
      final e = left + span * (k + 1) / newRun.length;
      result.add(Word(text: newRun[k], start: s, end: e, edited: true));
    }
    if (oldRun.isNotEmpty && newRun.isNotEmpty) {
      corrections.add(Correction(
        oldRun.map((w) => w.text.toLowerCase()).join(' '),
        newRun.join(' '),
      ));
    }
    oldRun.clear();
    newRun.clear();
  }

  while (i < n || j < m) {
    if (i < n &&
        j < m &&
        oldW[i].text.toLowerCase() == newT[j].toLowerCase()) {
      flush(oldW[i].start);
      result.add(Word(
        text: newT[j],
        start: oldW[i].start,
        end: oldW[i].end,
        edited: oldW[i].edited,
      ));
      i++;
      j++;
    } else if (j < m && (i >= n || dp[i][j + 1] >= dp[i + 1][j])) {
      newRun.add(newT[j]);
      j++;
    } else {
      oldRun.add(oldW[i]);
      i++;
    }
  }
  flush(segLen > 0 ? segLen : (oldW.isNotEmpty ? oldW.last.end : 1.0));

  seg.words = result;
  seg.edited = true;
  return corrections;
}

/// Words worth boosting next time: the corrected words (letters only).
List<String> hotwordsFrom(List<Correction> cs) {
  final out = <String>[];
  for (final c in cs) {
    final phrase = c.right
        .toUpperCase()
        .replaceAll(RegExp(r"[^A-Z' ]"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (phrase.length >= 3) out.add(phrase);
  }
  return out;
}
