import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';

import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

import 'model_manager.dart';
import 'models.dart';

bool _bindingsReady = false;

/// Thin wrapper around a sherpa-onnx streaming recognizer.
class AsrEngine {
  AsrEngine._(this._rec, this.modelId, this.onlineModelEndpoint);

  final so.OnlineRecognizer _rec;
  final String modelId;
  final String onlineModelEndpoint;
  so.OnlineStream? _stream;
  String _hotwords = '';

  static AsrEngine create(InstalledModel m,
      {int threads = 2,
      double hotwordScore = 2.0,
      String? onlineModelEndpoint,
      String? offlineModelId}) {
    if (offlineModelId != null && offlineModelId != m.spec.id) {
      throw ArgumentError.value(
          offlineModelId, 'offlineModelId', 'does not match the loaded model');
    }
    if (!_bindingsReady) {
      so.initBindings();
      _bindingsReady = true;
    }
    final config = so.OnlineRecognizerConfig(
      model: so.OnlineModelConfig(
        transducer: so.OnlineTransducerModelConfig(
          encoder: m.encoder,
          decoder: m.decoder,
          joiner: m.joiner,
        ),
        tokens: m.tokens,
        numThreads: threads,
        modelType: m.spec.modelType,
        // needed so plain-English hotwords can be turned into BPE tokens
        modelingUnit: 'bpe',
        bpeVocab: m.bpeVocab,
        debug: false,
      ),
      // modified_beam_search is required for hotwords (contextual biasing)
      decodingMethod: 'modified_beam_search',
      maxActivePaths: 4,
      enableEndpoint: true,
      rule1MinTrailingSilence: 2.4,
      rule2MinTrailingSilence: 0.9,
      rule3MinUtteranceLength: 15,
      hotwordsScore: hotwordScore,
    );
    return AsrEngine._(so.OnlineRecognizer(config), m.spec.id,
        onlineModelEndpoint ?? '');
  }

  /// Hotwords are applied when a new stream starts (every segment),
  /// so corrections take effect within the same lecture.
  void setHotwords(List<String> words) {
    _hotwords = words
        .map((w) => w.toUpperCase().replaceAll(RegExp(r"[^A-Z' ]"), ' ').trim())
        .where((w) => w.isNotEmpty)
        .toSet()
        .join('/');
  }

  void newStream() {
    _stream?.free();
    _stream = _hotwords.isEmpty
        ? _rec.createStream()
        : _rec.createStream(hotwords: _hotwords);
  }

  /// Feeds audio and decodes. Returns true if an endpoint (silence) was hit.
  bool accept(Float32List samples) {
    _stream ??= _hotwords.isEmpty
        ? _rec.createStream()
        : _rec.createStream(hotwords: _hotwords);
    final s = _stream!;
    s.acceptWaveform(samples: samples, sampleRate: 16000);
    while (_rec.isReady(s)) {
      _rec.decode(s);
    }
    return _rec.isEndpoint(s);
  }

  /// Words of the current segment so far, times relative to segment start.
  List<Word> currentWords() {
    final s = _stream;
    if (s == null) return [];
    final r = _rec.getResult(s);
    return tokensToWords(r.tokens, r.timestamps);
  }

  /// Ends the current segment. A fresh stream is made so new hotwords apply.
  void endSegment() => newStream();

  void dispose() {
    _stream?.free();
    _stream = null;
    _rec.free();
  }

  /// Sends one complete WAV segment to the configured multipart transcription
  /// endpoint, which must return a JSON object with a string `text` field.
  Future<String> transcribeOnline(Uint8List wavBytes) async {
    final uri = Uri.tryParse(onlineModelEndpoint);
    if (uri == null ||
        !uri.hasAuthority ||
        !const {'http', 'https'}.contains(uri.scheme)) {
      throw const FormatException('Invalid transcription endpoint URL');
    }

    final boundary =
        'lecture-sync-${DateTime.now().microsecondsSinceEpoch}';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType(
        'multipart',
        'form-data',
        parameters: {'boundary': boundary},
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.add(utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="audio"; filename="segment.wav"\r\n'
        'Content-Type: audio/wav\r\n\r\n',
      ));
      request.add(wavBytes);
      request.add(utf8.encode('\r\n--$boundary--\r\n'));
      final response = await request.close().timeout(const Duration(minutes: 2));
      final body = await utf8.decoder.bind(response).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Transcription endpoint returned HTTP ${response.statusCode}: $body',
          uri: uri,
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic> || decoded['text'] is! String) {
        throw const FormatException(
            'Transcription endpoint response must contain a string "text" field');
      }
      return (decoded['text'] as String).trim();
    } finally {
      client.close(force: true);
    }
  }

  /// BPE tokens ("▁PHO", "TO", ...) -> words with start/end times.
  static List<Word> tokensToWords(List<String> tokens, List<double> ts) {
    final words = <Word>[];
    final buf = StringBuffer();
    double? start;
    for (var i = 0; i < tokens.length; i++) {
      final tok = tokens[i];
      final t = i < ts.length ? ts[i] : (ts.isEmpty ? 0.0 : ts.last);
      final isNew = tok.startsWith('▁');
      final piece = tok.replaceAll('▁', '');
      if (isNew && buf.isNotEmpty) {
        words.add(Word(text: buf.toString(), start: start ?? t, end: t));
        buf.clear();
        start = null;
      }
      if (piece.isEmpty) {
        if (isNew) start = t;
        continue;
      }
      start ??= t;
      buf.write(piece);
    }
    if (buf.isNotEmpty) {
      final s0 = start ?? 0.0;
      final last = ts.isEmpty ? s0 : ts.last;
      words.add(Word(text: buf.toString(), start: s0, end: last + 0.3));
    }
    for (final w in words) {
      w.text = w.text.toLowerCase();
      if (w.end < w.start) w.end = w.start;
    }
    return words;
  }
}

/// PCM16 little-endian bytes -> Int16 samples.
Int16List bytesToInt16(Uint8List bytes) {
  final n = bytes.length ~/ 2;
  final out = Int16List(n);
  final bd = ByteData.sublistView(bytes);
  for (var i = 0; i < n; i++) {
    out[i] = bd.getInt16(i * 2, Endian.little);
  }
  return out;
}

Float32List int16ToFloat(Int16List s) {
  final out = Float32List(s.length);
  for (var i = 0; i < s.length; i++) {
    out[i] = s[i] / 32768.0;
  }
  return out;
}
