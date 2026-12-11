import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Description of a streaming transducer model (base model or teacher pack).
class ModelSpec {
  ModelSpec({
    required this.id,
    required this.name,
    required this.encoder,
    required this.decoder,
    required this.joiner,
    this.tokens = 'tokens.txt',
    this.modelType = '',
    this.bpeVocab,
    this.sizeMb = 0,
    this.baseUrls = const [],
    this.note = '',
  });

  final String id;
  final String name;
  final String encoder;
  final String decoder;
  final String joiner;
  final String tokens;
  final String modelType;

  /// Optional bpe.vocab in the pack; if missing we use the bundled one
  /// (valid for the LibriSpeech-BPE-500 English models below and anything
  /// fine-tuned from them).
  final String? bpeVocab;
  final int sizeMb;

  /// Folder URLs the files are downloaded from (tried in order).
  final List<String> baseUrls;
  final String note;

  List<String> get files =>
      [encoder, decoder, joiner, tokens, if (bpeVocab != null) bpeVocab!];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'encoder': encoder,
        'decoder': decoder,
        'joiner': joiner,
        'tokens': tokens,
        'modelType': modelType,
        if (bpeVocab != null) 'bpeVocab': bpeVocab,
        'sizeMb': sizeMb,
        'baseUrls': baseUrls,
        'note': note,
      };

  factory ModelSpec.fromJson(Map<String, dynamic> j) => ModelSpec(
        id: j['id'] as String,
        name: j['name'] as String,
        encoder: j['encoder'] as String,
        decoder: j['decoder'] as String,
        joiner: j['joiner'] as String,
        tokens: (j['tokens'] as String?) ?? 'tokens.txt',
        modelType: (j['modelType'] as String?) ?? '',
        bpeVocab: j['bpeVocab'] as String?,
        sizeMb: (j['sizeMb'] as num?)?.toInt() ?? 0,
        baseUrls: ((j['baseUrls'] as List?) ?? []).cast<String>(),
        note: (j['note'] as String?) ?? '',
      );
}

/// Built-in downloadable models (official sherpa-onnx models, Apache-2.0).
/// Same files are also in the GitHub release:
/// https://github.com/k2-fsa/sherpa-onnx/releases/tag/asr-models
final List<ModelSpec> builtInModels = [
  ModelSpec(
    id: 'en-20m',
    name: 'English small 20M',
    encoder: 'encoder-epoch-99-avg-1.int8.onnx',
    decoder: 'decoder-epoch-99-avg-1.onnx',
    joiner: 'joiner-epoch-99-avg-1.int8.onnx',
    modelType: 'zipformer',
    sizeMb: 46,
    note: 'Fastest. Best for old phones.',
    baseUrls: [
      'https://huggingface.co/csukuangfj/sherpa-onnx-streaming-zipformer-en-20M-2023-02-17/resolve/main/',
      'https://hf-mirror.com/csukuangfj/sherpa-onnx-streaming-zipformer-en-20M-2023-02-17/resolve/main/',
    ],
  ),
  ModelSpec(
    id: 'en-70m',
    name: 'English medium · INT8',
    encoder: 'encoder-epoch-99-avg-1-chunk-16-left-128.int8.onnx',
    decoder: 'decoder-epoch-99-avg-1-chunk-16-left-128.onnx',
    joiner: 'joiner-epoch-99-avg-1-chunk-16-left-128.int8.onnx',
    modelType: 'zipformer2',
    sizeMb: 75,
    note: 'More accurate, a bit slower.',
    baseUrls: [
      'https://huggingface.co/csukuangfj/sherpa-onnx-streaming-zipformer-en-2023-06-26/resolve/main/',
      'https://hf-mirror.com/csukuangfj/sherpa-onnx-streaming-zipformer-en-2023-06-26/resolve/main/',
    ],
  ),
  ModelSpec(
    id: 'en-70m-fp32',
    name: 'English medium · Full precision',
    encoder: 'encoder-epoch-99-avg-1-chunk-16-left-128.onnx',
    decoder: 'decoder-epoch-99-avg-1-chunk-16-left-128.onnx',
    joiner: 'joiner-epoch-99-avg-1-chunk-16-left-128.onnx',
    modelType: 'zipformer2',
    sizeMb: 255,
    note: 'Full-precision 70M model. Largest download; recommended only for '
        'phones with at least 8 GB RAM.',
    baseUrls: [
      'https://huggingface.co/csukuangfj/sherpa-onnx-streaming-zipformer-en-2023-06-26/resolve/main/',
      'https://hf-mirror.com/csukuangfj/sherpa-onnx-streaming-zipformer-en-2023-06-26/resolve/main/',
    ],
  ),
];

ModelSpec recommendModelForDevice({
  required int physicalRamMb,
  required bool isLowRamDevice,
}) {
  final recommendedId = isLowRamDevice || physicalRamMb < 4096
      ? 'en-20m'
      : physicalRamMb < 8192
          ? 'en-70m'
          : 'en-70m-fp32';
  return builtInModels.firstWhere((model) => model.id == recommendedId);
}

