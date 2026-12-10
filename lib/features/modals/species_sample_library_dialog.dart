import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/providers/app_providers.dart';
import '../../data/audio_engine/audio_playback_controller.dart';
import '../../data/database/app_database.dart';
import 'verify_detection_dialog.dart';

/// Prompts to remove a species audio sample using the Workspace's
/// [VerifyDetectionDialog] when the sample originates from a Workspace
/// detection, or a matching confirmation dialog for standalone uploaded files.
Future<void> promptRemoveSpeciesAudioSample({
  required BuildContext context,
  required WidgetRef ref,
  required SpeciesProfile species,
  required SpeciesAudioSample sample,
}) async {
  final recRepo = ref.read(recordingRepositoryProvider);
  final speciesRepo = ref.read(speciesRepositoryProvider);

  if (sample.sourceDetectionUuid != null &&
      sample.sourceRecordingUuid != null) {
    final det = await recRepo.getDetection(sample.sourceDetectionUuid!);
    final rec = await recRepo.getRecording(sample.sourceRecordingUuid!);
    final catalog = await speciesRepo.getSpeciesList(includeArchived: true);
    if (det != null && rec != null && context.mounted) {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => VerifyDetectionDialog(
          detection: det,
          recording: rec,
          speciesCatalog: catalog,
          clippedExemplarRelPath: sample.audioRelPath,
        ),
      );
      if (result == true) {
        final updated = await recRepo.getDetection(det.detectionUuid);
        if (updated == null ||
            updated.labelStatus == 'rejected' ||
            updated.speciesUuid != species.speciesUuid) {
          await speciesRepo.deleteAudioSample(sample.sampleUuid);
        }
      }
      return;
    }
  }

  if (!context.mounted) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.delete_outline, color: Color(0xFFDC2626)),
          SizedBox(width: 8),
          Text('Remove Audio Sample'),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Remove "${sample.label}" from ${species.commonName}\'s Sample Library?',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'This removes the sample from this frog\'s library. Original source recordings in your Library are never deleted.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Text(
              'Click outside this window to cancel without removing.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
            foregroundColor: Theme.of(ctx).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Remove Sample'),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    await speciesRepo.deleteAudioSample(sample.sampleUuid);
  }
}

/// Modal showing all audio samples collected for a frog species (including the
/// up to 3 previewed on the species card), with whole-file multi-selection,
/// play/pause, star/unstar (max 1 featured), and removal confirmation.
class SpeciesSampleLibraryDialog extends ConsumerStatefulWidget {
  const SpeciesSampleLibraryDialog({
    super.key,
    required this.species,
  });

  final SpeciesProfile species;

  @override
  ConsumerState<SpeciesSampleLibraryDialog> createState() =>
      _SpeciesSampleLibraryDialogState();
}

