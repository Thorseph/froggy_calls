// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/audio_engine/spectrogram_engine.dart';
import '../../../data/database/app_database.dart';

/// Interactive 60 FPS Waveform + Spectrogram canvas with Known (Green) and
/// Unknown (Amber) highlight overlays (`FR-03`, `FR-04`).
class AudioTimelineCanvas extends StatelessWidget {
  const AudioTimelineCanvas({
    super.key,
    required this.spectrogram,
    required this.detections,
    required this.speciesNamesByUuid,
    required this.playheadSec,
    this.selectedDetectionUuid,
    this.onSeekSec,
    this.onSelectDetection,
  });

  final SpectrogramData spectrogram;
  final List<Detection> detections;
  final Map<String, String> speciesNamesByUuid;
  final double playheadSec;
  final String? selectedDetectionUuid;
  final ValueChanged<double>? onSeekSec;
  final ValueChanged<Detection>? onSelectDetection;

  @override
  Widget build(BuildContext context) {
    final spanSec =
        (spectrogram.endSec - spectrogram.startSec).clamp(0.01, 1e9);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            final dx = details.localPosition.dx;
            final tappedSec =
                spectrogram.startSec + (dx / width).clamp(0.0, 1.0) * spanSec;
            final tappedMs = (tappedSec * 1000).round();

            // Check if the user tapped inside a highlighted detection segment.
            for (final d in detections) {
              if (tappedMs >= d.startMs && tappedMs <= d.endMs) {
                onSelectDetection?.call(d);
                return;
              }
            }
            onSeekSec?.call(tappedSec);
          },
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(width, height),
              painter: _SpectrogramAndWaveformPainter(
                spectrogram: spectrogram,
                detections: detections,
                speciesNamesByUuid: speciesNamesByUuid,
                playheadSec: playheadSec,
                selectedDetectionUuid: selectedDetectionUuid,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SpectrogramAndWaveformPainter extends CustomPainter {
  const _SpectrogramAndWaveformPainter({
    required this.spectrogram,
    required this.detections,
    required this.speciesNamesByUuid,
    required this.playheadSec,
    required this.selectedDetectionUuid,
  });

  final SpectrogramData spectrogram;
  final List<Detection> detections;
  final Map<String, String> speciesNamesByUuid;
  final double playheadSec;
  final String? selectedDetectionUuid;

  @override
  void paint(Canvas canvas, Size size) {
    final waveformHeight = size.height * 0.24;
    final specTop = waveformHeight + 6;
    final specHeight = (size.height - specTop).clamp(40.0, size.height);
    final spanSec =
        (spectrogram.endSec - spectrogram.startSec).clamp(0.01, 1e9);

    // 1. Dark bioacoustics backdrop
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0B1512),
    );

    // 2. Waveform strip
    _paintWaveform(canvas, Size(size.width, waveformHeight));

    // Divider between waveform and spectrogram
    canvas.drawLine(
      Offset(0, waveformHeight + 2),
      Offset(size.width, waveformHeight + 2),
      Paint()
        ..color = const Color(0xFF1E3A2F)
        ..strokeWidth = 1.5,
    );

    // 3. Spectrogram heatmap
    _paintSpectrogram(
        canvas, Rect.fromLTWH(0, specTop, size.width, specHeight));

    // 4. Known (Green) / Unknown (Amber) call highlight overlays
    _paintDetections(
      canvas,
      Rect.fromLTWH(0, specTop, size.width, specHeight),
      spanSec,
    );

    // 5. Frequency axis labels (left edge)
    _paintFrequencyLabels(
      canvas,
      Rect.fromLTWH(0, specTop, size.width, specHeight),
    );

    // 6. Playhead cursor
    if (playheadSec >= spectrogram.startSec &&
        playheadSec <= spectrogram.endSec) {
      final px = ((playheadSec - spectrogram.startSec) / spanSec) * size.width;
      canvas.drawLine(
        Offset(px, 0),
        Offset(px, size.height),
        Paint()
          ..color = const Color(0xFFFACC15)
          ..strokeWidth = 2.0,
      );
    }
  }

  void _paintWaveform(Canvas canvas, Size waveSize) {
    final env = spectrogram.waveform;
    final count = env.bucketCount;
    if (count == 0) return;

    final midY = waveSize.height / 2;
    canvas.drawLine(
      Offset(0, midY),
      Offset(waveSize.width, midY),
      Paint()..color = const Color(0xFF1F3D2F),
    );

    final wavePaint = Paint()
      ..color = const Color(0xFF34D399)
      ..strokeWidth = (waveSize.width / count).clamp(1.0, 3.0);

    for (var i = 0; i < count; i++) {
      final x = (i / count) * waveSize.width;
      final yTop = midY - (env.maxPeaks[i].clamp(0.0, 1.0) * midY * 0.9);
      final yBot = midY - (env.minPeaks[i].clamp(-1.0, 0.0) * midY * 0.9);
      canvas.drawLine(Offset(x, yTop), Offset(x, yBot), wavePaint);
    }
  }

