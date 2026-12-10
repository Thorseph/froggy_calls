import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/audio_engine/spectrogram_engine.dart';
import '../../../data/database/app_database.dart';

/// Active mouse interaction mode on [AudioTimelineCanvas].
enum TimelineInteractionMode {
  /// Click or drag to scrub the playhead (YouTube / BirdNET / Kaleidoscope style).
  /// Holding Shift temporarily enables region selection.
  scrub,

  /// Click and drag to draw a manual time-frequency call selection box.
  selectRegion,
}

/// Time-frequency region drawn manually by a biologist on the spectrogram.
class ManualRegionSelection {
  const ManualRegionSelection({
    required this.startMs,
    required this.endMs,
    this.minFreqHz,
    this.maxFreqHz,
  });

  final int startMs;
  final int endMs;
  final double? minFreqHz;
  final double? maxFreqHz;
}

class _CanvasLayoutMetrics {
  const _CanvasLayoutMetrics({
    required this.waveformRect,
    required this.specRect,
    required this.timeAxisRect,
  });

  final Rect waveformRect;
  final Rect specRect;
  final Rect timeAxisRect;

  static _CanvasLayoutMetrics compute(Size size) {
    const timeAxisHeight = 22.0;
    const dividerGap = 6.0;
    final usableHeight =
        (size.height - timeAxisHeight).clamp(60.0, size.height);
    final waveformHeight =
        (usableHeight * 0.24).clamp(24.0, usableHeight * 0.4);
    final specTop = waveformHeight + dividerGap;
    final specHeight =
        (usableHeight - specTop).clamp(32.0, size.height - timeAxisHeight);

    return _CanvasLayoutMetrics(
      waveformRect: Rect.fromLTWH(0, 0, size.width, waveformHeight),
      specRect: Rect.fromLTWH(0, specTop, size.width, specHeight),
      timeAxisRect: Rect.fromLTWH(
        0,
        size.height - timeAxisHeight,
        size.width,
        timeAxisHeight,
      ),
    );
  }
}

class _DetectionGeometry {
  const _DetectionGeometry({
    required this.detection,
    required this.box,
    required this.tagRect,
  });

  final Detection detection;
  final Rect box;
  final Rect tagRect;

  bool containsPoint(Offset pt) => box.contains(pt) || tagRect.contains(pt);
}

