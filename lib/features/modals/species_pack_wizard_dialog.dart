import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../data/repositories/species_repository.dart';
import '../../data/species_pack/species_pack_models.dart';

/// Modal E: Species Pack Import/Export Wizard (`FR-15`, `UC-08`).
class SpeciesPackWizardDialog extends ConsumerStatefulWidget {
  const SpeciesPackWizardDialog({super.key});

  @override
  ConsumerState<SpeciesPackWizardDialog> createState() =>
      _SpeciesPackWizardDialogState();
}

class _SpeciesPackWizardDialogState
    extends ConsumerState<SpeciesPackWizardDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Import state
  SpeciesPackImportPreview? _preview;
  SpeciesMergeStrategy _strategy = SpeciesMergeStrategy.skipExisting;
  ArchivedSpeciesHandling _archivedHandling =
      ArchivedSpeciesHandling.keepArchived;
  bool _isBusy = false;
  String? _statusMessage;

  // Export state
  final _packNameController =
      TextEditingController(text: 'Regional Frog Catalog');
  final _authorController = TextEditingController(text: 'Field Researcher');
  final _regionController = TextEditingController(text: 'US-TX');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _packNameController.dispose();
    _authorController.dispose();
    _regionController.dispose();
    super.dispose();
  }

  Future<void> _pickAndPreviewPack() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip', 'csv'],
    );
    final path = res?.files.single.path;
    if (path == null) return;

    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _preview = null;
    });

    try {
      final preview =
          await ref.read(speciesPackServiceProvider).previewFile(File(path));
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _isBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = 'Could not read Species Pack: $e';
      });
    }
  }

  Future<void> _confirmImport() async {
    final preview = _preview;
    if (preview == null) return;

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final result = await ref.read(speciesPackServiceProvider).commitImport(
            preview: preview,
            strategy: _strategy,
            archivedHandling: _archivedHandling,
          );
      if (!mounted) return;
      Navigator.of(context).pop(
        'Imported ${result.insertedCount} new, '
        '${result.updatedCount} updated, ${result.skippedCount} skipped.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = 'Import failed: $e';
      });
    }
  }

  Future<void> _exportPack() async {
    final destPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export .frogpack.zip Species Pack',
      fileName: 'regional_frogs.frogpack.zip',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (destPath == null) return;

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final species =
          await ref.read(speciesRepositoryProvider).getSpeciesList();
      final regions = _regionController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      await ref.read(speciesPackServiceProvider).exportFrogPackZip(
            destinationFile: File(destPath),
            species: species,
            packName: _packNameController.text.trim(),
            author: _authorController.text.trim(),
            regionCodes: regions,
          );
      if (!mounted) return;
      Navigator.of(context).pop(
        'Exported ${species.length} species to $destPath',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = 'Export failed: $e';
      });
    }
  }

  Future<void> _downloadCsvTemplate() async {
    final destPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Blank Species CSV Template',
      fileName: 'species_template.csv',
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (destPath == null) return;

    try {
      final csvContent =
          await rootBundle.loadString('assets/templates/species_template.csv');
      await File(destPath).writeAsString(csvContent, flush: true);
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Saved template to $destPath';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Could not save template: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.inventory_2_outlined),
          SizedBox(width: 8),
          Text('Species Pack Import / Export Wizard'),
        ],
      ),
      content: SizedBox(
        width: 580,
        height: 410,
        child: Column(
          children: [
            TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'Import Pack / CSV'),
                Tab(text: 'Export .frogpack.zip'),
                Tab(text: 'CSV Template'),
              ],
            ),
            const SizedBox(height: 12),
            if (_statusMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildImportTab(),
                  _buildExportTab(),
                  _buildTemplateTab(),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildImportTab() {
    final preview = _preview;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilledButton.icon(
            onPressed: _isBusy ? null : _pickAndPreviewPack,
            icon: const Icon(Icons.folder_open),
            label: const Text('Choose .frogpack.zip or species.csv'),
          ),
          const SizedBox(height: 12),
          if (_isBusy) const LinearProgressIndicator(),
          if (preview != null) ...[
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preview.manifest.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(preview.summaryLine),
                    if (preview.warnings.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      for (final w in preview.warnings.take(5))
                        Text(
                          '⚠ $w',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB45309),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<SpeciesMergeStrategy>(
              initialValue: _strategy,
              decoration: const InputDecoration(
                labelText: 'Conflict Resolution Rule',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final s in SpeciesMergeStrategy.values)
                  DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _strategy = v);
              },
            ),
            if (preview.archivedMatchCount > 0) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _archivedHandling == ArchivedSpeciesHandling.unarchive,
                onChanged: (v) => setState(() {
                  _archivedHandling = v
                      ? ArchivedSpeciesHandling.unarchive
                      : ArchivedSpeciesHandling.keepArchived;
                }),
                title: Text(
                  'Un-archive ${preview.archivedMatchCount} matching archived species',
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _isBusy ? null : _confirmImport,
              icon: const Icon(Icons.check),
              label: const Text('Confirm Import'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExportTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Bundle your active local frog profiles, photos, and exemplar audio '
            'into a portable .frogpack.zip archive.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _packNameController,
            decoration: const InputDecoration(
              labelText: 'Pack Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _authorController,
            decoration: const InputDecoration(
              labelText: 'Author / Lab Group',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regionController,
            decoration: const InputDecoration(
              labelText: 'Region Codes (comma-separated)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _isBusy ? null : _exportPack,
            icon: const Icon(Icons.archive),
            label: const Text('Export .frogpack.zip'),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Prepare frog catalogs in Excel, LibreOffice, or R using our '
          'standardized CSV template, then import it under "Import Pack / CSV".',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _isBusy ? null : _downloadCsvTemplate,
          icon: const Icon(Icons.download),
          label:
              const Text('Download Blank CSV Template (species_template.csv)'),
        ),
      ],
    );
  }
}
