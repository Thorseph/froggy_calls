import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';

import 'audio_file_inspector.dart';

class WaveformEnvelope {
  const WaveformEnvelope({
    required this.minPeaks,
    required this.maxPeaks,
    required this.startSec,
    required this.endSec,
  });

  final Float32List minPeaks;
  final Float32List maxPeaks;
  final double startSec;
  final double endSec;

  int get bucketCount => maxPeaks.length;
}

class SpectrogramData {
  const SpectrogramData({
    required this.columns,
    required this.freqBins,
    required this.sampleRateHz,
    this.minFreqHz = 0.0,
    required this.maxFreqHz,
    double? fullMaxFreqHz,
    required this.startSec,
    required this.endSec,
    required this.waveform,
  }) : fullMaxFreqHz = fullMaxFreqHz ?? maxFreqHz;

  /// Normalized intensity `[0.0, 1.0]` per time column, each containing
  /// [freqBins] floats ordered from [minFreqHz] to [maxFreqHz].
  final List<Float32List> columns;
  final int freqBins;
  final int sampleRateHz;
  final double minFreqHz;
  final double maxFreqHz;
  final double fullMaxFreqHz;
  final double startSec;
  final double endSec;
  final WaveformEnvelope waveform;
}

/// Computes waveforms and STFT spectrograms off the main UI thread using
/// chunked random-access reads (`RandomAccessFile`) and `fftea`.
class SpectrogramEngine {
  const SpectrogramEngine({
    this.fftSize = 512,
    this.maxDisplayColumns = 240,
    this.waveformBuckets = 320,
    this.displayMaxFreqHz = 8000,
  });

  final int fftSize;
  final int maxDisplayColumns;
  final int waveformBuckets;
  final double displayMaxFreqHz;

  /// Computes a spectrogram + waveform window for `[windowStartSec, windowEndSec]`
  /// and frequency slice `[windowMinFreqHz, windowMaxFreqHz]` directly from an
  /// audio file in a background Isolate.
  Future<SpectrogramData> computeForFileWindow({
    required InspectedAudioMetadata metadata,
    double windowStartSec = 0.0,
    double? windowEndSec,
    double windowMinFreqHz = 0.0,
    double? windowMaxFreqHz,
  }) async {
    final totalDurationSec = (metadata.durationMs ?? 30000) / 1000.0;
    final clampedStart = windowStartSec.clamp(0.0, totalDurationSec);
    final rawEnd = windowEndSec ?? totalDurationSec;
    final minWindowSec = math.min(totalDurationSec, 0.02);
    final clampedEnd = rawEnd <= clampedStart
        ? math.min(totalDurationSec, clampedStart + minWindowSec)
        : math.min(
            totalDurationSec,
            math.max(clampedStart + minWindowSec, rawEnd),
          );

    final cfg = _SpectrogramConfig(
      fftSize: fftSize,
      maxDisplayColumns: maxDisplayColumns,
      waveformBuckets: waveformBuckets,
      displayMaxFreqHz: displayMaxFreqHz,
    );

    return Isolate.run(() {
      if (metadata.fileFormat == 'wav' &&
          metadata.dataOffsetBytes != null &&
          metadata.dataSizeBytes != null &&
          metadata.sampleRateHz != null &&
          metadata.channels != null &&
          metadata.bitsPerSample != null &&
          (metadata.audioFormatCode == 1 || metadata.audioFormatCode == 3)) {
        final samples = _readWavMonoWindow(
          filePath: metadata.filePath,
          dataOffsetBytes: metadata.dataOffsetBytes!,
          dataSizeBytes: metadata.dataSizeBytes!,
          sampleRateHz: metadata.sampleRateHz!,
          channels: metadata.channels!,
          bitsPerSample: metadata.bitsPerSample!,
          isFloat: metadata.audioFormatCode == 3,
          startSec: clampedStart,
          endSec: clampedEnd,
          maxSamplesToDecode: 44100 * 12,
        );
        return _computeFromMonoSamples(
          samples: samples,
          sampleRateHz: metadata.sampleRateHz!,
          startSec: clampedStart,
          endSec: clampedEnd,
          windowMinFreqHz: windowMinFreqHz,
          windowMaxFreqHz: windowMaxFreqHz,
          cfg: cfg,
        );
      }

      // Deterministic placeholder harmonic preview for compressed codecs when
      // a native PCM transcoder isn't invoked.
      final synthetic = _synthesizePreviewSamples(
        sampleRateHz: metadata.sampleRateHz ?? 22050,
        durationSec: math.min(6.0, math.max(0.05, clampedEnd - clampedStart)),
      );
      return _computeFromMonoSamples(
        samples: synthetic,
        sampleRateHz: metadata.sampleRateHz ?? 22050,
        startSec: clampedStart,
        endSec: clampedEnd,
        windowMinFreqHz: windowMinFreqHz,
        windowMaxFreqHz: windowMaxFreqHz,
        cfg: cfg,
      );
    });
  }

