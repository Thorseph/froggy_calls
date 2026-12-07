import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/providers/app_providers.dart';
import '../../core/providers/navigation_providers.dart';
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
  String? _loadedRecordingUuid;
  InspectedAudioMetadata? _inspectedMeta;
  SpectrogramData? _spectrogram;
  bool _isLoadingAudio = false;
  bool _isAnalyzing = false;
  String? _audioError;
  AnalysisPortException? _analysisError;

  double _zoomFactor = 1.0;
  double _panFraction = 0.0;
  String _segmentFilter = 'all';
  String? _selectedDetectionUuid;

  Future<void> _loadRecordingAudio(AudioRecording recording) async {
    _loadedRecordingUuid = recording.recordingUuid;
    setState(() {
      _isLoadingAudio = true;
      _audioError = null;
      _analysisError = null;
      _spectrogram = null;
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
    final totalSec = ((meta.durationMs ?? 30000) / 1000.0).clamp(1.0, 1e6);
    final windowSpan = (totalSec / _zoomFactor).clamp(1.0, totalSec);
    final maxStart = (totalSec - windowSpan).clamp(0.0, totalSec);
    final startSec = (_panFraction * maxStart).clamp(0.0, maxStart);
    final endSec = (startSec + windowSpan).clamp(startSec + 0.5, totalSec);

    final spec = await ref.read(spectrogramEngineProvider).computeForFileWindow(
          metadata: meta,
          windowStartSec: startSec,
          windowEndSec: endSec,
        );
    if (!mounted) return;
    setState(() => _spectrogram = spec);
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
            content: Text(
              'Detected "$firstMissing" which is not in your local catalog yet.',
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

  Future<void> _openVerifyModal(
    Detection detection,
    AudioRecording recording,
    List<SpeciesProfile> speciesCatalog,
  ) async {
    setState(() => _selectedDetectionUuid = detection.detectionUuid);
    String? clippedRelPath;

    // Best-effort WAV segment clipping so Promote-from-Unknown has exemplar audio.
    if (_inspectedMeta != null && _inspectedMeta!.fileFormat == 'wav') {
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
        clippedRelPath = p.posix
            .join('reference_audio', 'clip_${detection.detectionUuid}.wav');
      } catch (_) {}
    }

    if (!mounted) return;
    await showDialog<bool>(
      context: context,
      builder: (ctx) => VerifyDetectionDialog(
        detection: detection,
        recording: recording,
        speciesCatalog: speciesCatalog,
        clippedExemplarRelPath: clippedRelPath,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeUuid = ref.watch(activeRecordingUuidProvider);
    final recRepo = ref.watch(recordingRepositoryProvider);
    final speciesRepo = ref.watch(speciesRepositoryProvider);
    final playback = ref.watch(audioPlaybackProvider);

    if (activeUuid == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.graphic_eq, size: 48),
            const SizedBox(height: 12),
            const Text(
                'Select a recording from the Library to inspect its waveform and spectrogram.'),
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

                return Padding(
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
                                      playheadSec:
                                          playback.position.inMilliseconds /
                                              1000.0,
                                      recording: recording,
                                      speciesCatalog: speciesList,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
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
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
          children: [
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
          Text(
              'No frog calls detected in this recording. You can still inspect the spectrogram manually.'),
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

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AudioTimelineCanvas(
        spectrogram: _spectrogram!,
        detections: detections,
        speciesNamesByUuid: speciesNames,
        playheadSec: playheadSec,
        selectedDetectionUuid: _selectedDetectionUuid,
        onSeekSec: (sec) {
          ref
              .read(audioPlaybackProvider.notifier)
              .seek(Duration(milliseconds: (sec * 1000).round()));
        },
        onSelectDetection: (det) =>
            _openVerifyModal(det, recording, speciesCatalog),
      ),
    );
  }

  Widget _buildTransportAndZoomBar(PlaybackSnapshot playback) {
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton.filled(
                  onPressed: () => ref
                      .read(audioPlaybackProvider.notifier)
                      .togglePlayPause(),
                  icon: Icon(
                    playback.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${_fmtDur(playback.position)} / ${_fmtDur(playback.duration)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 12),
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
                      ref.read(audioPlaybackProvider.notifier).setSpeed(v);
                    }
                  },
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Zoom: '),
                SegmentedButton<double>(
                  segments: const [
                    ButtonSegment(value: 1.0, label: Text('1x')),
                    ButtonSegment(value: 2.0, label: Text('2x')),
                    ButtonSegment(value: 4.0, label: Text('4x')),
                    ButtonSegment(value: 8.0, label: Text('8x')),
                  ],
                  selected: {_zoomFactor},
                  onSelectionChanged: (s) {
                    setState(() => _zoomFactor = s.first);
                    _recomputeSpectrogramWindow();
                  },
                ),
                if (_zoomFactor > 1.0) ...[
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 140,
                    child: Slider(
                      value: _panFraction,
                      onChanged: (v) => setState(() => _panFraction = v),
                      onChangeEnd: (_) => _recomputeSpectrogramWindow(),
                    ),
                  ),
                ],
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
                    value: 'unknown', child: Text('Unknown Calls (Amber)')),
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
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final d = filteredDetections[index];
                        final isUnknown = d.labelStatus == 'unknown_frog' ||
                            d.speciesUuid == null;
                        final name = isUnknown
                            ? 'UNKNOWN_FROG'
                            : (speciesNames[d.speciesUuid] ?? 'Known Frog');
                        final timeLabel =
                            '${(d.startMs / 1000.0).toStringAsFixed(1)}s – '
                            '${(d.endMs / 1000.0).toStringAsFixed(1)}s';

                        return ListTile(
                          dense: true,
                          selected: d.detectionUuid == _selectedDetectionUuid,
                          leading: Icon(
                            isUnknown ? Icons.help_outline : Icons.check_circle,
                            color: isUnknown
                                ? const Color(0xFFD97706)
                                : const Color(0xFF16A34A),
                          ),
                          title: Text(name, overflow: TextOverflow.ellipsis),
                          subtitle: Text('$timeLabel • ${d.labelStatus}'),
                          onTap: () {
                            setState(
                              () => _selectedDetectionUuid = d.detectionUuid,
                            );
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
                subtitle: Text(selectedSpecies.scientificName),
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

  String _fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
