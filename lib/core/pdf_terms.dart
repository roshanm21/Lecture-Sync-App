import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Pulls the subject vocabulary out of a textbook PDF so it can be used as
/// hotwords for one teacher. Runs fully offline.
///
/// The speech model already knows ordinary English. What it does not know is
/// "photophosphorylation" or "zipformer". Those are the words worth boosting,
/// so common English is thrown away and what is left is ranked by how often
/// the book uses it.
class TermHit {
  TermHit(this.term, this.count);
  final String term; // lowercase, may be a two-word phrase
  final int count;
}

/// Words the model already handles; boosting them would cause false matches.
const _stop = <String>{
  'a','about','above','after','again','against','all','almost','also','along',
  'although','always','am','among','an','and','another','any','anything','are',
  'around','as','at','away','be','became','because','become','becomes','been',
  'before','behind','being','below','besides','best','better','between','both',
  'but','by','call','called','calls','came','can','cannot','case','cases',
  'cause','caused','causes','certain','come','comes','common','consider',
  'considered','contain','contains','containing','could','course','describe',
  'described','determine','determined','did','different','do','does','doing',
  'done','down','due','during','each','either','else','enough','etc','even',
  'ever','every','example','examples','except','far','few','figure','find',
  'first','five','following','for','form','formed','forms','found','four',
  'from','further','gave','general','get','give','given','go','goes','going',
  'good','got','great','had','half','has','have','having','he','hence','her',
  'here','high','him','his','hold','how','however','if','in','include',
  'includes','including','increase','increased','increases','indeed','instead',
  'into','is','it','its','itself','just','keep','kind','know','known','large',
  'last','later','least','leave','left','less','let','like','likely','little',
  'long','look','made','main','make','makes','making','many','may','maybe',
  'me','means','might','more','most','move','moves','moving','much','must',
  'my','near','need','never','new','next','no','none','nor','not','note',
  'nothing','now','number','obtain','obtained','occur','occurred','occurring',
  'occurs','of','off','often','on','once','one','only','or','other','others',
  'our','out','over','own','part','particular','per','perhaps','place','point',
  'possible','present','problem','problems','produce','produced','produces',
  'provide','provided','provides','put','quite','rather','really','reduce',
  'reduced','reduces','remain','remains','require','required','requires',
  'result','results','right','said','same','say','says','second','see','seem',
  'seen','set','several','shall','she','should','show','showed','shown','shows',
  'side','similar','simply','since','six','small','so','some','something',
  'still','such','take','taken','than','that','the','their','them','then',
  'there','therefore','these','they','thing','things','think','this','those',
  'though','three','through','thus','time','times','to','together','too','took',
  'total','toward','two','under','until','up','upon','us','use','used','uses',
  'using','usually','value','values','various','very','want','was','way','we',
  'well','went','were','what','when','where','whereas','whether','which',
  'while','who','whole','whose','why','will','with','within','without','would',
  'write','written','year','yes','yet','you','your',
  // book furniture
  'chapter','section','page','pages','exercise','exercises','solution',
  'answer','answers','fig','equation','introduction','summary','reference',
  'references','appendix','contents','preface','edition','volume','copyright',
  'isbn','university','press','publisher','author','student','students',
  'teacher','class','lecture','study','table',
};

final _wordRe = RegExp(r"[A-Za-z][A-Za-z']*");

/// Reads every page of the PDF. Heavy, so call it through [extractTerms].
String _pdfToText(Uint8List bytes) {
  final doc = PdfDocument(inputBytes: bytes);
  try {
    return PdfTextExtractor(doc).extractText();
  } finally {
    doc.dispose();
  }
}

/// Ranks candidate terms. Pure function so it can run in an isolate.
List<TermHit> _rank(String text, _RankOpts o) {
  final words = <String>[];
  for (final m in _wordRe.allMatches(text)) {
    final w = m[0]!.toUpperCase().replaceAll(RegExp(r"^'+|'+$"), '');
    if (w.length >= 2) words.add(w);
  }

  final singles = <String, int>{};
  for (final w in words) {
    if (w.length >= o.minLen && !_stop.contains(w.toLowerCase())) {
      singles[w] = (singles[w] ?? 0) + 1;
    }
  }

  // two-word phrases where neither half is a common word
  final phrases = <String, int>{};
  for (var i = 0; i + 1 < words.length; i++) {
    final a = words[i], b = words[i + 1];
    if (a.length < 3 || b.length < 3) continue;
    if (_stop.contains(a.toLowerCase()) || _stop.contains(b.toLowerCase())) {
      continue;
    }
    final key = '$a $b';
    phrases[key] = (phrases[key] ?? 0) + 1;
  }

  final hits = <TermHit>[];
  singles.forEach((w, c) {
    if (c >= o.minCount) hits.add(TermHit(w.toLowerCase(), c));
  });
  phrases.forEach((p, c) {
    if (c >= o.minCount * 2) hits.add(TermHit(p.toLowerCase(), c));
  });
  hits.sort((x, y) {
    final d = y.count.compareTo(x.count);
    return d != 0 ? d : x.term.compareTo(y.term);
  });
  return hits.length > o.max ? hits.sublist(0, o.max) : hits;
}

class _RankOpts {
  const _RankOpts(this.max, this.minCount, this.minLen);
  final int max;
  final int minCount;
  final int minLen;
}

class _Job {
  const _Job(this.bytes, this.opts);
  final Uint8List bytes;
  final _RankOpts opts;
}

List<TermHit> _work(_Job j) => _rank(_pdfToText(j.bytes), j.opts);

/// Reads a textbook PDF and returns the terms worth boosting, best first.
/// Throws if the PDF holds no real text (a scan of pictures).
Future<List<TermHit>> extractTerms(
  Uint8List pdfBytes, {
  int max = 250,
  int minCount = 4,
  int minLen = 5,
}) async {
  final hits = await compute(_work, _Job(pdfBytes, _RankOpts(max, minCount, minLen)));
  if (hits.isEmpty) {
    throw Exception(
        'No usable text. This PDF is probably a scan of pages, which needs OCR.');
  }
  return hits;
}

/// Text already in hand (pasted notes, a syllabus, an AI summary).
List<TermHit> termsFromText(String text,
        {int max = 250, int minCount = 2, int minLen = 5}) =>
    _rank(text, _RankOpts(max, minCount, minLen));