List<_DetectionGeometry> _computeDetectionGeometries({
  required List<Detection> detections,
  required SpectrogramData spectrogram,
  required Rect specRect,
  required Map<String, String> speciesNamesByUuid,
}) {
  final spanSec = (spectrogram.endSec - spectrogram.startSec).clamp(0.001, 1e9);
  final viewMinHz = spectrogram.minFreqHz;
  final viewMaxHz = spectrogram.maxFreqHz;
  final freqSpanHz = (viewMaxHz - viewMinHz).clamp(1.0, 1e9);
  final geometries = <_DetectionGeometry>[];
  final placedTagRects = <Rect>[];

  for (final d in detections) {
    final dStartSec = d.startMs / 1000.0;
    final dEndSec = d.endMs / 1000.0;
    if (dEndSec < spectrogram.startSec || dStartSec > spectrogram.endSec) {
      continue;
    }

    final rawMinHz = d.minFreqHz ?? 0.0;
    final rawMaxHz = d.maxFreqHz ?? spectrogram.fullMaxFreqHz;
    if (rawMaxHz < viewMinHz || rawMinHz > viewMaxHz) {
      continue;
    }

    final left =
        (((dStartSec - spectrogram.startSec) / spanSec) * specRect.width)
            .clamp(0.0, specRect.width)
            .toDouble();
    final right =
        (((dEndSec - spectrogram.startSec) / spanSec) * specRect.width)
            .clamp(
              math.min(left + 4.0, specRect.width),
              specRect.width,
            )
            .toDouble();

    final clampedMinHz = rawMinHz.clamp(viewMinHz, viewMaxHz).toDouble();
    final clampedMaxHz = rawMaxHz
        .clamp(math.min(clampedMinHz + 20.0, viewMaxHz), viewMaxHz)
        .toDouble();

    final top = specRect.bottom -
        ((clampedMaxHz - viewMinHz) / freqSpanHz) * specRect.height;
    final bottom = specRect.bottom -
        ((clampedMinHz - viewMinHz) / freqSpanHz) * specRect.height;

    final box = Rect.fromLTRB(left, top, right, bottom);
    final isUnknown = d.labelStatus == 'unknown_frog' || d.speciesUuid == null;
    final label = isUnknown
        ? 'UNKNOWN_FROG'
        : (speciesNamesByUuid[d.speciesUuid] ?? 'Known Call');
    final approxTagWidth = (label.length * 6.8 + 12).clamp(48.0, 228.0);
    var tagTop =
        (box.top - 16).clamp(specRect.top, specRect.bottom - 16).toDouble();
    var candidateTag = Rect.fromLTWH(box.left, tagTop, approxTagWidth, 15);

    // Stack overlapping label tags vertically so overlapping calls remain clickable.
    var attempts = 0;
    while (attempts < 6 &&
        placedTagRects.any((existing) => existing.overlaps(candidateTag))) {
      tagTop =
          (tagTop + 17).clamp(specRect.top, specRect.bottom - 16).toDouble();
      candidateTag = Rect.fromLTWH(box.left, tagTop, approxTagWidth, 15);
      attempts++;
    }
    placedTagRects.add(candidateTag);

    geometries.add(
      _DetectionGeometry(detection: d, box: box, tagRect: candidateTag),
    );
  }

  return geometries;
}

/// Interactive 60 FPS Waveform + Spectrogram canvas with:
/// - Direct mouse click & drag scrubbing (YouTube / Kaleidoscope Pro / BirdNET style)
/// - Strict 2D detection box hit-testing (only opens call modal when clicking inside the box)
/// - Manual time-frequency region selection (toggle mode or Shift+Drag)
/// - Independent hover-aware mouse-wheel zoom (Time on waveform/axis, Frequency on spectrogram)
class AudioTimelineCanvas extends StatefulWidget {
  const AudioTimelineCanvas({
    super.key,
    required this.spectrogram,
    required this.detections,
    required this.speciesNamesByUuid,
    required this.playheadSec,
    this.selectedDetectionUuid,
    this.interactionMode = TimelineInteractionMode.scrub,
    this.onSeekSec,
    this.onSelectDetection,
    this.onRegionSelected,
    this.onWheelZoom,
    this.onFreqWheelZoom,
    this.onFreqDragPan,
    this.onWheelPan,
  });

  final SpectrogramData spectrogram;
  final List<Detection> detections;
  final Map<String, String> speciesNamesByUuid;
  final double playheadSec;
  final String? selectedDetectionUuid;
  final TimelineInteractionMode interactionMode;
  final ValueChanged<double>? onSeekSec;
  final ValueChanged<Detection>? onSelectDetection;
  final ValueChanged<ManualRegionSelection>? onRegionSelected;
  final void Function(double deltaY, double anchorFraction)? onWheelZoom;
  final void Function(double deltaY, double anchorFreqFraction)?
      onFreqWheelZoom;
  final ValueChanged<double>? onFreqDragPan;
  final ValueChanged<double>? onWheelPan;

  @override
  State<AudioTimelineCanvas> createState() => _AudioTimelineCanvasState();
}

class _AudioTimelineCanvasState extends State<AudioTimelineCanvas> {
  Offset? _panDownOrigin;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  bool _isDraggingSelection = false;
  bool _isScrubbing = false;
  bool _isPanningFreq = false;
  bool _canPanFreqOnThisDrag = false;
  String? _lockedDragAxis; // 'x' for time scrub, 'y' for spectrogram freq pan

