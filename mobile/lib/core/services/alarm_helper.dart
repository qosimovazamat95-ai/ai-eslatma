import 'dart:math' as math;
import 'dart:typed_data';

class AlarmHelper {
  /// Generates a bright, audible multi-tone alarm chime WAV (22050 Hz, 16-bit mono)
  static Uint8List buildAlarmWav() {
    const sampleRate = 22050;
    const freqs = [783.99, 987.77, 1174.66, 1567.98, 1174.66, 1567.98];
    const noteDur = 0.17;
    final totalSamples = (sampleRate * (freqs.length * noteDur + 0.45)).toInt();
    final samples = Int16List(totalSamples);

    for (int n = 0; n < freqs.length; n++) {
      final start = (n * noteDur * sampleRate).toInt();
      final len = ((noteDur + 0.32) * sampleRate).toInt();
      final freq = freqs[n];
      for (int i = 0; i < len && (start + i) < totalSamples; i++) {
        final t = i / sampleRate;
        final env = math.min(1.0, t / 0.012) * math.exp(-t * 4.5);
        final wave = (math.sin(2 * math.pi * freq * t) * 0.72 + math.sin(2 * math.pi * freq * 2 * t) * 0.22) * env;
        final mixed = samples[start + i] + (wave * 15000).toInt();
        samples[start + i] = mixed.clamp(-32768, 32767);
      }
    }

    final dataBytes = totalSamples * 2;
    final header = ByteData(44);
    header.setUint32(0, 0x52494646, Endian.big);
    header.setUint32(4, 36 + dataBytes, Endian.little);
    header.setUint32(8, 0x57415645, Endian.big);
    header.setUint32(12, 0x666D7420, Endian.big);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    header.setUint32(36, 0x64617461, Endian.big);
    header.setUint32(40, dataBytes, Endian.little);

    final wav = Uint8List(44 + dataBytes);
    wav.setAll(0, header.buffer.asUint8List());
    wav.setAll(44, samples.buffer.asUint8List());
    return wav;
  }
}
