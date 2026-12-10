import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/providers/navigation_providers.dart';
import '../../data/audio_engine/audio_playback_controller.dart';
import '../../data/database/app_database.dart';
import '../modals/species_editor_dialog.dart';
import '../modals/species_pack_wizard_dialog.dart';
import '../modals/species_sample_library_dialog.dart';

/// Screen 3: Species Guide, Editable Catalog & Per-Species Audio Library
/// (`FR-06`, `FR-14`, `FR-15`).
class SpeciesGuideScreen extends ConsumerStatefulWidget {
  const SpeciesGuideScreen({super.key});

  @override
  ConsumerState<SpeciesGuideScreen> createState() => _SpeciesGuideScreenState();
}

class _SpeciesGuideScreenState extends ConsumerState<SpeciesGuideScreen> {
  final _searchController = TextEditingController();
  bool _includeArchived = false;
  String? _maxStarWarning;
  Timer? _maxStarTimer;

  @override
  void dispose() {
    _maxStarTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _showBriefMaxStarWarning() {
    _maxStarTimer?.cancel();
    setState(() {
      _maxStarWarning =
          'Maximum featured samples (1) already selected — unstar the current one first.';
    });
    _maxStarTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _maxStarWarning = null);
    });
  }

  Future<void> _openSampleLibrary(SpeciesProfile species) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => SpeciesSampleLibraryDialog(species: species),
    );
  }

  Future<void> _handleInlineStarTap(
    SpeciesProfile species,
    SpeciesAudioSample sample,
    List<SpeciesAudioSample> allSamples,
  ) async {
    final speciesRepo = ref.read(speciesRepositoryProvider);
    if (sample.isFeatured) {
      await speciesRepo.unfeatureAudioSamples(species.speciesUuid);
      return;
    }
    if (allSamples.any((s) => s.isFeatured)) {
      _showBriefMaxStarWarning();
      return;
    }
    await speciesRepo.setFeaturedAudioSample(
      speciesUuid: species.speciesUuid,
      sampleUuid: sample.sampleUuid,
    );
  }

  Future<void> _openEditor({SpeciesProfile? existing}) async {
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => SpeciesEditorDialog(existingSpecies: existing),
    );
    if (result != null && mounted) {
      if (result == '__archived__') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Species is linked to existing detections and was archived safely.',
            ),
          ),
        );
      } else if (result == '__deleted__') {
        ref.read(selectedSpeciesUuidProvider.notifier).state = null;
      } else {
        ref.read(selectedSpeciesUuidProvider.notifier).state = result;
      }
    }
  }

  Future<void> _openPackWizard() async {
    final msg = await showDialog<String>(
      context: context,
      builder: (ctx) => const SpeciesPackWizardDialog(),
    );
    if (msg != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _playAudioRelPath(String relPath) async {
    try {
      final file = ref.read(mediaStoreProvider).resolveFile(relPath);
      if (!file.existsSync()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Audio clip file was not found on disk.')),
        );
        return;
      }
      final ctrl = ref.read(audioPlaybackProvider.notifier);
      await ctrl.openFile(file.path);
      await ctrl.play();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Playback error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final speciesRepo = ref.watch(speciesRepositoryProvider);
    final selectedUuid = ref.watch(selectedSpeciesUuidProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Species Guide & Editable Catalog',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text(
                    'Browse BirdNET-style frog cards, build per-species audio libraries, or import .frogpack.zip / CSV.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openPackWizard,
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('Import / Export Species Pack'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add),
                    label: const Text('New Species Profile'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText:
                        'Search common name, scientific name, or family...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilterChip(
                label: const Text('Show Archived'),
                selected: _includeArchived,
                onSelected: (v) => setState(() => _includeArchived = v),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: StreamBuilder<List<SpeciesProfile>>(
              stream:
                  speciesRepo.watchSpecies(includeArchived: _includeArchived),
              builder: (context, snapshot) {
                final list = snapshot.data ?? const [];
                final q = _searchController.text.trim().toLowerCase();
                final filtered = list.where((s) {
                  if (q.isEmpty) return true;
                  final text = '${s.commonName} ${s.scientificName} '
                          '${s.taxonomicFamily ?? ''}'
                      .toLowerCase();
                  return text.contains(q);
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'No frog species profiles in this view yet.',
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: () => _openEditor(),
                          icon: const Icon(Icons.add),
                          label: const Text('Create First Frog Profile'),
                        ),
                      ],
                    ),
                  );
                }

                final selected = filtered
                        .where((s) => s.speciesUuid == selectedUuid)
                        .firstOrNull ??
                    filtered.first;

                return Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final s = filtered[index];
                          final isSelected =
                              s.speciesUuid == selected.speciesUuid;
                          return ListTile(
                            selected: isSelected,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                              ),
                            ),
                            leading: CircleAvatar(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              child: const Icon(Icons.pets),
                            ),
                            title: Text(
                              s.commonName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: s.scientificName,
                                    style: const TextStyle(
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                  if (s.taxonomicFamily != null)
                                    TextSpan(text: ' • ${s.taxonomicFamily}'),
                                ],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: s.isArchived
                                ? const Chip(label: Text('Archived'))
                                : (s.minFreqHz != null && s.maxFreqHz != null
                                    ? Text(
                                        '${s.minFreqHz!.round()}–${s.maxFreqHz!.round()} Hz',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      )
                                    : null),
                            onTap: () => ref
                                .read(selectedSpeciesUuidProvider.notifier)
                                .state = s.speciesUuid,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 3,
                      child: _buildDetailPanel(context, selected),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailPanel(BuildContext context, SpeciesProfile species) {
    final mediaStore = ref.watch(mediaStoreProvider);
    final speciesRepo = ref.watch(speciesRepositoryProvider);
    File? photoFile;
    if (species.referencePhotoRelPath != null) {
      try {
        final candidate =
            mediaStore.resolveFile(species.referencePhotoRelPath!);
        if (candidate.existsSync()) photoFile = candidate;
      } catch (_) {}
    }

    return StreamBuilder<List<SpeciesAudioSample>>(
      stream: speciesRepo.watchAudioSamplesForSpecies(species.speciesUuid),
      builder: (context, sampleSnap) {
        final samples = sampleSnap.data ?? const [];
        final featuredSample = samples.where((s) => s.isFeatured).firstOrNull ??
            samples.firstOrNull;
        final featuredRelPath =
            featuredSample?.audioRelPath ?? species.referenceAudioRelPath;

        File? featuredFile;
        if (featuredRelPath != null && featuredRelPath.isNotEmpty) {
          try {
            final candidate = mediaStore.resolveFile(featuredRelPath);
            if (candidate.existsSync()) featuredFile = candidate;
          } catch (_) {}
        }

        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side:
                BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: photoFile != null
                            ? Image.file(
                                photoFile,
                                width: 110,
                                height: 110,
                                fit: BoxFit.cover,
                              )
                            : Container(
                                width: 110,
                                height: 110,
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh,
                                child: const Icon(Icons.photo_camera_outlined,
                                    size: 36),
                              ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              species.commonName,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              species.scientificName,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontStyle: FontStyle.italic),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (species.taxonomicFamily != null)
                                  Chip(
                                    label: Text(
                                      'Family: ${species.taxonomicFamily}',
                                    ),
                                  ),
                                if (species.gbifTaxonKey != null)
                                  Chip(
                                    label:
                                        Text('GBIF: ${species.gbifTaxonKey}'),
                                  ),
                                if (species.amphibiaWebId != null)
                                  Chip(
                                    label: Text(
                                      'AmphibiaWeb: ${species.amphibiaWebId}',
                                    ),
                                  ),
                                Chip(
                                    label: Text('License: ${species.license}')),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _openEditor(existing: species),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit Profile'),
                      ),
                      if (species.isArchived)
                        OutlinedButton.icon(
                          onPressed: () =>
                              speciesRepo.restoreSpecies(species.speciesUuid),
                          icon: const Icon(Icons.unarchive_outlined),
                          label: const Text('Restore Species'),
                        ),
                      if (featuredFile != null && featuredRelPath != null)
                        FilledButton.tonalIcon(
                          onPressed: () => _playAudioRelPath(featuredRelPath),
                          icon: const Icon(Icons.volume_up_outlined),
                          label: Text(
                            featuredSample != null
                                ? 'Play Featured Snippet'
                                : 'Play Exemplar Call',
                          ),
                        ),
                    ],
                  ),
                  const Divider(height: 28),
                  _buildAudioLibrarySection(context, species, samples),
                  const Divider(height: 28),
                  _infoBlock(
                    context,
                    'Call Frequency Band',
                    (species.minFreqHz != null && species.maxFreqHz != null)
                        ? '${species.minFreqHz!.round()} Hz – ${species.maxFreqHz!.round()} Hz'
                        : 'Not specified',
                  ),
                  _infoBlock(
                    context,
                    'Call Acoustic Description',
                    species.callDescription ?? 'No description recorded yet.',
                  ),
                  _infoBlock(
                    context,
                    'Habitat & Regional Distribution',
                    species.habitatAndRegionNotes ??
                        'No habitat notes recorded yet.',
                  ),
                  _infoBlock(
                    context,
                    'Provenance',
                    species.provenanceNotes ?? 'Local entry',
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAudioLibrarySection(
    BuildContext context,
    SpeciesProfile species,
    List<SpeciesAudioSample> samples,
  ) {
    final visibleSamples = samples.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Species Audio Library (${samples.length})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _openSampleLibrary(species),
              icon: const Icon(Icons.library_music_outlined, size: 18),
              label: const Text('Sample Library'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Showing up to 3 samples on this card. Open Sample Library to view all samples, upload whole audio files, star/unstar the featured snippet, or remove samples.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (_maxStarWarning != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFF59E0B)),
            ),
            child: Text(
              _maxStarWarning!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (visibleSamples.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: const Text(
              'No audio samples assigned to this frog yet. Click "Sample Library" to add audio files or select & label calls in the Workspace.',
            ),
          )
        else ...[
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visibleSamples.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final sample = visibleSamples[index];
                final parts = <String>[];
                if (sample.durationMs != null && sample.durationMs! > 0) {
                  parts.add(
                    sample.durationMs! < 1000
                        ? '${sample.durationMs} ms'
                        : '${(sample.durationMs! / 1000.0).toStringAsFixed(2)} s',
                  );
                }
                if (sample.minFreqHz != null && sample.maxFreqHz != null) {
                  parts.add(
                    '${sample.minFreqHz!.round()}–${sample.maxFreqHz!.round()} Hz',
                  );
                }
                if (sample.isFeatured) {
                  parts.add('Featured Snippet');
                }

                return ListTile(
                  dense: true,
                  leading: IconButton(
                    tooltip: 'Play sample',
                    icon: const Icon(Icons.play_circle_outline),
                    onPressed: () => _playAudioRelPath(sample.audioRelPath),
                  ),
                  title: Text(
                    sample.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: parts.isNotEmpty ? Text(parts.join(' • ')) : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: sample.isFeatured
                            ? 'Unstar featured snippet'
                            : 'Star as featured snippet (max 1)',
                        icon: Icon(
                          sample.isFeatured ? Icons.star : Icons.star_border,
                          color: sample.isFeatured
                              ? const Color(0xFFD97706)
                              : null,
                        ),
                        onPressed: () =>
                            _handleInlineStarTap(species, sample, samples),
                      ),
                      IconButton(
                        tooltip: 'Remove sample',
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => promptRemoveSpeciesAudioSample(
                          context: context,
                          ref: ref,
                          species: species,
                          sample: sample,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (samples.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Showing 3 of ${samples.length} samples — open Sample Library to see all.',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _infoBlock(BuildContext context, String label, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(body),
        ],
      ),
    );
  }
}
