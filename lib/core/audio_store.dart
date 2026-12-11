import 'dart:io';
import 'dart:typed_data';

/// Lecture audio is stored as raw 16 kHz mono G.711 mu-law
/// (1 byte per sample = ~58 MB per hour of kept audio). It is only kept until
/// the next day; clips that are needed for training are saved as WAV.
class AudioStore {
  static const sampleRate = 16000;

  AudioStore(this.path);
  final String path;
  RandomAccessFile? _raf;
  int _samples = 0;

  /// Seconds written so far (= current position in the full lecture audio).
  double get seconds => _samples / sampleRate;

  Future<void> open() async {
    final f = File(path);
    await f.parent.create(recursive: true);
    _raf = await f.open(mode: FileMode.append);
    _samples = await _raf!.length();
  }

  void add(Int16List pcm) {
    final out = Uint8List(pcm.length);
    for (var i = 0; i < pcm.length; i++) {
      out[i] = _linearToUlaw(pcm[i]);
    }
    // synchronous small writes (~1.6 KB per 100 ms) so the file on disk is
    // always complete and clips can be cut while recording continues
    _raf?.writeFromSync(out);
    _samples += pcm.length;
  }

  Future<void> close() async {
    await _raf?.close();
    _raf = null;
  }

  /// Cuts [from, to) seconds out of a mu-law file and writes a 16-bit WAV.
  static Future<File?> extractWav(
      String ulawPath, double from, double to, String outPath) async {
    final f = File(ulawPath);
    if (!await f.exists()) return null;
    final len = await f.length();
    final a = (from * sampleRate).floor().clamp(0, len);
    final b = (to * sampleRate).ceil().clamp(0, len);
    if (b <= a) return null;
    final raf = await f.open();
    try {
      await raf.setPosition(a);
      final bytes = await raf.read(b - a);
      final pcm = Int16List(bytes.length);
      for (var i = 0; i < bytes.length; i++) {
        pcm[i] = _ulawToLinear(bytes[i]);
      }
      final out = File(outPath);
      await out.parent.create(recursive: true);
      await out.writeAsBytes(wavBytes(pcm));
      return out;
    } finally {
      await raf.close();
    }
  }

  static Uint8List wavBytes(Int16List pcm) {
    final dataLen = pcm.length * 2;
    final b = ByteData(44 + dataLen);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    b.setUint32(4, 36 + dataLen, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little); // PCM
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, sampleRate, Endian.little);
    b.setUint32(28, sampleRate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    str(36, 'data');
    b.setUint32(40, dataLen, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      b.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }

  // ---- G.711 mu-law ----
  static const _bias = 0x84;
  static const _clip = 32635;

  static int _linearToUlaw(int sample) {
    var sign = (sample >> 8) & 0x80;
    if (sign != 0) sample = -sample;
    if (sample > _clip) sample = _clip;
    sample += _bias;
    var exponent = 7;
    for (var mask = 0x4000; (sample & mask) == 0 && exponent > 0; mask >>= 1) {
      exponent--;
    }
    final mantissa = (sample >> (exponent + 3)) & 0x0F;
    return (~(sign | (exponent << 4) | mantissa)) & 0xFF;
  }

  static int _ulawToLinear(int u) {
    u = ~u & 0xFF;
    final sign = u & 0x80;
    final exponent = (u >> 4) & 0x07;
    final mantissa = u & 0x0F;
    var sample = ((mantissa << 3) + _bias) << exponent;
    sample -= _bias;
    return sign != 0 ? -sample : sample;
  }
}