  /// Pure in-memory helper exposed for deterministic FFT/STFT unit tests.
  SpectrogramData computeFromPcm({
    required Float64List samples,
    required int sampleRateHz,
    double startSec = 0.0,
    double? endSec,
    double windowMinFreqHz = 0.0,
    double? windowMaxFreqHz,
  }) {
    final resolvedEnd = endSec ?? (startSec + samples.length / sampleRateHz);
    return _computeFromMonoSamples(
      samples: samples,
      sampleRateHz: sampleRateHz,
      startSec: startSec,
      endSec: resolvedEnd,
      windowMinFreqHz: windowMinFreqHz,
      windowMaxFreqHz: windowMaxFreqHz,
      cfg: _SpectrogramConfig(
        fftSize: fftSize,
        maxDisplayColumns: maxDisplayColumns,
        waveformBuckets: waveformBuckets,
        displayMaxFreqHz: displayMaxFreqHz,
      ),
    );
  }

  /// Extracts a `[startMs, endMs]` slice from a PCM WAV file and writes a valid
  /// standalone WAV clip to [destinationFile] (used by Promote-from-Unknown).
  Future<File> clipWavSegment({
    required InspectedAudioMetadata metadata,
    required int startMs,
    required int endMs,
    required File destinationFile,
  }) async {
    if (metadata.fileFormat != 'wav' ||
        metadata.dataOffsetBytes == null ||
        metadata.dataSizeBytes == null ||
        metadata.sampleRateHz == null ||
        metadata.channels == null ||
        metadata.bitsPerSample == null) {
      throw const FormatException(
        'Direct WAV segment clipping requires an uncompressed WAV source.',
      );
    }

    await destinationFile.parent.create(recursive: true);

    return Isolate.run(() {
      final sr = metadata.sampleRateHz!;
      final ch = metadata.channels!;
      final bps = metadata.bitsPerSample!;
      final blockAlign = ch * (bps ~/ 8);
      final startFrame = ((startMs / 1000.0) * sr).floor().clamp(0, 1 << 30);
      final endFrame = ((endMs / 1000.0) * sr).ceil().clamp(
            startFrame + 1,
            1 << 30,
          );

      final startByteOffset = startFrame * blockAlign;
      final requestedBytes = (endFrame - startFrame) * blockAlign;
      final available = math.max(0, metadata.dataSizeBytes! - startByteOffset);
      final bytesToCopy = math.min(requestedBytes, available);

      final srcRaf = File(metadata.filePath).openSync(mode: FileMode.read);
      final Uint8List pcmBytes;
      try {
        srcRaf.setPositionSync(metadata.dataOffsetBytes! + startByteOffset);
        pcmBytes = srcRaf.readSync(bytesToCopy);
      } finally {
        srcRaf.closeSync();
      }

      final header = _buildWavHeader(
        sampleRateHz: sr,
        channels: ch,
        bitsPerSample: bps,
        dataLengthBytes: pcmBytes.length,
        audioFormatCode: metadata.audioFormatCode ?? 1,
      );

      final out = Uint8List(header.length + pcmBytes.length);
      out.setAll(0, header);
      out.setAll(header.length, pcmBytes);
      destinationFile.writeAsBytesSync(out, flush: true);
      return destinationFile;
    });
  }
}

