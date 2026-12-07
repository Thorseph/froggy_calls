import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';

/// Screen 4: Settings, Engine Configuration, Workspace Backup, & Logs
/// (`FR-08`, `FR-09`, `FR-10`, `FR-13`, `FR-16`).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _endpointController;
  String? _healthStatusMessage;
  bool _isTesting = false;
  bool _isBackingUp = false;
  String? _backupMessage;

  @override
  void initState() {
    super.initState();
    _endpointController = TextEditingController(
      text: ref.read(engineSettingsProvider).httpEndpoint,
    );
  }

  @override
  void dispose() {
    _endpointController.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _healthStatusMessage = null;
    });
    try {
      await ref
          .read(engineSettingsProvider.notifier)
          .setHttpEndpoint(_endpointController.text);
      final health = await ref.read(audioAnalysisPortProvider).checkHealth();
      if (!mounted) return;
      setState(() {
        _isTesting = false;
        _healthStatusMessage =
            'Connected: ${health.engineName} v${health.engineVersion} '
            '(contract ${health.contractVersion})';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTesting = false;
        _healthStatusMessage = 'Connection check failed: $e';
      });
    }
  }

  Future<void> _backupWorkspace() async {
    final destPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Full Workspace Backup (.zip)',
      fileName: 'froggy_calls_workspace_backup.zip',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (destPath == null) return;

    setState(() {
      _isBackingUp = true;
      _backupMessage = null;
    });

    try {
      final db = ref.read(appDatabaseProvider);
      await ref
          .read(mediaStoreProvider)
          .exportWorkspaceBackupZip(File(destPath), db);
      if (!mounted) return;
      setState(() {
        _isBackingUp = false;
        _backupMessage = 'Workspace backup saved to $destPath';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBackingUp = false;
        _backupMessage = 'Backup failed: $e';
      });
    }
  }

  Future<void> _openLogsFolder() async {
    final logsDir = ref.read(appStoragePathsProvider).logsDir;
    await logsDir.create(recursive: true);
    if (Platform.isWindows) {
      await Process.run('explorer.exe', [logsDir.path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [logsDir.path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [logsDir.path]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(engineSettingsProvider);
    final storagePaths = ref.watch(appStoragePathsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Settings & Engine Configuration',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            _sectionCard(
              context,
              title: 'Connectivity Mode (Phase 3 Scaffold)',
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.onlineMode,
                onChanged: (v) =>
                    ref.read(engineSettingsProvider.notifier).setOnlineMode(v),
                title: Text(
                  settings.onlineMode
                      ? 'Online / Community Mode (Preview Scaffold — v1.5)'
                      : 'Offline Mode (Active — 100% Local)',
                ),
                subtitle: const Text(
                  'v1.0 runs strictly offline. Cloud sync and shared community '
                  'Species Packs activate in Phase 3 (v1.5).',
                ),
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              context,
              title: 'Audio-Matching Engine (AudioAnalysisPort v1.0)',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<AnalysisEngineKind>(
                    segments: const [
                      ButtonSegment(
                        value: AnalysisEngineKind.mock,
                        label: Text('Mock Frog Matcher (Built-In)'),
                        icon: Icon(Icons.memory),
                      ),
                      ButtonSegment(
                        value: AnalysisEngineKind.localHttp,
                        label: Text('Local HTTP Adapter'),
                        icon: Icon(Icons.http),
                      ),
                    ],
                    selected: {settings.engineKind},
                    onSelectionChanged: (s) => ref
                        .read(engineSettingsProvider.notifier)
                        .setEngineKind(s.first),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _endpointController,
                          decoration: const InputDecoration(
                            labelText: 'Local HTTP Sidecar URL',
                            hintText: 'http://127.0.0.1:8765',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: _isTesting ? null : _testConnection,
                        icon: const Icon(Icons.wifi_tethering),
                        label:
                            Text(_isTesting ? 'Testing...' : 'Test Connection'),
                      ),
                    ],
                  ),
                  if (_healthStatusMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _healthStatusMessage!,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        'Minimum Detection Confidence: '
                        '${(settings.minConfidence * 100).round()}%',
                      ),
                      Expanded(
                        child: Slider(
                          value: settings.minConfidence,
                          min: 0.10,
                          max: 0.95,
                          divisions: 17,
                          onChanged: (v) => ref
                              .read(engineSettingsProvider.notifier)
                              .setMinConfidence(v),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              context,
              title: 'Local Workspace Storage, Backups & Diagnostic Logs',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Root Directory: ${storagePaths.rootDir.path}'),
                  Text('SQLite Database: ${storagePaths.databaseFile.path}'),
                  Text('Managed Media: ${storagePaths.mediaDir.path}'),
                  Text('Rotating Logs: ${storagePaths.logsDir.path}'),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _isBackingUp ? null : _backupWorkspace,
                        icon: const Icon(Icons.archive_outlined),
                        label: Text(
                          _isBackingUp
                              ? 'Creating Backup...'
                              : 'Backup Workspace (.zip)',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openLogsFolder,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Open Logs Folder'),
                      ),
                    ],
                  ),
                  if (_backupMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _backupMessage!,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    return SizedBox(
      width: double.infinity,
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
