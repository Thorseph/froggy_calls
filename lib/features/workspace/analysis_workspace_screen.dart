import 'dart:io';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/providers/app_providers.dart';
import '../../core/providers/navigation_providers.dart';
import '../../core/theme/detection_status_style.dart';
import '../../data/audio_engine/analysis_port.dart';
import '../../data/audio_engine/audio_file_inspector.dart';
import '../../data/audio_engine/audio_playback_controller.dart';
import '../../data/audio_engine/spectrogram_engine.dart';
import '../../data/database/app_database.dart';
import '../modals/data_export_dialog.dart';
import '../modals/species_editor_dialog.dart';
import '../modals/verify_detection_dialog.dart';
import 'widgets/audio_timeline_canvas.dart';

/// Screen 2: Analysis Workspace (`FR-03`–`FR-09`, `UC-02`, `UC-04`).
class AnalysisWorkspaceScreen extends ConsumerStatefulWidget {
  const AnalysisWorkspaceScreen({super.key});

  @override
  ConsumerState<AnalysisWorkspaceScreen> createState() =>
      _AnalysisWorkspaceScreenState();
}

class _AnalysisWorkspaceScreenState
    extends ConsumerState<AnalysisWorkspaceScreen> {
  static const double _minWindowSpanSec = 0.05; // 50 ms millisecond zoom floor
  static const double _minFreqSpanHz = 500.0; // 500 Hz frequency zoom floor

  String? _loadedRecordingUuid;
  InspectedAudioMetadata? _inspectedMeta;
  SpectrogramData? _spectrogram;
  bool _isLoadingAudio = false;
  bool _isAnalyzing = false;
  String? _audioError;
  AnalysisPortException? _analysisError;

  int _recomputeSeq = 0;
  int _zoomStepIndex = 0;
  double _panFraction = 0.0;
  int _freqZoomStepIndex = 0;
  double _freqPanFraction = 0.0;
  TimelineInteractionMode _interactionMode = TimelineInteractionMode.scrub;
  String _segmentFilter = 'all';
  String? _selectedDetectionUuid;

  double get _totalSec =>
      ((_inspectedMeta?.durationMs ?? 30000) / 1000.0).clamp(0.05, 1e6);

  double get _fullMaxFreqHz {
    if (_spectrogram != null) return _spectrogram!.fullMaxFreqHz;
    final nyquist = (_inspectedMeta?.sampleRateHz ?? 16000) / 2.0;
    return math.min(8000.0, nyquist).clamp(500.0, 48000.0);
  }

  /// Stepped power-of-2 zoom levels extending down into millisecond windows.
  List<double> get _zoomSteps {
    final maxZoom = math.max(8.0, (_totalSec / _minWindowSpanSec));
    final steps = <double>[1.0];
    var z = 2.0;
    while (z < maxZoom) {
      steps.add(z);
      z *= 2.0;
    }
    if (steps.last < maxZoom) {
      steps.add(maxZoom);
    }
    return steps;
  }

  double get _zoomFactor {
    final steps = _zoomSteps;
    return steps[_zoomStepIndex.clamp(0, steps.length - 1)];
  }

  double get _currentWindowSpanSec {
    final total = _totalSec;
    return (total / _zoomFactor).clamp(
      math.min(_minWindowSpanSec, total),
      total,
    );
  }

  /// Stepped power-of-2 frequency zoom levels down to a 500 Hz band.
  List<double> get _freqZoomSteps {
    final maxZoom = math.max(2.0, _fullMaxFreqHz / _minFreqSpanHz);
    final steps = <double>[1.0];
    var z = 2.0;
    while (z < maxZoom) {
      steps.add(z);
      z *= 2.0;
    }
    if (steps.last < maxZoom) {
      steps.add(maxZoom);
    }
    return steps;
  }

  double get _freqZoomFactor {
    final steps = _freqZoomSteps;
    return steps[_freqZoomStepIndex.clamp(0, steps.length - 1)];
  }

  double get _currentFreqSpanHz {
    final full = _fullMaxFreqHz;
    return (full / _freqZoomFactor).clamp(
      math.min(_minFreqSpanHz, full),
      full,
    );
  }

  double get _currentMinFreqHz {
    final full = _fullMaxFreqHz;
    final span = _currentFreqSpanHz;
    final maxStart = (full - span).clamp(0.0, full);
    return (_freqPanFraction * maxStart).clamp(0.0, maxStart);
  }

  double get _currentMaxFreqHz {
    final full = _fullMaxFreqHz;
    return (_currentMinFreqHz + _currentFreqSpanHz).clamp(
      math.min(full, _currentMinFreqHz + 250.0),
      full,
    );
  }

  Future<void> _loadRecordingAudio(AudioRecording recording) async {
    _loadedRecordingUuid = recording.recordingUuid;
    setState(() {
      _isLoadingAudio = true;
      _audioError = null;
      _analysisError = null;
      _spectrogram = null;
      _zoomStepIndex = 0;
      _panFraction = 0.0;
      _freqZoomStepIndex = 0;
      _freqPanFraction = 0.0;
    });

    try {
      final file = File(recording.sourceFilePath);
      final meta = await ref.read(audioFileInspectorProvider).inspect(file);
      _inspectedMeta = meta;

      final dur = Duration(milliseconds: meta.durationMs ?? 30000);
      await ref
          .read(audioPlaybackProvider.notifier)
          .openFile(recording.sourceFilePath, knownDuration: dur);

      await _recomputeSpectrogramWindow();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _audioError = 'Could not load audio spectrogram: $e';
      });
    } finally {
      if (mounted) setState(() => _isLoadingAudio = false);
    }
  }

  Future<void> _recomputeSpectrogramWindow() async {
    final meta = _inspectedMeta;
    if (meta == null) return;
    final seq = ++_recomputeSeq;
    final totalSec = _totalSec;
    final windowSpan = _currentWindowSpanSec;
    final maxStart = (totalSec - windowSpan).clamp(0.0, totalSec);
    final startSec = (_panFraction * maxStart).clamp(0.0, maxStart);
    final endSec = (startSec + windowSpan)
        .clamp(
          math.min(totalSec, startSec + 0.02),
          totalSec,
        )
        .toDouble();

    final minFreq = _currentMinFreqHz;
    final maxFreq = _currentMaxFreqHz;

    final spec = await ref.read(spectrogramEngineProvider).computeForFileWindow(
          metadata: meta,
          windowStartSec: startSec,
          windowEndSec: endSec,
          windowMinFreqHz: minFreq,
          windowMaxFreqHz: maxFreq,
        );
    if (!mounted || seq != _recomputeSeq) return;
    setState(() => _spectrogram = spec);
  }

  void _setZoomStep(int nextIndex, {double anchorFraction = 0.5}) {
    final steps = _zoomSteps;
    final clampedIdx = nextIndex.clamp(0, steps.length - 1);
    if (clampedIdx == _zoomStepIndex) return;

    final total = _totalSec;
    final oldSpan = _currentWindowSpanSec;
    final oldMaxStart = (total - oldSpan).clamp(0.0, total);
    final oldStart = _panFraction * oldMaxStart;
    final anchorSec = oldStart + anchorFraction * oldSpan;

    final newZoom = steps[clampedIdx];
    final newSpan =
        (total / newZoom).clamp(math.min(_minWindowSpanSec, total), total);
    final newMaxStart = (total - newSpan).clamp(0.0, total);
    final newStart =
        (anchorSec - anchorFraction * newSpan).clamp(0.0, newMaxStart);

    setState(() {
      _zoomStepIndex = clampedIdx;
      _panFraction =
          newMaxStart > 0 ? (newStart / newMaxStart).clamp(0.0, 1.0) : 0.0;
    });
    _recomputeSpectrogramWindow();
  }

  void _setFreqZoomStep(int nextIndex, {double anchorFreqFraction = 0.5}) {
    final steps = _freqZoomSteps;
    final clampedIdx = nextIndex.clamp(0, steps.length - 1);
    if (clampedIdx == _freqZoomStepIndex) return;

    final full = _fullMaxFreqHz;
    final oldSpan = _currentFreqSpanHz;
    final oldMaxStart = (full - oldSpan).clamp(0.0, full);
    final oldStart = _freqPanFraction * oldMaxStart;
    final anchorHz = oldStart + anchorFreqFraction * oldSpan;

    final newZoom = steps[clampedIdx];
    final newSpan =
        (full / newZoom).clamp(math.min(_minFreqSpanHz, full), full);
    final newMaxStart = (full - newSpan).clamp(0.0, full);
    final newStart =
        (anchorHz - anchorFreqFraction * newSpan).clamp(0.0, newMaxStart);

    setState(() {
      _freqZoomStepIndex = clampedIdx;
      _freqPanFraction =
          newMaxStart > 0 ? (newStart / newMaxStart).clamp(0.0, 1.0) : 0.0;
    });
    _recomputeSpectrogramWindow();
  }

  void _setFreqPanFraction(double nextFraction) {
    final clamped = nextFraction.clamp(0.0, 1.0);
    if ((clamped - _freqPanFraction).abs() < 0.001) return;
    setState(() => _freqPanFraction = clamped);
    _recomputeSpectrogramWindow();
  }

  /// Pans the visible frequency band vertically when the user drags along the
  /// y-axis inside a frequency-zoomed spectrogram.
  void _panFreqByWindowFractionDelta(double deltaWindowFrac) {
    final full = _fullMaxFreqHz;
    final span = _currentFreqSpanHz;
    final maxStart = (full - span).clamp(0.0, full);
    if (maxStart <= 0) return;

    final curStart = _freqPanFraction * maxStart;
    final nextStart = (curStart + deltaWindowFrac * span).clamp(0.0, maxStart);
    _setFreqPanFraction(nextStart / maxStart);
  }

  void _panByFractionDelta(double deltaWindowFrac) {
    final total = _totalSec;
    final span = _currentWindowSpanSec;
    final maxStart = (total - span).clamp(0.0, total);
    if (maxStart <= 0) return;

    final curStart = _panFraction * maxStart;
    final nextStart = (curStart + deltaWindowFrac * span).clamp(0.0, maxStart);
    setState(() => _panFraction = (nextStart / maxStart).clamp(0.0, 1.0));
    _recomputeSpectrogramWindow();
  }

  void _centerViewportOnSec(double targetSec) {
    final total = _totalSec;
    final span = _currentWindowSpanSec;
    final maxStart = (total - span).clamp(0.0, total);
    if (maxStart <= 0) return;
    final nextStart = (targetSec - span / 2).clamp(0.0, maxStart);
    setState(() => _panFraction = (nextStart / maxStart).clamp(0.0, 1.0));
    _recomputeSpectrogramWindow();
  }

  Future<void> _runAnalysis(AudioRecording recording) async {
    setState(() {
      _isAnalyzing = true;
      _analysisError = null;
    });

    try {
      final settings = ref.read(engineSettingsProvider);
      final port = ref.read(audioAnalysisPortProvider);
      final summary = await ref.read(analysisOrchestratorProvider).runAnalysis(
            recording: recording,
            port: port,
            minConfidence: settings.minConfidence,
          );
      if (!mounted) return;

      if (summary.uncatalogedKnownSpeciesNames.isNotEmpty) {
        final firstMissing = summary.uncatalogedKnownSpeciesNames.first;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text.rich(
              TextSpan(
                text: 'Detected "',
                children: [
                  TextSpan(
                    text: firstMissing,
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                  const TextSpan(
                    text: '" which is not in your local catalog yet.',
                  ),
                ],
              ),
            ),
            action: SnackBarAction(
              label: 'Add Species',
              onPressed: () {
                showDialog<String>(
                  context: context,
                  builder: (ctx) => SpeciesEditorDialog(
                    prefilledScientificName: firstMissing,
                  ),
                );
              },
            ),
          ),
        );
      }
    } on AnalysisPortException catch (e) {
      if (!mounted) return;
      setState(() => _analysisError = e);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analysisError = AnalysisPortException(
          code: AnalysisPortErrorCode.internalEngineError,
          message: e.toString(),
        );
      });
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  Future<String?> _clipWavForDetection(Detection detection) async {
    if (_inspectedMeta == null || _inspectedMeta!.fileFormat != 'wav') {
      return null;
    }
    try {
      final storage = ref.read(appStoragePathsProvider);
      final rel = 'reference_audio/clip_${detection.detectionUuid}.wav';
      final outFile = storage.resolveSafeMediaPath(rel);
      await ref.read(spectrogramEngineProvider).clipWavSegment(
            metadata: _inspectedMeta!,
            startMs: detection.startMs,
            endMs: detection.endMs,
            destinationFile: outFile,
          );
      return p.posix
          .join('reference_audio', 'clip_${detection.detectionUuid}.wav');
    } catch (_) {
      return null;
    }
  }

  Future<void> _openVerifyModal(
    Detection detection,
    AudioRecording recording,
    List<SpeciesProfile> speciesCatalog, {
    bool isNewlyCreatedManual = false,
  }) async {
    setState(() => _selectedDetectionUuid = detection.detectionUuid);
    final clippedRelPath = await _clipWavForDetection(detection);

    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => VerifyDetectionDialog(
        detection: detection,
        recording: recording,
        speciesCatalog: speciesCatalog,
        clippedExemplarRelPath: clippedRelPath,
        isNewlyCreatedManual: isNewlyCreatedManual,
      ),
    );

    if (isNewlyCreatedManual && saved != true) {
      await ref
          .read(recordingRepositoryProvider)
          .deleteDetection(detection.detectionUuid);
      if (mounted) {
        setState(() => _selectedDetectionUuid = null);
      }
    }
  }

  Future<void> _handleManualRegionSelected(
    ManualRegionSelection selection,
    AudioRecording recording,
    List<SpeciesProfile> speciesCatalog,
  ) async {
    final recRepo = ref.read(recordingRepositoryProvider);
    final id = await recRepo.addDetection(
      recordingUuid: recording.recordingUuid,
      labelStatus: 'unknown_frog',
      startMs: selection.startMs,
      endMs: selection.endMs,
      minFreqHz: selection.minFreqHz,
      maxFreqHz: selection.maxFreqHz,
      sourceEngine: 'manual',
    );
    final all =
        await recRepo.getDetectionsForRecording(recording.recordingUuid);
    final created = all.where((d) => d.detectionUuid == id).firstOrNull;
    if (created == null || !mounted) return;

    await _openVerifyModal(
      created,
      recording,
      speciesCatalog,
      isNewlyCreatedManual: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeUuid = ref.watch(activeRecordingUuidProvider);
    final pendingDetUuid = ref.watch(pendingSelectedDetectionUuidProvider);
    final recRepo = ref.watch(recordingRepositoryProvider);
    final speciesRepo = ref.watch(speciesRepositoryProvider);
    final playback = ref.watch(audioPlaybackProvider);

    if (pendingDetUuid != null) {
      Future<void>.microtask(() {
        if (!mounted) return;
        ref.read(pendingSelectedDetectionUuidProvider.notifier).state = null;
        setState(() => _selectedDetectionUuid = pendingDetUuid);
      });
    }

    if (activeUuid == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.graphic_eq, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Select a recording from the Library to inspect its waveform and spectrogram.',
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => ref.read(selectedNavTabProvider.notifier).state =
                  AppNavTab.library,
              icon: const Icon(Icons.library_music),
              label: const Text('Go to Library'),
            ),
          ],
        ),
      );
    }

    return StreamBuilder<AudioRecording?>(
      stream: recRepo.watchRecording(activeUuid),
      builder: (context, recSnap) {
        final recording = recSnap.data;
        if (recording == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_loadedRecordingUuid != recording.recordingUuid) {
          Future<void>.microtask(() => _loadRecordingAudio(recording));
        }

        return StreamBuilder<List<SpeciesProfile>>(
          stream: speciesRepo.watchSpecies(includeArchived: true),
          builder: (context, speciesSnap) {
            final speciesList = speciesSnap.data ?? const [];
            final speciesNames = {
              for (final s in speciesList) s.speciesUuid: s.commonName,
            };
            final speciesById = {
              for (final s in speciesList) s.speciesUuid: s,
            };

            return StreamBuilder<List<Detection>>(
              stream: recRepo.watchDetectionsForRecording(
                recording.recordingUuid,
              ),
              builder: (context, detSnap) {
                final detections = detSnap.data ?? const [];
                final filteredDetections = detections.where((d) {
                  return switch (_segmentFilter) {
                    'known' =>
                      d.speciesUuid != null && d.labelStatus != 'rejected',
                    'unknown' =>
                      d.labelStatus == 'unknown_frog' || d.speciesUuid == null,
                    'confirmed' => d.labelStatus == 'confirmed',
                    'rejected' => d.labelStatus == 'rejected',
                    _ => true,
                  };
                }).toList();

                final selectedDet = detections
                    .where((d) => d.detectionUuid == _selectedDetectionUuid)
                    .firstOrNull;
                final selectedSpecies = selectedDet?.speciesUuid != null
                    ? speciesById[selectedDet!.speciesUuid]
                    : null;

                final playheadSec = playback.position.inMilliseconds / 1000.0;

                return Focus(
                  autofocus: true,
                  onKeyEvent: (node, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.space) {
                      final primary = FocusManager.instance.primaryFocus;
                      final isEditingText =
                          primary?.context?.widget is EditableText ||
                              primary?.context?.findAncestorWidgetOfExactType<
                                      TextField>() !=
                                  null;
                      if (!isEditingText) {
                        ref
                            .read(audioPlaybackProvider.notifier)
                            .togglePlayPause();
                        return KeyEventResult.handled;
                      }
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildToolbar(context, recording, playback),
                        if (_analysisError != null) ...[
                          const SizedBox(height: 8),
                          _buildAnalysisErrorBanner(context, _analysisError!),
                        ],
                        if (recording.analysisStatus != 'unreviewed' &&
                            detections.isEmpty &&
                            !_isAnalyzing) ...[
                          const SizedBox(height: 8),
                          _buildZeroDetectionBanner(context),
                        ],
                        const SizedBox(height: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: _buildCanvasArea(
                                        detections: filteredDetections,
                                        speciesNames: speciesNames,
                                        playheadSec: playheadSec,
                                        recording: recording,
                                        speciesCatalog: speciesList,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _TimelineOverviewBar(
                                      totalSec: _totalSec,
                                      windowStartSec:
                                          _spectrogram?.startSec ?? 0.0,
                                      windowEndSec:
                                          _spectrogram?.endSec ?? _totalSec,
                                      playheadSec: playheadSec,
                                      detections: filteredDetections,
                                      isZoomed: _zoomFactor > 1.0,
                                      onSeekSec: (sec) {
                                        ref
                                            .read(
                                                audioPlaybackProvider.notifier)
                                            .seek(Duration(
                                                milliseconds:
                                                    (sec * 1000).round()));
                                      },
                                      onPanToStartSec: (newStart) {
                                        final maxStart =
                                            (_totalSec - _currentWindowSpanSec)
                                                .clamp(0.0, _totalSec);
                                        if (maxStart <= 0) return;
                                        setState(() {
                                          _panFraction = (newStart / maxStart)
                                              .clamp(0.0, 1.0);
                                        });
                                        _recomputeSpectrogramWindow();
                                      },
                                    ),
                                    const SizedBox(height: 6),
                                    _buildTransportAndZoomBar(playback),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              SizedBox(
                                width: 340,
                                child: _buildRightSidebar(
                                  context: context,
                                  recording: recording,
                                  filteredDetections: filteredDetections,
                                  speciesNames: speciesNames,
                                  speciesCatalog: speciesList,
                                  selectedSpecies: selectedSpecies,
                                  playback: playback,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildToolbar(
    BuildContext context,
    AudioRecording recording,
    PlaybackSnapshot playback,
  ) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              recording.title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            Text(
              '${recording.fileName} • ${recording.sampleRateHz ?? "?"} Hz • '
              'Status: ${recording.analysisStatus}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<TimelineInteractionMode>(
              segments: const [
                ButtonSegment(
                  value: TimelineInteractionMode.scrub,
                  icon: Icon(Icons.touch_app_outlined, size: 16),
                  label: Text('Scrub'),
                ),
                ButtonSegment(
                  value: TimelineInteractionMode.selectRegion,
                  icon: _SelectRangeIcon(),
                  label: Text('Select Call'),
                ),
              ],
              selected: {_interactionMode},
              onSelectionChanged: (s) =>
                  setState(() => _interactionMode = s.first),
            ),
            OutlinedButton.icon(
              onPressed: () => showDialog<String>(
                context: context,
                builder: (ctx) => DataExportDialog(currentRecording: recording),
              ),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export'),
            ),
            FilledButton.icon(
              onPressed: _isAnalyzing ? null : () => _runAnalysis(recording),
              icon: _isAnalyzing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.science_outlined),
              label: Text(_isAnalyzing ? 'Analyzing...' : 'Run Analysis'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAnalysisErrorBanner(
    BuildContext context,
    AnalysisPortException err,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEF4444)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFDC2626)),
          const SizedBox(width: 10),
          Expanded(child: Text('${err.code.wireCode}: ${err.message}')),
          TextButton(
            onPressed: () {
              ref
                  .read(engineSettingsProvider.notifier)
                  .setEngineKind(AnalysisEngineKind.mock);
              setState(() => _analysisError = null);
            },
            child: const Text('Switch to Mock Engine'),
          ),
        ],
      ),
    );
  }

  Widget _buildZeroDetectionBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'No automatic frog calls detected. Switch to Select Call (or hold Shift+Drag) to label calls manually.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCanvasArea({
    required List<Detection> detections,
    required Map<String, String> speciesNames,
    required double playheadSec,
    required AudioRecording recording,
    required List<SpeciesProfile> speciesCatalog,
  }) {
    if (_isLoadingAudio) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_audioError != null) {
      return Center(child: Text(_audioError!));
    }
    if (_spectrogram == null) {
      return const Center(child: Text('No spectrogram data loaded.'));
    }

    return Row(
      children: [
        if (_freqZoomFactor > 1.0) ...[
          Tooltip(
            message: 'Pan spectrogram frequency band vertically',
            child: Container(
              width: 28,
              decoration: BoxDecoration(
                color: const Color(0xFF0F211B),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: RotatedBox(
                quarterTurns: 3,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 10),
                  ),
                  child: Slider(
                    value: _freqPanFraction,
                    min: 0.0,
                    max: 1.0,
                    onChanged: _setFreqPanFraction,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AudioTimelineCanvas(
              spectrogram: _spectrogram!,
              detections: detections,
              speciesNamesByUuid: speciesNames,
              playheadSec: playheadSec,
              selectedDetectionUuid: _selectedDetectionUuid,
              interactionMode: _interactionMode,
              onSeekSec: (sec) {
                ref
                    .read(audioPlaybackProvider.notifier)
                    .seek(Duration(milliseconds: (sec * 1000).round()));
              },
              onSelectDetection: (det) =>
                  _openVerifyModal(det, recording, speciesCatalog),
              onRegionSelected: (sel) =>
                  _handleManualRegionSelected(sel, recording, speciesCatalog),
              onWheelZoom: (deltaY, anchorFrac) {
                final stepDelta = deltaY < 0 ? 1 : -1;
                _setZoomStep(
                  _zoomStepIndex + stepDelta,
                  anchorFraction: anchorFrac,
                );
              },
              onFreqWheelZoom: (deltaY, anchorFreqFrac) {
                final stepDelta = deltaY < 0 ? 1 : -1;
                _setFreqZoomStep(
                  _freqZoomStepIndex + stepDelta,
                  anchorFreqFraction: anchorFreqFrac,
                );
              },
              onFreqDragPan:
                  _freqZoomFactor > 1.0 ? _panFreqByWindowFractionDelta : null,
              onWheelPan: (delta) {
                _panByFractionDelta(delta > 0 ? 0.15 : -0.15);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTransportAndZoomBar(PlaybackSnapshot playback) {
    final steps = _zoomSteps;
    final currentIdx = _zoomStepIndex.clamp(0, steps.length - 1);
    final zoomVal = steps[currentIdx];
    final windowMs = (_currentWindowSpanSec * 1000).round();
    final zoomLabel = zoomVal >= 10 || zoomVal == zoomVal.roundToDouble()
        ? '${zoomVal.round()}x'
        : '${zoomVal.toStringAsFixed(1)}x';
    final spanLabel = windowMs < 1000
        ? '$windowMs ms'
        : '${(_currentWindowSpanSec).toStringAsFixed(2)} s';

    final freqSteps = _freqZoomSteps;
    final freqIdx = _freqZoomStepIndex.clamp(0, freqSteps.length - 1);
    final freqZoomVal = freqSteps[freqIdx];
    final freqZoomLabel = freqZoomVal == freqZoomVal.roundToDouble()
        ? '${freqZoomVal.round()}x'
        : '${freqZoomVal.toStringAsFixed(1)}x';
    final minKhz = (_currentMinFreqHz / 1000.0).toStringAsFixed(1);
    final maxKhz = (_currentMaxFreqHz / 1000.0).toStringAsFixed(1);
    final freqBandLabel = '$minKhz–$maxKhz kHz';

    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton.filled(
                            tooltip: 'Play / Pause (Space)',
                            onPressed: () => ref
                                .read(audioPlaybackProvider.notifier)
                                .togglePlayPause(),
                            icon: Icon(
                              playback.isPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_fmtDurMs(playback.position)} / ${_fmtDurMs(playback.duration)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 10),
                          DropdownButton<double>(
                            value: playback.speed,
                            items: const [
                              DropdownMenuItem(value: 0.5, child: Text('0.5x')),
                              DropdownMenuItem(value: 1.0, child: Text('1.0x')),
                              DropdownMenuItem(value: 1.5, child: Text('1.5x')),
                              DropdownMenuItem(value: 2.0, child: Text('2.0x')),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                ref
                                    .read(audioPlaybackProvider.notifier)
                                    .setSpeed(v);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const SizedBox(
                  width: 34,
                  child: Text(
                    'Time',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                const Icon(Icons.zoom_out, size: 16),
                SizedBox(
                  width: 120,
                  child: Slider(
                    value: currentIdx.toDouble(),
                    min: 0,
                    max: math.max(1, steps.length - 1).toDouble(),
                    divisions: math.max(1, steps.length - 1),
                    label: '$zoomLabel ($spanLabel)',
                    onChanged: (v) => _setZoomStep(v.round()),
                  ),
                ),
                const Icon(Icons.zoom_in, size: 16),
                const SizedBox(width: 6),
                SizedBox(
                  width: 106,
                  child: Text(
                    '$zoomLabel ($spanLabel)',
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Scroll waveform: Time zoom • Scroll spectrogram: Freq zoom • Space: Play/Pause',
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                const SizedBox(width: 12),
                const SizedBox(
                  width: 34,
                  child: Text(
                    'Freq',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                const Icon(Icons.zoom_out, size: 16),
                SizedBox(
                  width: 120,
                  child: Slider(
                    value: freqIdx.toDouble(),
                    min: 0,
                    max: math.max(1, freqSteps.length - 1).toDouble(),
                    divisions: math.max(1, freqSteps.length - 1),
                    label: '$freqZoomLabel ($freqBandLabel)',
                    onChanged: (v) => _setFreqZoomStep(v.round()),
                  ),
                ),
                const Icon(Icons.zoom_in, size: 16),
                const SizedBox(width: 6),
                SizedBox(
                  width: 106,
                  child: Text(
                    '$freqZoomLabel ($freqBandLabel)',
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightSidebar({
    required BuildContext context,
    required AudioRecording recording,
    required List<Detection> filteredDetections,
    required Map<String, String> speciesNames,
    required List<SpeciesProfile> speciesCatalog,
    required SpeciesProfile? selectedSpecies,
    required PlaybackSnapshot playback,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Segment Jump List (${filteredDetections.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _segmentFilter,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('All Detections')),
                DropdownMenuItem(
                    value: 'known', child: Text('Known Calls (Green)')),
                DropdownMenuItem(
                    value: 'unknown', child: Text('Unknown Calls (Orange)')),
                DropdownMenuItem(
                    value: 'confirmed', child: Text('Confirmed Only')),
                DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _segmentFilter = v);
              },
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filteredDetections.isEmpty
                  ? const Center(child: Text('No segments match filter.'))
                  : ListView.separated(
                      itemCount: filteredDetections.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final d = filteredDetections[index];
                        final isUnknown = d.labelStatus == 'unknown_frog' ||
                            d.speciesUuid == null;
                        final name = isUnknown
                            ? 'UNKNOWN_FROG'
                            : (speciesNames[d.speciesUuid] ?? 'Known Frog');
                        final timeLabel =
                            '${(d.startMs / 1000.0).toStringAsFixed(2)}s – '
                            '${(d.endMs / 1000.0).toStringAsFixed(2)}s';
                        final isSelected =
                            d.detectionUuid == _selectedDetectionUuid;
                        final statusColor = detectionStatusColor(
                          d.labelStatus,
                          speciesUuid: d.speciesUuid,
                        );
                        final statusIcon = detectionStatusIcon(
                          d.labelStatus,
                          speciesUuid: d.speciesUuid,
                        );
                        final isPlayingThis = isSelected && playback.isPlaying;

                        return Container(
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context)
                                    .colorScheme
                                    .primaryContainer
                                    .withValues(alpha: 0.55)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.5),
                              width: isSelected ? 1.5 : 1.0,
                            ),
                          ),
                          child: ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            leading: Icon(
                              isPlayingThis
                                  ? Icons.pause_circle_filled
                                  : statusIcon,
                              color: statusColor,
                            ),
                            title: Text(
                              name,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '$timeLabel • ${detectionStatusLabel(d.labelStatus, speciesUuid: d.speciesUuid)}',
                              style: TextStyle(
                                color: statusColor.withValues(alpha: 0.85),
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                            onTap: () {
                              if (isSelected && playback.isPlaying) {
                                ref
                                    .read(audioPlaybackProvider.notifier)
                                    .pause();
                                return;
                              }
                              setState(
                                () => _selectedDetectionUuid = d.detectionUuid,
                              );
                              if (_zoomFactor > 1.0) {
                                _centerViewportOnSec(
                                  (d.startMs + d.endMs) / 2000.0,
                                );
                              }
                              ref
                                  .read(audioPlaybackProvider.notifier)
                                  .playSegment(
                                    Duration(milliseconds: d.startMs),
                                    Duration(milliseconds: d.endMs),
                                  );
                            },
                            trailing: IconButton(
                              tooltip: 'Verify / Re-Label',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _openVerifyModal(
                                d,
                                recording,
                                speciesCatalog,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (selectedSpecies != null) ...[
              const Divider(),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  selectedSpecies.commonName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  selectedSpecies.scientificName,
                  style: const TextStyle(fontStyle: FontStyle.italic),
                ),
                trailing: TextButton(
                  onPressed: () {
                    ref.read(selectedSpeciesUuidProvider.notifier).state =
                        selectedSpecies.speciesUuid;
                    ref.read(selectedNavTabProvider.notifier).state =
                        AppNavTab.speciesGuide;
                  },
                  child: const Text('Profile'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _fmtDurMs(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final ms = d.inMilliseconds.remainder(1000).toString().padLeft(3, '0');
    return '$m:$s.$ms';
  }
}

/// Custom horizontally elongated range-selection bracket icon (`|----|`)
/// so the "Select Call" toggle reads as a time-span selector rather than a camera snapshot.
class _SelectRangeIcon extends StatelessWidget {
  const _SelectRangeIcon();

  @override
  Widget build(BuildContext context) {
    final color =
        IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: 22,
      height: 14,
      child: CustomPaint(
        painter: _SelectRangeIconPainter(color),
      ),
    );
  }
}

class _SelectRangeIconPainter extends CustomPainter {
  const _SelectRangeIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Left vertical bar (with subtle inward ticks)
    canvas.drawLine(
      const Offset(1.5, 1.5),
      Offset(1.5, size.height - 1.5),
      paint,
    );
    canvas.drawLine(const Offset(1.5, 1.5), const Offset(4.5, 1.5), paint);
    canvas.drawLine(
      Offset(1.5, size.height - 1.5),
      Offset(4.5, size.height - 1.5),
      paint,
    );

    // Right vertical bar (with subtle inward ticks)
    final r = size.width - 1.5;
    canvas.drawLine(Offset(r, 1.5), Offset(r, size.height - 1.5), paint);
    canvas.drawLine(Offset(r - 3.0, 1.5), Offset(r, 1.5), paint);
    canvas.drawLine(
      Offset(r - 3.0, size.height - 1.5),
      Offset(r, size.height - 1.5),
      paint,
    );

    // Horizontal dashed/span line across the middle
    final midY = size.height / 2;
    canvas.drawLine(Offset(4.5, midY), Offset(r - 3.0, midY), paint);
  }

  @override
  bool shouldRepaint(covariant _SelectRangeIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Full-width YouTube / Kaleidoscope-style timeline scrubber & viewport pan bar.
///
/// - At `1x` zoom, clicking or dragging scrubs the playhead directly.
/// - When zoomed in (`> 1x`), dragging the highlighted viewport thumb pans the
///   spectrogram window smoothly across the entire recording.
class _TimelineOverviewBar extends StatefulWidget {
  const _TimelineOverviewBar({
    required this.totalSec,
    required this.windowStartSec,
    required this.windowEndSec,
    required this.playheadSec,
    required this.detections,
    required this.isZoomed,
    required this.onSeekSec,
    required this.onPanToStartSec,
  });

  final double totalSec;
  final double windowStartSec;
  final double windowEndSec;
  final double playheadSec;
  final List<Detection> detections;
  final bool isZoomed;
  final ValueChanged<double> onSeekSec;
  final ValueChanged<double> onPanToStartSec;

  @override
  State<_TimelineOverviewBar> createState() => _TimelineOverviewBarState();
}

class _TimelineOverviewBarState extends State<_TimelineOverviewBar> {
  double? _dragGrabOffsetSec;

  @override
  Widget build(BuildContext context) {
    final total = widget.totalSec.clamp(0.05, 1e9);
    final windowSpan =
        (widget.windowEndSec - widget.windowStartSec).clamp(0.02, total);

    return SizedBox(
      height: 22,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.clamp(1.0, 1e6);

          double xToSec(double dx) => (dx / width).clamp(0.0, 1.0) * total;

          return MouseRegion(
            cursor: widget.isZoomed
                ? SystemMouseCursors.grab
                : SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                final sec = xToSec(details.localPosition.dx);
                if (widget.isZoomed) {
                  widget.onPanToStartSec(
                    (sec - windowSpan / 2).clamp(0.0, total - windowSpan),
                  );
                } else {
                  widget.onSeekSec(sec);
                }
              },
              onHorizontalDragStart: (details) {
                final sec = xToSec(details.localPosition.dx);
                if (widget.isZoomed &&
                    sec >= widget.windowStartSec &&
                    sec <= widget.windowEndSec) {
                  _dragGrabOffsetSec = sec - widget.windowStartSec;
                } else if (widget.isZoomed) {
                  _dragGrabOffsetSec = windowSpan / 2;
                  widget.onPanToStartSec(
                    (sec - windowSpan / 2).clamp(0.0, total - windowSpan),
                  );
                } else {
                  widget.onSeekSec(sec);
                }
              },
              onHorizontalDragUpdate: (details) {
                final sec = xToSec(details.localPosition.dx);
                if (widget.isZoomed) {
                  final grab = _dragGrabOffsetSec ?? (windowSpan / 2);
                  widget.onPanToStartSec(
                    (sec - grab).clamp(0.0, total - windowSpan),
                  );
                } else {
                  widget.onSeekSec(sec);
                }
              },
              onHorizontalDragEnd: (_) => _dragGrabOffsetSec = null,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: CustomPaint(
                  size: Size(width, 22),
                  painter: _TimelineOverviewPainter(
                    totalSec: total,
                    windowStartSec: widget.windowStartSec,
                    windowEndSec: widget.windowEndSec,
                    playheadSec: widget.playheadSec,
                    detections: widget.detections,
                    isZoomed: widget.isZoomed,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TimelineOverviewPainter extends CustomPainter {
  const _TimelineOverviewPainter({
    required this.totalSec,
    required this.windowStartSec,
    required this.windowEndSec,
    required this.playheadSec,
    required this.detections,
    required this.isZoomed,
  });

  final double totalSec;
  final double windowStartSec;
  final double windowEndSec;
  final double playheadSec;
  final List<Detection> detections;
  final bool isZoomed;

  @override
  void paint(Canvas canvas, Size size) {
    // Track background
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0F211B),
    );

    // Detection markers
    for (final d in detections) {
      final l = ((d.startMs / 1000.0) / totalSec).clamp(0.0, 1.0) * size.width;
      final r = ((d.endMs / 1000.0) / totalSec).clamp(0.0, 1.0) * size.width;
      final isUnknown =
          d.labelStatus == 'unknown_frog' || d.speciesUuid == null;
      final color = d.labelStatus == 'rejected'
          ? const Color(0xFF64748B)
          : (isUnknown ? const Color(0xFFF59E0B) : const Color(0xFF22C55E));
      canvas.drawRect(
        Rect.fromLTRB(l, 5, math.max(l + 2.5, r), size.height - 5),
        Paint()..color = color.withValues(alpha: 0.75),
      );
    }

    // Zoomed viewport thumb
    if (isZoomed) {
      final left = (windowStartSec / totalSec).clamp(0.0, 1.0) * size.width;
      final right = (windowEndSec / totalSec).clamp(0.0, 1.0) * size.width;
      final thumb = Rect.fromLTRB(
        left,
        1,
        math.max(left + 12.0, right).clamp(0.0, size.width),
        size.height - 1,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(thumb, const Radius.circular(4)),
        Paint()..color = Colors.white.withValues(alpha: 0.20),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(thumb, const Radius.circular(4)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFF4ADE80),
      );
    }

    // Playhead progress line
    final px = (playheadSec / totalSec).clamp(0.0, 1.0) * size.width;
    canvas.drawLine(
      Offset(px, 0),
      Offset(px, size.height),
      Paint()
        ..color = const Color(0xFFFACC15)
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _TimelineOverviewPainter oldDelegate) {
    return oldDelegate.totalSec != totalSec ||
        oldDelegate.windowStartSec != windowStartSec ||
        oldDelegate.windowEndSec != windowEndSec ||
        oldDelegate.playheadSec != playheadSec ||
        oldDelegate.detections != detections ||
        oldDelegate.isZoomed != isZoomed;
  }
}
