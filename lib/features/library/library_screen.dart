import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/providers/navigation_providers.dart';
import '../../core/theme/detection_status_style.dart';
import '../../data/database/app_database.dart';
import '../modals/data_export_dialog.dart';
import '../modals/import_metadata_dialog.dart';

/// Screen 1: Library & Recordings Dashboard (`FR-01`, `FR-02`, `FR-10`, `FR-11`).
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _searchController = TextEditingController();
  final Set<String> _expandedRecordings = {};
  String _statusFilter = 'all';
  bool _isDragging = false;
  bool _isAnalyzing = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: ['wav', 'mp3', 'flac', 'ogg'],
    );
    if (result == null) return;
    final files = result.paths.whereType<String>().map(File.new).toList();
    await _handleIncomingFiles(files);
  }

  Future<void> _handleIncomingFiles(List<File> files) async {
    for (final file in files) {
      if (!mounted) return;
      final res = await showDialog<ImportModalResult>(
        context: context,
        builder: (ctx) => ImportMetadataDialog(sourceFile: file),
      );
      if (res == null || !mounted) continue;

      if (res.openAudacityGuide) {
        ref.read(selectedUserGuideSlugProvider.notifier).state =
            '01_AUDIO_PREP';
        ref.read(selectedNavTabProvider.notifier).state = AppNavTab.userGuide;
        return;
      }

      if (res.recordingUuid != null) {
        ref.read(activeRecordingUuidProvider.notifier).state =
            res.recordingUuid;
        if (res.analyzeImmediately) {
          final rec = await ref
              .read(recordingRepositoryProvider)
              .getRecording(res.recordingUuid!);
          if (rec != null && mounted) {
            await _runAnalysisAndOpen(rec);
          }
        }
      }
    }
  }

  Future<void> _runAnalysisAndOpen(AudioRecording recording) async {
    setState(() => _isAnalyzing = true);
    try {
      final settings = ref.read(engineSettingsProvider);
      final port = ref.read(audioAnalysisPortProvider);
      await ref.read(analysisOrchestratorProvider).runAnalysis(
            recording: recording,
            port: port,
            minConfidence: settings.minConfidence,
          );
      if (!mounted) return;
      ref.read(activeRecordingUuidProvider.notifier).state =
          recording.recordingUuid;
      ref.read(selectedNavTabProvider.notifier).state = AppNavTab.workspace;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Analysis failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  Future<void> _openExportModal({AudioRecording? recording}) async {
    final exportedPath = await showDialog<String>(
      context: context,
      builder: (ctx) => DataExportDialog(currentRecording: recording),
    );
    if (exportedPath != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exported data to $exportedPath')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final recRepo = ref.watch(recordingRepositoryProvider);
    final speciesRepo = ref.watch(speciesRepositoryProvider);

    final content = Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context),
          const SizedBox(height: 14),
          _buildDropBanner(context),
          const SizedBox(height: 14),
          _buildFilterBar(),
          if (_isAnalyzing) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 12),
          Expanded(
            child: StreamBuilder<List<SpeciesProfile>>(
              stream: speciesRepo.watchSpecies(includeArchived: true),
              builder: (context, spSnap) {
                final speciesById = {
                  for (final s in (spSnap.data ?? const <SpeciesProfile>[]))
                    s.speciesUuid: s,
                };
                return StreamBuilder<List<AudioRecording>>(
                  stream: recRepo.watchLibrary(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final all = snapshot.data ?? const [];
                    final query = _searchController.text.trim().toLowerCase();
                    final filtered = all.where((r) {
                      if (_statusFilter != 'all' &&
                          r.analysisStatus != _statusFilter) {
                        return false;
                      }
                      if (query.isNotEmpty) {
                        final haystack =
                            '${r.title} ${r.fileName} ${r.siteName ?? ''}'
                                .toLowerCase();
                        if (!haystack.contains(query)) return false;
                      }
                      return true;
                    }).toList();

                    if (filtered.isEmpty) {
                      return Center(
                        child: Text(
                          all.isEmpty
                              ? 'No recordings yet. Drag & drop WAV, FLAC, MP3, or OGG files (up to 512 MB) above to begin.'
                              : 'No recordings match your current search or filter.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => _buildRecordingCard(
                        context,
                        filtered[index],
                        speciesById,
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );

    // `desktop_drop` loads a native DLL via FFI that is absent in `flutter test`.
    if (Platform.environment['FLUTTER_TEST'] == 'true') {
      return content;
    }

    return DropTarget(
      onEnter: (_) => setState(() => _isDragging = true),
      onLeave: () => setState(() => _isDragging = false),
      onDrop: (details) async {
        setState(() => _isDragging = false);
        final files = <File>[];
        for (final item in details.items) {
          if (item is DropFileItem) {
            final path = item.localPath;
            if (path != null && path.isNotEmpty) files.add(File(path));
          }
        }
        if (files.isNotEmpty) {
          await _handleIncomingFiles(files);
        }
      },
      child: content,
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Library & Recordings Dashboard',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            Text(
              'Offline local audio library (up to 512 MB per WAV, FLAC, MP3, or OGG file)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: () => _openExportModal(),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export Library Data'),
            ),
            FilledButton.icon(
              onPressed: _pickFiles,
              icon: const Icon(Icons.add),
              label: const Text('Import Audio Files'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDropBanner(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: _pickFiles,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        decoration: BoxDecoration(
          color: _isDragging
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                _isDragging ? colorScheme.primary : colorScheme.outlineVariant,
            width: _isDragging ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.upload_file,
              color: colorScheme.primary,
              size: 28,
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Text(
                'Drag and drop field audio here (WAV, FLAC, MP3, OGG — max 512 MB), '
                'or click to browse files.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText:
                  'Search by recording title, filename, or wetland site...',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 230,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _statusFilter,
            decoration: const InputDecoration(
              labelText: 'Status',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: const [
              DropdownMenuItem(value: 'all', child: Text('All Statuses')),
              DropdownMenuItem(value: 'unreviewed', child: Text('Unreviewed')),
              DropdownMenuItem(
                value: 'mock_analyzed',
                child: Text('Mock Analyzed'),
              ),
              DropdownMenuItem(
                  value: 'in_progress', child: Text('In Progress')),
              DropdownMenuItem(value: 'reviewed', child: Text('Reviewed')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _statusFilter = v);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecordingCard(
    BuildContext context,
    AudioRecording r,
    Map<String, SpeciesProfile> speciesById,
  ) {
    final sizeMb = (r.fileSizeBytes / (1024 * 1024)).toStringAsFixed(2);
    final durStr = r.durationMs != null
        ? '${(r.durationMs! / 1000.0).toStringAsFixed(1)}s'
        : '--';
    final isExpanded = _expandedRecordings.contains(r.recordingUuid);
    final fileExists = File(r.sourceFilePath).existsSync();
    final recRepo = ref.read(recordingRepositoryProvider);

    return StreamBuilder<List<Detection>>(
      stream: recRepo.watchDetectionsForRecording(r.recordingUuid),
      builder: (context, detSnap) {
        final detections = detSnap.data ?? const [];

        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side:
                BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor:
                          Theme.of(context).colorScheme.primaryContainer,
                      child: const Icon(Icons.graphic_eq),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  r.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Chip(
                                label: Text(r.analysisStatus),
                                visualDensity: VisualDensity.compact,
                              ),
                              if (!fileExists) ...[
                                const SizedBox(width: 6),
                                const Tooltip(
                                  message:
                                      'Original external audio file was moved or deleted before local persistence was enabled. Delete this entry or re-import the file.',
                                  child: Chip(
                                    avatar: Icon(
                                      Icons.warning_amber_rounded,
                                      size: 16,
                                      color: Color(0xFFB45309),
                                    ),
                                    label: Text(
                                      'Missing File',
                                      style: TextStyle(
                                        color: Color(0xFF92400E),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    backgroundColor: Color(0xFFFFFBEB),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ],
                              if (r.isLocationSensitive) ...[
                                const SizedBox(width: 6),
                                const Tooltip(
                                  message:
                                      'Location-Sensitive habitat GPS protected',
                                  child: Icon(Icons.lock_outline, size: 16),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${r.fileName} • ${r.fileFormat.toUpperCase()} • '
                            '$sizeMb MB • $durStr'
                            '${r.siteName != null ? " • Site: ${r.siteName}" : ""}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              if (isExpanded) {
                                _expandedRecordings.remove(r.recordingUuid);
                              } else {
                                _expandedRecordings.add(r.recordingUuid);
                              }
                            });
                          },
                          icon: Icon(
                            isExpanded ? Icons.expand_less : Icons.expand_more,
                            size: 18,
                          ),
                          label: Text('Calls (${detections.length})'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _isAnalyzing
                              ? null
                              : () => _runAnalysisAndOpen(r),
                          icon: const Icon(Icons.science_outlined, size: 18),
                          label: const Text('Analyze'),
                        ),
                        FilledButton.icon(
                          onPressed: () {
                            ref
                                .read(activeRecordingUuidProvider.notifier)
                                .state = r.recordingUuid;
                            ref.read(selectedNavTabProvider.notifier).state =
                                AppNavTab.workspace;
                          },
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('Workspace'),
                        ),
                        IconButton(
                          tooltip: 'Export Detections',
                          onPressed: () => _openExportModal(recording: r),
                          icon: const Icon(Icons.download_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete Recording',
                          onPressed: () async {
                            await ref
                                .read(recordingRepositoryProvider)
                                .deleteRecording(r.recordingUuid);
                            await ref
                                .read(mediaStoreProvider)
                                .deleteManagedRecordingFileIfOwned(
                                  r.sourceFilePath,
                                );
                          },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ],
                ),
                if (isExpanded) ...[
                  const Divider(height: 18),
                  if (detections.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'No calls selected or detected in this recording yet.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final d in detections)
                          _buildCallDropdownRow(context, r, d, speciesById),
                      ],
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCallDropdownRow(
    BuildContext context,
    AudioRecording recording,
    Detection d,
    Map<String, SpeciesProfile> speciesById,
  ) {
    final isUnknown = d.labelStatus == 'unknown_frog' || d.speciesUuid == null;
    final sp = d.speciesUuid != null ? speciesById[d.speciesUuid] : null;
    final statusColor = detectionStatusColor(
      d.labelStatus,
      speciesUuid: d.speciesUuid,
    );
    final statusIcon = detectionStatusIcon(
      d.labelStatus,
      speciesUuid: d.speciesUuid,
    );
    final statusText = detectionStatusLabel(
      d.labelStatus,
      speciesUuid: d.speciesUuid,
    );
    final timeLabel =
        '${(d.startMs / 1000.0).toStringAsFixed(2)}s – ${(d.endMs / 1000.0).toStringAsFixed(2)}s';

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        // Jump to the call in Workspace highlighted, without auto-playing.
        ref.read(activeRecordingUuidProvider.notifier).state =
            recording.recordingUuid;
        ref.read(pendingSelectedDetectionUuidProvider.notifier).state =
            d.detectionUuid;
        ref.read(selectedNavTabProvider.notifier).state = AppNavTab.workspace;
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Icon(statusIcon, size: 17, color: statusColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: isUnknown
                          ? 'UNKNOWN_FROG'
                          : (sp?.commonName ?? 'Known Frog'),
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!isUnknown && sp != null)
                      TextSpan(
                        text: ' (${sp.scientificName})',
                        style: TextStyle(
                          color: statusColor.withValues(alpha: 0.85),
                          fontStyle: FontStyle.italic,
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '$timeLabel • $statusText',
              style: TextStyle(
                color: statusColor,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: statusColor.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}