/// Paths of an installed model, ready to hand to sherpa-onnx.
class InstalledModel {
  InstalledModel(this.spec, this.dir);
  final ModelSpec spec;
  final String dir;

  String path(String f) => p.join(dir, f);
  String get encoder => path(spec.encoder);
  String get decoder => path(spec.decoder);
  String get joiner => path(spec.joiner);
  String get tokens => path(spec.tokens);
  String get bpeVocab => path(spec.bpeVocab ?? 'bpe.vocab');
}

typedef Progress = void Function(String file, int received, int total);

class ModelManager {
  ModelManager._(this.root);
  final Directory root;

  static Future<ModelManager> create() async {
    final support = await getApplicationSupportDirectory();
    final root = Directory(p.join(support.path, 'models'));
    await root.create(recursive: true);
    return ModelManager._(root);
  }

  File get _registry => File(p.join(root.path, 'registry.json'));

  Future<List<ModelSpec>> installed() async {
    if (!await _registry.exists()) return [];
    try {
      final list = jsonDecode(await _registry.readAsString()) as List;
      final specs =
          list.map((e) => ModelSpec.fromJson(e as Map<String, dynamic>));
      final out = <ModelSpec>[];
      for (final s in specs) {
        if (await _complete(s)) out.add(s);
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<bool> _complete(ModelSpec s) async {
    final dir = p.join(root.path, s.id);
    for (final f in [s.encoder, s.decoder, s.joiner, s.tokens]) {
      if (!await File(p.join(dir, f)).exists()) return false;
    }
    return true;
  }

  Future<InstalledModel?> get(String? id) async {
    final all = await installed();
    if (all.isEmpty) return null;
    final s = all.firstWhere((m) => m.id == id, orElse: () => all.first);
    return InstalledModel(s, p.join(root.path, s.id));
  }

  Future<void> _saveRegistry(List<ModelSpec> specs) async {
    await _registry
        .writeAsString(jsonEncode(specs.map((s) => s.toJson()).toList()));
  }

  /// Downloads every file of [spec]. Tries each base URL in turn.
  Future<void> download(ModelSpec spec, {Progress? onProgress}) async {
    final dir = Directory(p.join(root.path, spec.id));
    await dir.create(recursive: true);

    for (final f in spec.files) {
      final dest = File(p.join(dir.path, f));
      if (await dest.exists() && await dest.length() > 0) continue;
      Object? lastErr;
      var ok = false;
      for (final base in spec.baseUrls) {
        try {
          await _fetch(Uri.parse(base + f), dest, (r, t) {
            onProgress?.call(f, r, t);
          });
          ok = true;
          break;
        } catch (e) {
          lastErr = e;
        }
      }
      if (!ok) throw Exception('Could not download $f: $lastErr');
    }

    // Hotword support needs bpe.vocab; use the bundled one if the pack has none.
    if (spec.bpeVocab == null) {
      final vocab = File(p.join(dir.path, 'bpe.vocab'));
      if (!await vocab.exists()) {
        final data = await rootBundle.loadString('assets/model/bpe.vocab');
        await vocab.writeAsString(data);
      }
    }

    final list = await installed();
    list.removeWhere((s) => s.id == spec.id);
    list.add(spec);
    await _saveRegistry(list);
  }

  /// Teacher pack: a folder URL containing pack.json plus the model files.
  /// pack.json example:
  /// {"id":"sharma-v3","name":"Sharma v3","encoder":"encoder.int8.onnx",
  ///  "decoder":"decoder.onnx","joiner":"joiner.int8.onnx",
  ///  "tokens":"tokens.txt","modelType":"zipformer"}
  Future<ModelSpec> downloadPack(String folderUrl, {Progress? onProgress}) async {
    var base = folderUrl.trim();
    if (base.endsWith('pack.json')) {
      base = base.substring(0, base.length - 'pack.json'.length);
    }
    if (!base.endsWith('/')) base = '$base/';
    final tmp = File(p.join(root.path, 'pack-tmp.json'));
    await _fetch(Uri.parse('${base}pack.json'), tmp, (_, __) {});
    final j = jsonDecode(await tmp.readAsString()) as Map<String, dynamic>;
    await tmp.delete();
    j['baseUrls'] = [base];
    final spec = ModelSpec.fromJson(j);
    await download(spec, onProgress: onProgress);
    return spec;
  }

  Future<void> remove(String id) async {
    final dir = Directory(p.join(root.path, id));
    if (await dir.exists()) await dir.delete(recursive: true);
    final list = await installed();
    list.removeWhere((s) => s.id == id);
    await _saveRegistry(list);
  }

  Future<void> _fetch(
      Uri url, File dest, void Function(int, int) progress) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final part = File('${dest.path}.part');
    try {
      final req = await client.getUrl(url);
      req.followRedirects = true;
      req.maxRedirects = 10;
      final res = await req.close();
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode}', uri: url);
      }
      final total = res.contentLength;
      var got = 0;
      final sink = part.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        got += chunk.length;
        progress(got, total);
      }
      await sink.close();
      await part.rename(dest.path);
    } finally {
      client.close(force: true);
      if (await part.exists()) await part.delete();
    }
  }
}