  void _paintSpectrogram(Canvas canvas, Rect rect) {
    final cols = spectrogram.columns;
    if (cols.isEmpty || spectrogram.freqBins == 0) return;

    final colWidth = rect.width / cols.length;
    final binHeight = rect.height / spectrogram.freqBins;
    final cellPaint = Paint()..style = PaintingStyle.fill;

    for (var c = 0; c < cols.length; c++) {
      final col = cols[c];
      final x = rect.left + c * colWidth;
      for (var b = 0; b < col.length; b++) {
        final intensity = col[b];
        if (intensity <= 0.08) continue;
        final y = rect.bottom - (b + 1) * binHeight;
        cellPaint.color = _colorForIntensity(intensity);
        canvas.drawRect(
          Rect.fromLTWH(x, y, colWidth + 0.6, binHeight + 0.6),
          cellPaint,
        );
      }
    }
  }

  void _paintDetections(Canvas canvas, Rect specRect, double spanSec) {
    for (final d in detections) {
      final dStartSec = d.startMs / 1000.0;
      final dEndSec = d.endMs / 1000.0;
      if (dEndSec < spectrogram.startSec || dStartSec > spectrogram.endSec) {
        continue;
      }

      final left =
          (((dStartSec - spectrogram.startSec) / spanSec) * specRect.width)
              .clamp(0.0, specRect.width);
      final right =
          (((dEndSec - spectrogram.startSec) / spanSec) * specRect.width).clamp(
        left + 4.0,
        specRect.width,
      );

      final minHz = (d.minFreqHz ?? 0).clamp(0.0, spectrogram.maxFreqHz);
      final maxHz = (d.maxFreqHz ?? spectrogram.maxFreqHz).clamp(
        minHz + 100.0,
        spectrogram.maxFreqHz,
      );

      final top =
          specRect.bottom - (maxHz / spectrogram.maxFreqHz) * specRect.height;
      final bottom =
          specRect.bottom - (minHz / spectrogram.maxFreqHz) * specRect.height;

      final box = Rect.fromLTRB(left, top, right, bottom);
      final isUnknown =
          d.labelStatus == 'unknown_frog' || d.speciesUuid == null;
      final isRejected = d.labelStatus == 'rejected';
      final isSelected = d.detectionUuid == selectedDetectionUuid;

      final Color baseColor;
      if (isRejected) {
        baseColor = const Color(0xFF94A3B8);
      } else if (isUnknown) {
        baseColor = const Color(0xFFF59E0B); // Amber = Unknown
      } else {
        baseColor = const Color(0xFF22C55E); // Green = Known
      }

      canvas.drawRect(
        box,
        Paint()..color = baseColor.withValues(alpha: isSelected ? 0.30 : 0.16),
      );
      canvas.drawRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.5 : 1.5
          ..color = baseColor,
      );

      final label = isUnknown
          ? 'UNKNOWN_FROG'
          : (speciesNamesByUuid[d.speciesUuid] ?? 'Known Call');
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            fontFamily: 'Roboto',
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: (box.width - 4).clamp(40.0, 220.0));

      final tagRect = Rect.fromLTWH(
        box.left,
        (box.top - 16).clamp(specRect.top, specRect.bottom - 16),
        tp.width + 8,
        15,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(tagRect, const Radius.circular(3)),
        Paint()..color = baseColor.withValues(alpha: 0.90),
      );
      tp.paint(canvas, Offset(tagRect.left + 4, tagRect.top + 1));
    }
  }

  void _paintFrequencyLabels(Canvas canvas, Rect specRect) {
    final steps = [0.25, 0.5, 0.75, 1.0];
    for (final frac in steps) {
      final y = specRect.bottom - frac * specRect.height;
      final khz = (spectrogram.maxFreqHz * frac / 1000.0).toStringAsFixed(1);
      canvas.drawLine(
        Offset(0, y),
        Offset(specRect.width, y),
        Paint()..color = Colors.white.withValues(alpha: 0.08),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${khz}kHz',
          style: TextStyle(
            fontFamily: 'Roboto',
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
          canvas, Offset(6, (y + 2).clamp(specRect.top, specRect.bottom - 14)));
    }
  }

  Color _colorForIntensity(double v) {
    if (v < 0.35) {
      final t = v / 0.35;
      return Color.lerp(
        const Color(0xFF0B1512),
        const Color(0xFF115E59),
        t,
      )!;
    }
    if (v < 0.70) {
      final t = (v - 0.35) / 0.35;
      return Color.lerp(
        const Color(0xFF115E59),
        const Color(0xFF22C55E),
        t,
      )!;
    }
    final t = (v - 0.70) / 0.30;
    return Color.lerp(
      const Color(0xFF22C55E),
      const Color(0xFFFACC15),
      t,
    )!;
  }

  @override
  bool shouldRepaint(covariant _SpectrogramAndWaveformPainter oldDelegate) {
    return oldDelegate.spectrogram != spectrogram ||
        oldDelegate.detections != detections ||
        oldDelegate.playheadSec != playheadSec ||
        oldDelegate.selectedDetectionUuid != selectedDetectionUuid;
  }
}
