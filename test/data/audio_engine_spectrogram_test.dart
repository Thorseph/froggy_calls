import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/data/audio_engine/audio_file_inspector.dart';
import 'package:froggy_calls/data/audio_engine/spectrogram_engine.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/data/repositories/recording_repository.dart';
import 'package:froggy_calls/features/workspace/widgets/audio_timeline_canvas.dart';
import 'package:path/path.dart' as p;

Uint8List _buildTestWavBytes({
  required int sampleRateHz,
  required double durationSec,
  required double toneFreqHz,
}) {
  final sampleCount = (sampleRateHz * durationSec).round();
  final dataBytes = sampleCount * 2;
  final bytes = ByteData(44 + dataBytes);

  // RIFF/WAVE header
  bytes.setUint8(0, 0x52);
  bytes.setUint8(1, 0x49);
  bytes.setUint8(2, 0x46);
  bytes.setUint8(3, 0x46);
  bytes.setUint32(4, 36 + dataBytes, Endian.little);
  bytes.setUint8(8, 0x57);
  bytes.setUint8(9, 0x41);
  bytes.setUint8(10, 0x56);
  bytes.setUint8(11, 0x45);
  bytes.setUint8(12, 0x66);
  bytes.setUint8(13, 0x6D);
  bytes.setUint8(14, 0x74);
  bytes.setUint8(15, 0x20);
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little); // PCM
  bytes.setUint16(22, 1, Endian.little); // mono
  bytes.setUint32(24, sampleRateHz, Endian.little);
  bytes.setUint32(28, sampleRateHz * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  bytes.setUint8(36, 0x64);
  bytes.setUint8(37, 0x61);
  bytes.setUint8(38, 0x74);
  bytes.setUint8(39, 0x61);
  bytes.setUint32(40, dataBytes, Endian.little);

  for (var i = 0; i < sampleCount; i++) {
    final t = i / sampleRateHz;
    final val = (math.sin(2 * math.pi * toneFreqHz * t) * 24000).round();
    bytes.setInt16(44 + i * 2, val.clamp(-32768, 32767), Endian.little);
  }
  return bytes.buffer.asUint8List();
}