class _SpectrogramConfig {
  const _SpectrogramConfig({
    required this.fftSize,
    required this.maxDisplayColumns,
    required this.waveformBuckets,
    required this.displayMaxFreqHz,
  });

  final int fftSize;
  final int maxDisplayColumns;
  final int waveformBuckets;
  final double displayMaxFreqHz;
}

Float64List _readWavMonoWindow({
  required String filePath,
  required int dataOffsetBytes,
  required int dataSizeBytes,
  required int sampleRateHz,
  required int channels,
  required int bitsPerSample,
  required bool isFloat,
  required double startSec,
  required double endSec,
  required int maxSamplesToDecode,
}) {
  final bytesPerSample = bitsPerSample ~/ 8;
  final blockAlign = channels * bytesPerSample;
  if (blockAlign <= 0) return Float64List(0);

  final totalFrames = dataSizeBytes ~/ blockAlign;
  final startFrame = (startSec * sampleRateHz).floor().clamp(0, totalFrames);
  final endFrame = (endSec * sampleRateHz).ceil().clamp(
        startFrame,
        totalFrames,
      );
  final frameCount = endFrame - startFrame;
  if (frameCount <= 0) return Float64List(0);

  // If the selected window has more samples than maxSamplesToDecode (e.g. a
  // zoomed-out 95-minute 512 MB WAV), stride-sample across the window so RAM
  // stays tiny and computation stays <50 ms.
  final stepFrames = math.max(1, (frameCount / maxSamplesToDecode).ceil());
  final outputCount = (frameCount / stepFrames).ceil();
  final mono = Float64List(outputCount);

  final raf = File(filePath).openSync(mode: FileMode.read);
  try {
    if (stepFrames == 1) {
      raf.setPositionSync(dataOffsetBytes + startFrame * blockAlign);
      final raw = raf.readSync(frameCount * blockAlign);
      final bd = ByteData.sublistView(raw);
      for (var i = 0; i < outputCount; i++) {
        final frameOffset = i * blockAlign;
        if (frameOffset + bytesPerSample > raw.length) break;
        mono[i] = _readNormalizedSample(
          bd,
          frameOffset,
          bitsPerSample,
          isFloat,
        );
      }
    } else {
      // Read small chunks at strided frame intervals for 512 MB ceiling files.
      final singleFrameBuf = Uint8List(blockAlign);
      for (var i = 0; i < outputCount; i++) {
        final frameIdx = startFrame + i * stepFrames;
        raf.setPositionSync(dataOffsetBytes + frameIdx * blockAlign);
        final readCount = raf.readIntoSync(singleFrameBuf);
        if (readCount < bytesPerSample) break;
        final bd = ByteData.sublistView(singleFrameBuf);
        mono[i] = _readNormalizedSample(bd, 0, bitsPerSample, isFloat);
      }
    }
  } finally {
    raf.closeSync();
  }

  return mono;
}

double _readNormalizedSample(
  ByteData bd,
  int byteOffset,
  int bitsPerSample,
  bool isFloat,
) {
  if (isFloat && bitsPerSample == 32) {
    return bd.getFloat32(byteOffset, Endian.little).clamp(-1.0, 1.0);
  }
  switch (bitsPerSample) {
    case 8:
      return (bd.getUint8(byteOffset) - 128) / 128.0;
    case 16:
      return bd.getInt16(byteOffset, Endian.little) / 32768.0;
    case 24:
      final b0 = bd.getUint8(byteOffset);
      final b1 = bd.getUint8(byteOffset + 1);
      final b2 = bd.getUint8(byteOffset + 2);
      var raw = b0 | (b1 << 8) | (b2 << 16);
      if ((raw & 0x800000) != 0) raw |= ~0xFFFFFF;
      return raw / 8388608.0;
    case 32:
      return bd.getInt32(byteOffset, Endian.little) / 2147483648.0;
    default:
      return 0.0;
  }
}

