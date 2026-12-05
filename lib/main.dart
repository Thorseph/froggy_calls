// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  runApp(const ProviderScope(child: FroggyCallsApp()));
}

/// Top-level destinations matching docs/developer/04_navigation_diagram.md.
enum AppDestination {
  library(
    label: 'Library',
    title: 'Library & Recordings Dashboard',
    srsTags: 'FR-01, FR-02, FR-10, FR-11',
    summary:
        'Drag-and-drop WAV, MP3, FLAC, or OGG recordings (up to 512 MB per file), '
        'filter by verification status, and launch batch exports.',
    icon: Icons.library_music_outlined,
    selectedIcon: Icons.library_music,
  ),
  workspace(
    label: 'Workspace',
    title: 'Analysis Workspace',
    srsTags: 'FR-03, FR-04, FR-05, FR-07',
    summary:
        'Interactive 60 FPS waveform & spectrogram timeline with Known (Green) '
        'and Unknown (Amber) frog call highlights and Segment Jump List.',
    icon: Icons.graphic_eq_outlined,
    selectedIcon: Icons.graphic_eq,
  ),
  speciesGuide(
    label: 'Species',
    title: 'Species Guide & Editable Catalog',
    srsTags: 'FR-06, FR-14, FR-15',
    summary:
        'BirdNET-style frog reference profiles, manual Species Profile Editor '
        '(Modal D), and .frogpack.zip / CSV Species Pack Wizard (Modal E).',
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book,
  ),
  settings(
    label: 'Settings',
    title: 'Settings & Engine Configuration',
    srsTags: 'FR-08, FR-09, FR-13, FR-16',
    summary:
        'AudioAnalysisPort engine selector (Mock / Local HTTP), Offline/Online '
        'toggle scaffold, Workspace .zip Backup, and Open Logs Folder.',
    icon: Icons.tune_outlined,
    selectedIcon: Icons.tune,
  ),
  userGuide(
    label: 'User Guide',
    title: 'In-App Biologist User Guide',
    srsTags: 'FR-12',
    summary:
        'Offline jargon-free guides including the Audacity >512 MB splitting '
        'tutorial, Species Pack preparation, and CSV/R export tips.',
    icon: Icons.help_outline,
    selectedIcon: Icons.help,
  );

  const AppDestination({
    required this.label,
    required this.title,
    required this.srsTags,
    required this.summary,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final String title;
  final String srsTags;
  final String summary;
  final IconData icon;
  final IconData selectedIcon;
}

class FroggyCallsApp extends StatelessWidget {
  const FroggyCallsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Froggy Calls',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF14532D),
          brightness: Brightness.light,
        ),
      ),
      home: const DesktopShellScreen(),
    );
  }
}

class DesktopShellScreen extends StatefulWidget {
  const DesktopShellScreen({super.key});

  @override
  State<DesktopShellScreen> createState() => _DesktopShellScreenState();
}

class _DesktopShellScreenState extends State<DesktopShellScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final destination = AppDestination.values[_selectedIndex];
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF14532D),
        foregroundColor: Colors.white,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.waves, size: 22),
              SizedBox(width: 10),
              Text(
                'Froggy Calls',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
              SizedBox(width: 8),
              Text(
                'v0.1.0 Shell',
                style: TextStyle(fontSize: 12, color: Color(0xFFBBF7D0)),
              ),
            ],
          ),
        ),
        actions: const [
          _StatusChip(
            icon: Icons.memory,
            label: 'Mock Engine v0.1',
          ),
          SizedBox(width: 8),
          _StatusChip(
            icon: Icons.cloud_off,
            label: 'Offline Mode',
          ),
          SizedBox(width: 16),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            labelType: NavigationRailLabelType.all,
            backgroundColor: colorScheme.surfaceContainerLow,
            destinations: [
              for (final item in AppDestination.values)
                NavigationRailDestination(
                  icon: Icon(item.icon),
                  selectedIcon: Icon(item.selectedIcon),
                  label: Text(item.label),
                ),
            ],
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(
            child: _ShellPlaceholderView(destination: destination),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF166534),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF4ADE80).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFFBBF7D0)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShellPlaceholderView extends StatelessWidget {
  const _ShellPlaceholderView({required this.destination});

  final AppDestination destination;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          elevation: 0,
          color: colorScheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                      child: Icon(destination.selectedIcon),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            destination.title,
                            style: textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'SRS: ${destination.srsTags}',
                            style: textTheme.labelMedium?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  destination.summary,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Phase 1 (v0.1.0) starter shell — ready for Phase 2 implementation.',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