void main() {
  late Directory tempDir;
  const inspector = AudioFileInspector();
  const engine = SpectrogramEngine();

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('froggy_audio_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AudioFileInspector', () {
    test('parses WAV sample rate, channels, and duration cleanly', () async {
      final wav = File(p.join(tempDir.path, 'treefrog_2s.wav'));
      await wav.writeAsBytes(
        _buildTestWavBytes(
          sampleRateHz: 22050,
          durationSec: 2.0,
          toneFreqHz: 2200,
        ),
      );

      final meta = await inspector.inspect(wav);
      expect(meta.fileFormat, 'wav');
      expect(meta.sampleRateHz, 22050);
      expect(meta.channels, 1);
      expect(meta.bitsPerSample, 16);
      expect(meta.durationMs, inInclusiveRange(1990, 2010));
    });

    test('rejects corrupted WAV header and unsupported formats', () async {
      final badWav = File(p.join(tempDir.path, 'edge_corrupted_header.wav'));
      await badWav.writeAsBytes([0x00, 0x01, 0x02, 0x03]);
      await expectLater(
        () => inspector.inspect(badWav),
        throwsA(isA<UnsupportedAudioFormatException>()),
      );

      final txt = File(p.join(tempDir.path, 'notes.txt'));
      await txt.writeAsString('not audio');
      await expectLater(
        () => inspector.inspect(txt),
        throwsA(isA<UnsupportedAudioFormatException>()),
      );
    });
  });

  group('SpectrogramEngine (fftea STFT & WAV clipping)', () {
    test('detects peak energy at expected 2200 Hz frog call frequency', () {
      const sampleRate = 22050;
      const count = 4096;
      final samples = Float64List(count);
      for (var i = 0; i < count; i++) {
        samples[i] = 0.8 * math.sin(2 * math.pi * 2200 * (i / sampleRate));
      }

      final spec = engine.computeFromPcm(
        samples: samples,
        sampleRateHz: sampleRate,
      );
      expect(spec.columns, isNotEmpty);

      final col = spec.columns.first;
      var maxBin = 0;
      var maxVal = -1.0;
      for (var b = 0; b < col.length; b++) {
        if (col[b] > maxVal) {
          maxVal = col[b];
          maxBin = b;
        }
      }

      // Bin frequency = maxBin * (sampleRate / fftSize)
      final peakFreq = maxBin * (sampleRate / engine.fftSize);
      expect(peakFreq, inInclusiveRange(1900, 2500));
    });

    test('computes window spectrogram from WAV and clips WAV segment',
        () async {
      final wav = File(p.join(tempDir.path, 'chorus_4s.wav'));
      await wav.writeAsBytes(
        _buildTestWavBytes(
          sampleRateHz: 16000,
          durationSec: 4.0,
          toneFreqHz: 1800,
        ),
      );

      final meta = await inspector.inspect(wav);
      final spec = await engine.computeForFileWindow(
        metadata: meta,
        windowStartSec: 0.5,
        windowEndSec: 2.5,
      );
      expect(spec.columns, isNotEmpty);
      expect(spec.waveform.bucketCount, engine.waveformBuckets);

      // Millisecond zoom window (50 ms) adapts FFT/stride and produces columns.
      final msSpec = await engine.computeForFileWindow(
        metadata: meta,
        windowStartSec: 1.0,
        windowEndSec: 1.05,
      );
      expect(msSpec.columns, isNotEmpty);
      expect(msSpec.endSec - msSpec.startSec, closeTo(0.05, 0.005));
      expect(msSpec.waveform.bucketCount, engine.waveformBuckets);

      // Vertical frequency zoom slice (1500-2500 Hz) zooms spectrogram bins & labels.
      final freqZoomSpec = await engine.computeForFileWindow(
        metadata: meta,
        windowStartSec: 0.5,
        windowEndSec: 2.5,
        windowMinFreqHz: 1500,
        windowMaxFreqHz: 2500,
      );
      expect(freqZoomSpec.columns, isNotEmpty);
      expect(freqZoomSpec.minFreqHz, closeTo(1500, 1));
      expect(freqZoomSpec.maxFreqHz, closeTo(2500, 1));
      expect(freqZoomSpec.fullMaxFreqHz, closeTo(8000, 1));

      final clip = File(p.join(tempDir.path, 'clipped_1s.wav'));
      await engine.clipWavSegment(
        metadata: meta,
        startMs: 1000,
        endMs: 2000,
        destinationFile: clip,
      );
      expect(await clip.exists(), isTrue);
      final clipMeta = await inspector.inspect(clip);
      expect(clipMeta.durationMs, inInclusiveRange(980, 1020));
    });
  });

  group('AudioTimelineCanvas widget', () {
    testWidgets(
        'strict 2D hit-testing only opens detection inside box and supports scrubbing',
        (tester) async {
      final samples = Float64List(2048);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = 0.5 * math.sin(2 * math.pi * 2000 * (i / 16000));
      }
      final spec = engine.computeFromPcm(
        samples: samples,
        sampleRateHz: 16000,
        startSec: 0,
        endSec: 10,
      );

      final now = DateTime.now().toUtc();
      final knownSeg = Detection(
        detectionUuid: 'det-known',
        recordingUuid: 'rec-1',
        speciesUuid: 'sp-1',
        labelStatus: 'confirmed',
        startMs: 2000,
        endMs: 5000,
        minFreqHz: 1500,
        maxFreqHz: 3000,
        confidence: 0.92,
        sourceEngine: 'mock',
        reviewerNotes: null,
        syncStatus: 'local_only',
        createdAt: now,
        updatedAt: now,
      );

      Detection? selected;
      double? lastSeekSec;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 300,
              child: AudioTimelineCanvas(
                spectrogram: spec,
                detections: [knownSeg],
                speciesNamesByUuid: const {'sp-1': 'Gray Treefrog'},
                playheadSec: 3.0,
                onSelectDetection: (d) => selected = d,
                onSeekSec: (sec) => lastSeekSec = sec,
              ),
            ),
          ),
        ),
      );

      // 1. Tap inside the waveform strip overlapping [2s, 5s]: seeks only.
      await tester.tapAt(const Offset(280, 30));
      await tester.pump();
      expect(selected, isNull);
      expect(lastSeekSec, closeTo(3.5, 0.1));

      // 2. Tap in empty spectrogram space ABOVE the 1500-3000 Hz box: seeks only.
      lastSeekSec = null;
      await tester.tapAt(const Offset(280, 150));
      await tester.pump();
      expect(selected, isNull);
      expect(lastSeekSec, closeTo(3.5, 0.1));

      // 3. Tap directly inside the 2D detection box (y=220 lies inside 1500-3000 Hz).
      await tester.tapAt(const Offset(280, 220));
      await tester.pump();
      expect(selected?.detectionUuid, 'det-known');

      // 4. Drag horizontally in scrub mode scrubs the playhead smoothly.
      await tester.dragFrom(const Offset(160, 150), const Offset(240, 0));
      await tester.pump();
      expect(lastSeekSec, closeTo(5.0, 0.2));
    });

    testWidgets('selectRegion mode emits ManualRegionSelection on drag',
        (tester) async {
      final samples = Float64List(2048);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = 0.5 * math.sin(2 * math.pi * 2000 * (i / 16000));
      }
      final spec = engine.computeFromPcm(
        samples: samples,
        sampleRateHz: 16000,
        startSec: 0,
        endSec: 10,
      );

      ManualRegionSelection? region;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 300,
              child: AudioTimelineCanvas(
                spectrogram: spec,
                detections: const [],
                speciesNamesByUuid: const {},
                playheadSec: 0,
                interactionMode: TimelineInteractionMode.selectRegion,
                onSelectDetection: (_) {},
                onRegionSelected: (r) => region = r,
              ),
            ),
          ),
        ),
      );

      await tester.dragFrom(const Offset(160, 160), const Offset(160, 60));
      await tester.pump();
      expect(region, isNotNull);
      expect(region!.startMs, inInclusiveRange(1900, 2100));
      expect(region!.endMs, inInclusiveRange(3900, 4100));
      expect(region!.minFreqHz, isNotNull);
      expect(region!.maxFreqHz, isNotNull);
      expect(region!.maxFreqHz!, greaterThan(region!.minFreqHz!));
    });

    testWidgets(
        'vertical drag on zoomed spectrogram pans frequency along y-axis without seeking',
        (tester) async {
      final samples = Float64List(2048);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = 0.5 * math.sin(2 * math.pi * 2000 * (i / 16000));
      }
      final spec = engine.computeFromPcm(
        samples: samples,
        sampleRateHz: 16000,
        startSec: 0,
        endSec: 10,
        windowMinFreqHz: 1000,
        windowMaxFreqHz: 3000,
      );

      double totalFreqDelta = 0.0;
      double? seekCalled;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 300,
              child: AudioTimelineCanvas(
                spectrogram: spec,
                detections: const [],
                speciesNamesByUuid: const {},
                playheadSec: 1.0,
                onSeekSec: (sec) => seekCalled = sec,
                onFreqDragPan: (delta) => totalFreqDelta += delta,
              ),
            ),
          ),
        ),
      );

      // Drag vertically downwards inside the spectrogram area (y=120 -> y=220).
      await tester.dragFrom(const Offset(300, 120), const Offset(0, 100));
      await tester.pump();
      expect(totalFreqDelta, greaterThan(0.2));
      expect(seekCalled, isNull);
    });
  });
}
