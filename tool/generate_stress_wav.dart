import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Generates a synthetic 44.1 kHz, 16-bit mono WAV file (default 512 MB,
/// ~96 minutes) in `build/stress_512mb.wav` for local SLA stress testing
/// without committing large binary files to Git (`06_qa_and_testing.md` §6.6).
///
/// Usage:
///   dart run tool/generate_stress_wav.dart [target_mb] [output_path]
Future<void> main(List<String> args) async {
  final targetMb = args.isNotEmpty ? int.tryParse(args[0]) ?? 512 : 512;
  final outPath = args.length > 1 ? args[1] : 'build/stress_${targetMb}mb.wav';
  const sampleRate = 44100;
  const channels = 1;
  const bitsPerSample = 16;

  final totalBytes = targetMb * 1024 * 1024;
  final dataBytes = totalBytes - 44;
  final outFile = File(outPath);
  await outFile.parent.create(recursive: true);

  final sink = outFile.openWrite();
  final header = ByteData(44);
  header.setUint8(0, 0x52);
  header.setUint8(1, 0x49);
  header.setUint8(2, 0x46);
  header.setUint8(3, 0x46);
  header.setUint32(4, 36 + dataBytes, Endian.little);
  header.setUint8(8, 0x57);
  header.setUint8(9, 0x41);
  header.setUint8(10, 0x56);
  header.setUint8(11, 0x45);
  header.setUint8(12, 0x66);
  header.setUint8(13, 0x6D);
  header.setUint8(14, 0x74);
  header.setUint8(15, 0x20);
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, bitsPerSample, Endian.little);
  header.setUint8(36, 0x64);
  header.setUint8(37, 0x61);
  header.setUint8(38, 0x74);
  header.setUint8(39, 0x61);
  header.setUint32(40, dataBytes, Endian.little);
  sink.add(header.buffer.asUint8List());

  // 1-second reusable PCM buffer with synthetic 2 kHz frog chirp pulse.
  const chunkSamples = sampleRate;
  final chunk = ByteData(chunkSamples * 2);
  for (var i = 0; i < chunkSamples; i++) {
    final env = i < 4410 ? 0.5 : 0.02;
    final val =
        (env * math.sin(2 * math.pi * 2000 * (i / sampleRate)) * 32000).round();
    chunk.setInt16(i * 2, val, Endian.little);
  }
  final chunkBytes = chunk.buffer.asUint8List();

  var remaining = dataBytes;
  while (remaining > 0) {
    if (remaining >= chunkBytes.length) {
      sink.add(chunkBytes);
      remaining -= chunkBytes.length;
    } else {
      sink.add(chunkBytes.sublist(0, remaining));
      remaining = 0;
    }
  }
  await sink.flush();
  await sink.close();

  stdout.writeln(
    'Generated $outPath (${(await outFile.length() / (1024 * 1024)).toStringAsFixed(2)} MB)',
  );
}