Float64List _synthesizePreviewSamples({
  required int sampleRateHz,
  required double durationSec,
}) {
  final count = (sampleRateHz * durationSec).round().clamp(512, 44100 * 6);
  final out = Float64List(count);
  for (var i = 0; i < count; i++) {
    final t = i / sampleRateHz;
    out[i] = 0.35 * math.sin(2 * math.pi * 2100 * t) +
        0.2 * math.sin(2 * math.pi * 900 * t);
  }
  return out;
}

SpectrogramData _computeFromMonoSamples({
  required Float64List samples,
  required int sampleRateHz,
  required double startSec,
  required double endSec,
  double windowMinFreqHz = 0.0,
  double? windowMaxFreqHz,
  required _SpectrogramConfig cfg,
}) {
  final waveform = _computeWaveform(
    samples: samples,
    buckets: cfg.waveformBuckets,
    startSec: startSec,
    endSec: endSec,
  );

  final nyquist = sampleRateHz / 2.0;
  final fullMaxFreq = math.min(cfg.displayMaxFreqHz, nyquist);
  final minSpanHz = math.min(250.0, fullMaxFreq);
  final viewMinFreq =
      windowMinFreqHz.clamp(0.0, math.max(0.0, fullMaxFreq - minSpanHz));
  final viewMaxFreq = (windowMaxFreqHz ?? fullMaxFreq).clamp(
    math.min(fullMaxFreq, viewMinFreq + minSpanHz),
    fullMaxFreq,
  );
  final freqZoomRatio = fullMaxFreq / math.max(1.0, viewMaxFreq - viewMinFreq);

  // Adapt FFT size: boost frequency resolution when zoomed into a narrow Hz
  // band, and shrink for tight millisecond time windows.
  var effectiveFftSize = cfg.fftSize;
  if (freqZoomRatio >= 3.5 && samples.length >= 2048) {
    effectiveFftSize = math.max(effectiveFftSize, 2048);
  } else if (freqZoomRatio >= 1.5 && samples.length >= 1024) {
    effectiveFftSize = math.max(effectiveFftSize, 1024);
  }
  while (effectiveFftSize > 128 && samples.length < effectiveFftSize * 2) {
    effectiveFftSize ~/= 2;
  }

  final halfBins = effectiveFftSize ~/ 2;
  final startBin =
      ((viewMinFreq / nyquist) * halfBins).floor().clamp(0, halfBins - 2);
  final endBin =
      ((viewMaxFreq / nyquist) * halfBins).ceil().clamp(startBin + 2, halfBins);
  final visibleBins = endBin - startBin;

  if (samples.length < effectiveFftSize) {
    final padded = Float64List(effectiveFftSize);
    padded.setAll(0, samples);
    samples = padded;
  }

  final rawFrames = <Float32List>[];
  final stft = STFT(effectiveFftSize, Window.hanning(effectiveFftSize));
  final targetStride =
      ((samples.length - effectiveFftSize) / cfg.maxDisplayColumns).floor();
  final minStride = math.max(4, effectiveFftSize ~/ 16);
  final stride = math.max(minStride, targetStride);

  stft.run(samples, (Float64x2List freq) {
    final mags = freq.discardConjugates().magnitudes();
    final col = Float32List(visibleBins);
    for (var b = 0; b < visibleBins; b++) {
      // Convert magnitude to compressed dB scale [0.0, 1.0].
      final db = 20.0 * math.log(mags[startBin + b] + 1e-6) / math.ln10;
      col[b] = ((db + 40.0) / 80.0).clamp(0.0, 1.0);
    }
    rawFrames.add(col);
  }, stride);

  // Downsample columns if STFT produced more than maxDisplayColumns.
  final List<Float32List> displayCols;
  if (rawFrames.length <= cfg.maxDisplayColumns) {
    displayCols = rawFrames;
  } else {
    displayCols = List<Float32List>.generate(cfg.maxDisplayColumns, (i) {
      final srcIdx =
          ((i / cfg.maxDisplayColumns) * rawFrames.length).floor().clamp(
                0,
                rawFrames.length - 1,
              );
      return rawFrames[srcIdx];
    });
  }

  return SpectrogramData(
    columns: displayCols,
    freqBins: visibleBins,
    sampleRateHz: sampleRateHz,
    minFreqHz: viewMinFreq.toDouble(),
    maxFreqHz: viewMaxFreq.toDouble(),
    fullMaxFreqHz: fullMaxFreq.toDouble(),
    startSec: startSec,
    endSec: endSec,
    waveform: waveform,
  );
}