class _SpeciesSampleLibraryDialogState
    extends ConsumerState<SpeciesSampleLibraryDialog> {
  String? _playingSampleUuid;
  String? _maxWarningMessage;
  Timer? _maxWarningTimer;

  @override
  void dispose() {
    _maxWarningTimer?.cancel();
    super.dispose();
  }

  void _showBriefMaxWarning() {
    _maxWarningTimer?.cancel();
    setState(() {
      _maxWarningMessage =
          'Maximum featured samples (1) already selected — unstar the current one first.';
    });
    _maxWarningTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _maxWarningMessage = null);
      }
    });
  }

  Future<void> _addWholeAudioFiles() async {
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: 'Add Audio Samples to ${widget.species.commonName}',
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['wav', 'flac', 'mp3', 'ogg'],
    );
    final paths =
        picked?.files.map((f) => f.path).whereType<String>().toList() ??
            const [];
    if (paths.isEmpty || !mounted) return;

    var addedCount = 0;
    for (final filePath in paths) {
      try {
        final sourceFile = File(filePath);
        final sampleUuid = const Uuid().v4();
        final relPath =
            await ref.read(mediaStoreProvider).importSpeciesAudioSample(
                  sourceFile,
                  speciesUuid: widget.species.speciesUuid,
                  sampleUuid: sampleUuid,
                );

        int? durationMs;
        try {
          final meta =
              await ref.read(audioFileInspectorProvider).inspect(sourceFile);
          durationMs = meta.durationMs;
        } catch (_) {}

        final label = p.basenameWithoutExtension(filePath);
        await ref.read(speciesRepositoryProvider).addAudioSample(
              sampleUuid: sampleUuid,
              speciesUuid: widget.species.speciesUuid,
              audioRelPath: relPath,
              label: label,
              durationMs: durationMs,
              minFreqHz: widget.species.minFreqHz,
              maxFreqHz: widget.species.maxFreqHz,
            );
        addedCount++;
      } catch (_) {}
    }

    if (!mounted || addedCount == 0) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          addedCount == 1
              ? 'Added 1 audio sample to ${widget.species.commonName}.'
              : 'Added $addedCount audio samples to ${widget.species.commonName}.',
        ),
      ),
    );
  }

  Future<void> _togglePlaySample(
    SpeciesAudioSample sample,
    PlaybackSnapshot playback,
  ) async {
    final ctrl = ref.read(audioPlaybackProvider.notifier);
    if (_playingSampleUuid == sample.sampleUuid && playback.isPlaying) {
      await ctrl.pause();
      return;
    }

    try {
      final file =
          ref.read(mediaStoreProvider).resolveFile(sample.audioRelPath);
      if (!file.existsSync()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Audio sample file was not found on disk.'),
          ),
        );
        return;
      }
      setState(() => _playingSampleUuid = sample.sampleUuid);
      await ctrl.openFile(file.path);
      await ctrl.play();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Playback error: $e')),
      );
    }
  }

  Future<void> _handleStarTap(
    SpeciesAudioSample sample,
    List<SpeciesAudioSample> allSamples,
  ) async {
    final speciesRepo = ref.read(speciesRepositoryProvider);
    if (sample.isFeatured) {
      await speciesRepo.unfeatureAudioSamples(widget.species.speciesUuid);
      return;
    }
    final alreadyHasFeatured = allSamples.any((s) => s.isFeatured);
    if (alreadyHasFeatured) {
      _showBriefMaxWarning();
      return;
    }
    await speciesRepo.setFeaturedAudioSample(
      speciesUuid: widget.species.speciesUuid,
      sampleUuid: sample.sampleUuid,
    );
  }

  @override
  Widget build(BuildContext context) {
    final speciesRepo = ref.watch(speciesRepositoryProvider);
    final playback = ref.watch(audioPlaybackProvider);

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.library_music_outlined),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${widget.species.commonName} — Sample Library'),
                Text(
                  widget.species.scientificName,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: _addWholeAudioFiles,
            icon: const Icon(Icons.audio_file_outlined, size: 18),
            label: const Text('Add Audio Samples'),
          ),
        ],
      ),
      content: SizedBox(
        width: 600,
        height: 420,
        child: StreamBuilder<List<SpeciesAudioSample>>(
          stream: speciesRepo
              .watchAudioSamplesForSpecies(widget.species.speciesUuid),
          builder: (context, snapshot) {
            final samples = snapshot.data ?? const [];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'All ${samples.length} sample(s) saved for this frog (including samples displayed on the species card). Star 1 sample to feature it as the playable snippet.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _maxWarningMessage != null
                      ? Container(
                          key: const ValueKey('max_star_warning'),
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF59E0B)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline,
                                size: 18,
                                color: Color(0xFFD97706),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _maxWarningMessage!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                Expanded(
                  child: samples.isEmpty
                      ? Center(
                          child: Text(
                            'No audio samples saved for ${widget.species.commonName} yet.\nClick "Add Audio Samples" to select whole audio files or clip calls in the Workspace.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  Theme.of(context).colorScheme.outlineVariant,
                            ),
                          ),
                          child: ListView.separated(
                            itemCount: samples.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final sample = samples[index];
                              final isPlayingThis =
                                  _playingSampleUuid == sample.sampleUuid &&
                                      playback.isPlaying;
                              final parts = <String>[];
                              if (sample.durationMs != null &&
                                  sample.durationMs! > 0) {
                                parts.add(
                                  sample.durationMs! < 1000
                                      ? '${sample.durationMs} ms'
                                      : '${(sample.durationMs! / 1000.0).toStringAsFixed(2)} s',
                                );
                              }
                              if (sample.minFreqHz != null &&
                                  sample.maxFreqHz != null) {
                                parts.add(
                                  '${sample.minFreqHz!.round()}–${sample.maxFreqHz!.round()} Hz',
                                );
                              }
                              if (sample.isFeatured) {
                                parts.add('Featured Snippet');
                              }
                              if (index < 3) {
                                parts.add('Shown on Card');
                              }

                              return ListTile(
                                dense: true,
                                leading: IconButton(
                                  tooltip: isPlayingThis ? 'Pause' : 'Play',
                                  icon: Icon(
                                    isPlayingThis
                                        ? Icons.pause_circle_filled
                                        : Icons.play_circle_outline,
                                  ),
                                  onPressed: () =>
                                      _togglePlaySample(sample, playback),
                                ),
                                title: Text(
                                  sample.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: parts.isNotEmpty
                                    ? Text(parts.join(' • '))
                                    : null,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: sample.isFeatured
                                          ? 'Unstar featured snippet'
                                          : 'Star as featured snippet (max 1)',
                                      icon: Icon(
                                        sample.isFeatured
                                            ? Icons.star
                                            : Icons.star_border,
                                        color: sample.isFeatured
                                            ? const Color(0xFFD97706)
                                            : null,
                                      ),
                                      onPressed: () =>
                                          _handleStarTap(sample, samples),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove sample',
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                      ),
                                      onPressed: () =>
                                          promptRemoveSpeciesAudioSample(
                                        context: context,
                                        ref: ref,
                                        species: widget.species,
                                        sample: sample,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