  bool get _shiftHeld => HardwareKeyboard.instance.isShiftPressed;

  bool get _shouldSelectOnDrag =>
      widget.interactionMode == TimelineInteractionMode.selectRegion ||
      _shiftHeld;

  double _xToSec(double dx, double width) {
    final spanSec = (widget.spectrogram.endSec - widget.spectrogram.startSec)
        .clamp(0.001, 1e9);
    final frac = (dx / width).clamp(0.0, 1.0);
    return widget.spectrogram.startSec + frac * spanSec;
  }

  double _yToFreqHz(double dy, Rect specRect) {
    final norm = ((specRect.bottom - dy) / specRect.height).clamp(0.0, 1.0);
    final freqSpan =
        (widget.spectrogram.maxFreqHz - widget.spectrogram.minFreqHz)
            .clamp(1.0, 1e9);
    return widget.spectrogram.minFreqHz + norm * freqSpan;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final size = Size(width, height);
        final metrics = _CanvasLayoutMetrics.compute(size);

        return Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              final deltaY = event.scrollDelta.dy;
              final deltaX = event.scrollDelta.dx;
              final localPos = event.localPosition;
              if (deltaX.abs() > deltaY.abs()) {
                widget.onWheelPan?.call(deltaX);
              } else if (_shiftHeld) {
                widget.onWheelPan?.call(deltaY);
              } else if (metrics.specRect.contains(localPos) &&
                  widget.onFreqWheelZoom != null) {
                final anchorFreqFrac =
                    ((metrics.specRect.bottom - localPos.dy) /
                            metrics.specRect.height)
                        .clamp(0.0, 1.0);
                widget.onFreqWheelZoom?.call(deltaY, anchorFreqFrac);
              } else {
                final anchorFrac = (localPos.dx / width).clamp(0.0, 1.0);
                widget.onWheelZoom?.call(deltaY, anchorFrac);
              }
            }
          },
          child: MouseRegion(
            cursor: _shouldSelectOnDrag
                ? SystemMouseCursors.precise
                : (_isPanningFreq
                    ? SystemMouseCursors.grabbing
                    : SystemMouseCursors.click),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                final pos = details.localPosition;
                if (!_shouldSelectOnDrag) {
                  // Strict 2D hit-test: only open call modal when clicking
                  // directly inside an analysis box (or its label tag) in the
                  // spectrogram area — never in the waveform or empty freq bands.
                  final geometries = _computeDetectionGeometries(
                    detections: widget.detections,
                    spectrogram: widget.spectrogram,
                    specRect: metrics.specRect,
                    speciesNamesByUuid: widget.speciesNamesByUuid,
                  );
                  for (final g in geometries.reversed) {
                    if (g.containsPoint(pos)) {
                      widget.onSelectDetection?.call(g.detection);
                      return;
                    }
                  }
                }
                widget.onSeekSec?.call(_xToSec(pos.dx, width));
              },
              onPanDown: (details) {
                _panDownOrigin = details.localPosition;
              },
              onPanStart: (details) {
                final origin = _panDownOrigin ?? details.localPosition;
                final pos = details.localPosition;
                if (_shouldSelectOnDrag) {
                  setState(() {
                    _isDraggingSelection = true;
                    _isScrubbing = false;
                    _isPanningFreq = false;
                    _canPanFreqOnThisDrag = false;
                    _lockedDragAxis = null;
                    _selectionStart = origin;
                    _selectionCurrent = pos;
                  });
                } else {
                  final startedInSpec = metrics.specRect.contains(origin) &&
                      widget.onFreqDragPan != null;
                  final dx = (pos.dx - origin.dx).abs();
                  final dy = (pos.dy - origin.dy).abs();
                  final onFreqAxisStrip = origin.dx <= 58.0;
                  final startAsFreqPan =
                      startedInSpec && (onFreqAxisStrip || dy > dx);

                  if (startAsFreqPan) {
                    setState(() {
                      _isPanningFreq = true;
                      _isScrubbing = false;
                      _isDraggingSelection = false;
                      _canPanFreqOnThisDrag = true;
                      _lockedDragAxis = 'y';
                    });
                    final deltaFrac =
                        (pos.dy - origin.dy) / metrics.specRect.height;
                    if (deltaFrac.abs() > 0.0005) {
                      widget.onFreqDragPan?.call(deltaFrac);
                    }
                  } else {
                    setState(() {
                      _isScrubbing = true;
                      _isPanningFreq = false;
                      _isDraggingSelection = false;
                      _canPanFreqOnThisDrag = startedInSpec;
                      _lockedDragAxis = (dx > 4 || dy > 4) ? 'x' : null;
                    });
                    if (!startedInSpec || dx >= dy) {
                      widget.onSeekSec?.call(_xToSec(pos.dx, width));
                    }
                  }
                }
              },
              onPanUpdate: (details) {
                final pos = Offset(
                  details.localPosition.dx.clamp(0.0, width),
                  details.localPosition.dy.clamp(0.0, height),
                );
                if (_isDraggingSelection) {
                  setState(() => _selectionCurrent = pos);
                } else if (_isPanningFreq) {
                  final deltaFrac = details.delta.dy / metrics.specRect.height;
                  if (deltaFrac.abs() > 0.0001) {
                    widget.onFreqDragPan?.call(deltaFrac);
                  }
                } else if (_isScrubbing) {
                  if (_lockedDragAxis == null &&
                      _canPanFreqOnThisDrag &&
                      _panDownOrigin != null) {
                    final totalDx = (pos.dx - _panDownOrigin!.dx).abs();
                    final totalDy = (pos.dy - _panDownOrigin!.dy).abs();
                    if (totalDy > totalDx && totalDy >= 4.0) {
                      setState(() {
                        _isPanningFreq = true;
                        _isScrubbing = false;
                        _lockedDragAxis = 'y';
                      });
                      final deltaFrac =
                          details.delta.dy / metrics.specRect.height;
                      if (deltaFrac.abs() > 0.0001) {
                        widget.onFreqDragPan?.call(deltaFrac);
                      }
                      return;
                    } else if (totalDx >= 4.0) {
                      _lockedDragAxis = 'x';
                    }
                  }
                  widget.onSeekSec?.call(_xToSec(pos.dx, width));
                }
              },
              onPanEnd: (_) {
                if (_isDraggingSelection &&
                    _selectionStart != null &&
                    _selectionCurrent != null) {
                  final start = _selectionStart!;
                  final end = _selectionCurrent!;
                  final dxSpan = (end.dx - start.dx).abs();

                  if (dxSpan >= 6.0) {
                    final secA = _xToSec(start.dx, width);
                    final secB = _xToSec(end.dx, width);
                    final startMs = (math.min(secA, secB) * 1000).round();
                    final endMs = (math.max(secA, secB) * 1000).round();

                    double? minFreqHz;
                    double? maxFreqHz;
                    final inSpec = start.dy >= metrics.specRect.top ||
                        end.dy >= metrics.specRect.top;
                    if (inSpec && (end.dy - start.dy).abs() >= 6.0) {
                      final fA = _yToFreqHz(start.dy, metrics.specRect);
                      final fB = _yToFreqHz(end.dy, metrics.specRect);
                      minFreqHz = math.min(fA, fB);
                      maxFreqHz = math.max(fA, fB);
                    }

                    if (endMs - startMs >= 5) {
                      widget.onRegionSelected?.call(
                        ManualRegionSelection(
                          startMs: startMs,
                          endMs: endMs,
                          minFreqHz: minFreqHz,
                          maxFreqHz: maxFreqHz,
                        ),
                      );
                    }
                  }
                }
                setState(() {
                  _panDownOrigin = null;
                  _isDraggingSelection = false;
                  _isScrubbing = false;
                  _isPanningFreq = false;
                  _canPanFreqOnThisDrag = false;
                  _lockedDragAxis = null;
                  _selectionStart = null;
                  _selectionCurrent = null;
                });
              },
              onPanCancel: () {
                setState(() {
                  _panDownOrigin = null;
                  _isDraggingSelection = false;
                  _isScrubbing = false;
                  _isPanningFreq = false;
                  _canPanFreqOnThisDrag = false;
                  _lockedDragAxis = null;
                  _selectionStart = null;
                  _selectionCurrent = null;
                });
              },
              child: RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: _SpectrogramAndWaveformPainter(
                    spectrogram: widget.spectrogram,
                    detections: widget.detections,
                    speciesNamesByUuid: widget.speciesNamesByUuid,
                    playheadSec: widget.playheadSec,
                    selectedDetectionUuid: widget.selectedDetectionUuid,
                    selectionStart: _selectionStart,
                    selectionCurrent: _selectionCurrent,
                  ),
                ),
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
    this.selectionStart,
    this.selectionCurrent,
  });

  final SpectrogramData spectrogram;
  final List<Detection> detections;
  final Map<String, String> speciesNamesByUuid;
  final double playheadSec;
  final String? selectedDetectionUuid;
  final Offset? selectionStart;
  final Offset? selectionCurrent;

  @override
  void paint(Canvas canvas, Size size) {
    final metrics = _CanvasLayoutMetrics.compute(size);
    final spanSec =
        (spectrogram.endSec - spectrogram.startSec).clamp(0.001, 1e9);

    // 1. Dark bioacoustics backdrop
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0B1512),
    );

    // 2. Waveform strip
    _paintWaveform(canvas, metrics.waveformRect);

    // Divider between waveform and spectrogram
    canvas.drawLine(
      Offset(0, metrics.waveformRect.bottom + 2),
      Offset(size.width, metrics.waveformRect.bottom + 2),
      Paint()
        ..color = const Color(0xFF1E3A2F)
        ..strokeWidth = 1.5,
    );

    // 3. Spectrogram heatmap
    _paintSpectrogram(canvas, metrics.specRect);

    // 4. Known (Green) / Unknown (Amber) call highlight overlays
    _paintDetections(canvas, metrics.specRect);

    // 5. Active manual drag selection box (if selecting)
    if (selectionStart != null && selectionCurrent != null) {
      _paintManualSelection(
        canvas,
        metrics,
        selectionStart!,
        selectionCurrent!,
        spanSec,
      );
    }

    // 6. Frequency axis labels (left edge)
    _paintFrequencyLabels(canvas, metrics.specRect);

    // 7. Millisecond-aware time axis along bottom
    _paintTimeAxis(canvas, metrics.timeAxisRect, spanSec);

    // 8. Playhead cursor with top scrub handle triangle
    if (playheadSec >= spectrogram.startSec &&
        playheadSec <= spectrogram.endSec) {
      final px = ((playheadSec - spectrogram.startSec) / spanSec) * size.width;
      canvas.drawLine(
        Offset(px, 0),
        Offset(px, metrics.timeAxisRect.top),
        Paint()
          ..color = const Color(0xFFFACC15)
          ..strokeWidth = 2.0,
      );
      final handle = Path()
        ..moveTo(px - 6, 0)
        ..lineTo(px + 6, 0)
        ..lineTo(px, 8)
        ..close();
      canvas.drawPath(handle, Paint()..color = const Color(0xFFFACC15));
    }
  }

  void _paintWaveform(Canvas canvas, Rect waveRect) {
    final env = spectrogram.waveform;
    final count = env.bucketCount;
    if (count == 0) return;

    final midY = waveRect.top + waveRect.height / 2;
    canvas.drawLine(
      Offset(waveRect.left, midY),
      Offset(waveRect.right, midY),
      Paint()..color = const Color(0xFF1F3D2F),
    );

    final wavePaint = Paint()
      ..color = const Color(0xFF34D399)
      ..strokeWidth = (waveRect.width / count).clamp(1.0, 3.0);

    for (var i = 0; i < count; i++) {
      final x = waveRect.left + (i / count) * waveRect.width;
      final yTop = midY -
          (env.maxPeaks[i].clamp(0.0, 1.0) * (waveRect.height / 2) * 0.9);
      final yBot = midY -
          (env.minPeaks[i].clamp(-1.0, 0.0) * (waveRect.height / 2) * 0.9);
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

  void _paintDetections(Canvas canvas, Rect specRect) {
    final geometries = _computeDetectionGeometries(
      detections: detections,
      spectrogram: spectrogram,
      specRect: specRect,
      speciesNamesByUuid: speciesNamesByUuid,
    );

    for (final g in geometries) {
      final d = g.detection;
      final box = g.box;
      final isUnknown =
          d.labelStatus == 'unknown_frog' || d.speciesUuid == null;
      final isRejected = d.labelStatus == 'rejected';
      final isSelected = d.detectionUuid == selectedDetectionUuid;

      final Color baseColor;
      if (isRejected) {
        baseColor = const Color(0xFFEF4444); // Red = Rejected
      } else if (isUnknown) {
        baseColor = const Color(0xFFF97316); // Orange = Unknown
      } else if (d.labelStatus == 'suggested') {
        baseColor = const Color(0xFFEAB308); // Yellow = Suggested
      } else {
        baseColor = const Color(0xFF22C55E); // Green = Confirmed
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
        g.tagRect.left,
        g.tagRect.top,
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

  void _paintManualSelection(
    Canvas canvas,
    _CanvasLayoutMetrics metrics,
    Offset start,
    Offset current,
    double spanSec,
  ) {
    final left =
        math.min(start.dx, current.dx).clamp(0.0, metrics.specRect.width);
    final right =
        math.max(start.dx, current.dx).clamp(0.0, metrics.specRect.width);
    final inSpec =
        start.dy >= metrics.specRect.top || current.dy >= metrics.specRect.top;
    final top = inSpec
        ? math
            .min(start.dy, current.dy)
            .clamp(metrics.specRect.top, metrics.specRect.bottom)
        : metrics.specRect.top;
    final bottom = inSpec
        ? math
            .max(start.dy, current.dy)
            .clamp(metrics.specRect.top, metrics.specRect.bottom)
        : metrics.specRect.bottom;

    final rect = Rect.fromLTRB(left, top, right, bottom);
    const accent = Color(0xFF38BDF8);

    canvas.drawRect(rect, Paint()..color = accent.withValues(alpha: 0.22));
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = accent,
    );

    final startMs =
        ((spectrogram.startSec + (left / metrics.specRect.width) * spanSec) *
                1000)
            .round();
    final endMs =
        ((spectrogram.startSec + (right / metrics.specRect.width) * spanSec) *
                1000)
            .round();
    final durMs = math.max(0, endMs - startMs);
    var label =
        '${_formatAxisMs(startMs)} – ${_formatAxisMs(endMs)} ($durMs ms)';
    if (inSpec && (bottom - top) >= 6.0) {
      final freqSpan =
          (spectrogram.maxFreqHz - spectrogram.minFreqHz).clamp(1.0, 1e9);
      final minHz = (spectrogram.minFreqHz +
              ((metrics.specRect.bottom - bottom) / metrics.specRect.height) *
                  freqSpan)
          .round();
      final maxHz = (spectrogram.minFreqHz +
              ((metrics.specRect.bottom - top) / metrics.specRect.height) *
                  freqSpan)
          .round();
      label = '$label • $minHz–$maxHz Hz';
    }

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontFamily: 'Roboto',
          color: Color(0xFF0F172A),
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final chipLeft = left
        .clamp(4.0, math.max(4.0, metrics.specRect.width - tp.width - 14))
        .toDouble();
    final chipTop = (top - 20)
        .clamp(metrics.specRect.top + 2, metrics.specRect.bottom - 18)
        .toDouble();
    final chipRect = Rect.fromLTWH(chipLeft, chipTop, tp.width + 10, 17);
    canvas.drawRRect(
      RRect.fromRectAndRadius(chipRect, const Radius.circular(4)),
      Paint()..color = accent,
    );
    tp.paint(canvas, Offset(chipRect.left + 5, chipRect.top + 2));
  }

  void _paintFrequencyLabels(Canvas canvas, Rect specRect) {
    final freqSpan =
        (spectrogram.maxFreqHz - spectrogram.minFreqHz).clamp(1.0, 1e9);
    final steps = [0.0, 0.25, 0.5, 0.75, 1.0];
    for (final frac in steps) {
      final y = specRect.bottom - frac * specRect.height;
      final hz = spectrogram.minFreqHz + freqSpan * frac;
      final freqText = freqSpan <= 1500
          ? '${hz.round()}Hz'
          : (freqSpan <= 3000
              ? '${(hz / 1000.0).toStringAsFixed(2)}kHz'
              : '${(hz / 1000.0).toStringAsFixed(1)}kHz');
      canvas.drawLine(
        Offset(0, y),
        Offset(specRect.width, y),
        Paint()..color = Colors.white.withValues(alpha: 0.08),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: freqText,
          style: TextStyle(
            fontFamily: 'Roboto',
            color: Colors.white.withValues(alpha: 0.82),
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelY = frac == 0.0
          ? specRect.bottom - 14
          : (y + 2).clamp(specRect.top, specRect.bottom - 14).toDouble();
      tp.paint(canvas, Offset(6, labelY));
    }
  }

  void _paintTimeAxis(Canvas canvas, Rect axisRect, double spanSec) {
    canvas.drawRect(axisRect, Paint()..color = const Color(0xFF08100D));
    canvas.drawLine(
      Offset(axisRect.left, axisRect.top),
      Offset(axisRect.right, axisRect.top),
      Paint()..color = const Color(0xFF1E3A2F),
    );

    const tickCount = 6;
    for (var i = 0; i <= tickCount; i++) {
      final frac = i / tickCount;
      final x = axisRect.left + frac * axisRect.width;
      final tSec = spectrogram.startSec + frac * spanSec;
      final label = _formatTimeTick(tSec, spanSec);

      canvas.drawLine(
        Offset(x, axisRect.top),
        Offset(x, axisRect.top + 5),
        Paint()..color = Colors.white.withValues(alpha: 0.35),
      );

      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: 'Roboto',
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 10,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      double textX = x - tp.width / 2;
      if (i == 0) textX = 4;
      if (i == tickCount) textX = axisRect.right - tp.width - 4;
      tp.paint(
          canvas,
          Offset(textX.clamp(2.0, axisRect.right - tp.width - 2),
              axisRect.top + 6));
    }
  }

  String _formatTimeTick(double sec, double spanSec) {
    final totalMs = (sec * 1000).round();
    if (spanSec <= 2.0) {
      if (sec < 10.0) return '${totalMs}ms';
      return _formatAxisMs(totalMs);
    }
    if (spanSec <= 30.0) {
      return '${sec.toStringAsFixed(2)}s';
    }
    final m = (totalMs ~/ 60000).toString().padLeft(2, '0');
    final s = ((totalMs % 60000) ~/ 1000).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _formatAxisMs(int totalMs) {
    final m = totalMs ~/ 60000;
    final s = (totalMs % 60000) ~/ 1000;
    final ms = totalMs % 1000;
    if (m == 0) {
      return '$s.${ms.toString().padLeft(3, '0')}s';
    }
    return '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}.${ms.toString().padLeft(3, '0')}';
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
        oldDelegate.selectedDetectionUuid != selectedDetectionUuid ||
        oldDelegate.selectionStart != selectionStart ||
        oldDelegate.selectionCurrent != selectionCurrent;
  }
}