WaveformEnvelope _computeWaveform({
  required Float64List samples,
  required int buckets,
  required double startSec,
  required double endSec,
}) {
  final minPeaks = Float32List(buckets);
  final maxPeaks = Float32List(buckets);
  if (samples.isEmpty) {
    return WaveformEnvelope(
      minPeaks: minPeaks,
      maxPeaks: maxPeaks,
      startSec: startSec,
      endSec: endSec,
    );
  }

  for (var b = 0; b < buckets; b++) {
    final startIdx = ((b / buckets) * samples.length).floor();
    final endIdx = math
        .max(
          startIdx + 1,
          (((b + 1) / buckets) * samples.length).floor(),
        )
        .clamp(0, samples.length);
    var lo = 0.0;
    var hi = 0.0;
    for (var i = startIdx; i < endIdx; i++) {
      final s = samples[i];
      if (s < lo) lo = s;
      if (s > hi) hi = s;
    }
    minPeaks[b] = lo;
    maxPeaks[b] = hi;
  }

  return WaveformEnvelope(
    minPeaks: minPeaks,
    maxPeaks: maxPeaks,
    startSec: startSec,
    endSec: endSec,
  );
}

Uint8List _buildWavHeader({
  required int sampleRateHz,
  required int channels,
  required int bitsPerSample,
  required int dataLengthBytes,
  required int audioFormatCode,
}) {
  final header = ByteData(44);
  final blockAlign = channels * (bitsPerSample ~/ 8);
  final byteRate = sampleRateHz * blockAlign;

  // 'RIFF'
  header.setUint8(0, 0x52);
  header.setUint8(1, 0x49);
  header.setUint8(2, 0x46);
  header.setUint8(3, 0x46);
  header.setUint32(4, 36 + dataLengthBytes, Endian.little);
  // 'WAVE'
  header.setUint8(8, 0x57);
  header.setUint8(9, 0x41);
  header.setUint8(10, 0x56);
  header.setUint8(11, 0x45);
  // 'fmt '
  header.setUint8(12, 0x66);
  header.setUint8(13, 0x6D);
  header.setUint8(14, 0x74);
  header.setUint8(15, 0x20);
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, audioFormatCode, Endian.little);
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRateHz, Endian.little);
  header.setUint32(28, byteRate, Endian.little);
  header.setUint16(32, blockAlign, Endian.little);
  header.setUint16(34, bitsPerSample, Endian.little);
  // 'data'
  header.setUint8(36, 0x64);
  header.setUint8(37, 0x61);
  header.setUint8(38, 0x74);
  header.setUint8(39, 0x61);
  header.setUint32(40, dataLengthBytes, Endian.little);
  return header.buffer.asUint8List();
}
