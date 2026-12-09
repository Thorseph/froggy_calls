// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'core/providers/app_providers.dart';
import 'core/providers/navigation_providers.dart';
import 'core/storage/app_storage_paths.dart';
import 'data/repositories/species_repository.dart';
import 'features/library/library_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/species_guide/species_guide_screen.dart';
import 'features/user_guide/user_guide_screen.dart';
import 'features/workspace/analysis_workspace_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    MediaKit.ensureInitialized();
  } catch (_) {
    // Allow headless or minimal environments without native libmpv to start.
  }

  final storagePaths = await AppStoragePaths.initialize();
  final container = ProviderContainer(
    overrides: [
      appStoragePathsProvider.overrideWithValue(storagePaths),
    ],
  );

  await seedStarterSpeciesIfEmpty(container.read(speciesRepositoryProvider));

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const FroggyCallsApp(),
    ),
  );
}

/// Seeds starter reference species on first launch when the catalog is empty.
Future<void> seedStarterSpeciesIfEmpty(SpeciesRepository repo) async {
  final existing = await repo.getSpeciesList(includeArchived: true);
  if (existing.isNotEmpty) return;

  await repo.createSpecies(
    commonName: 'Gray Treefrog',
    scientificName: 'Dryophytes versicolor',
    taxonomicFamily: 'Hylidae',
    gbifTaxonKey: 2427545,
    amphibiaWebId: '1076',
    minFreqHz: 1800,
    maxFreqHz: 2600,
    callDescription: 'Short, resonant, bird-like musical trill (0.5–1.5 s).',
    habitatAndRegionNotes:
        'Deciduous forests, wooded wetlands, and vernal pools (Eastern & Central North America).',
    provenanceNotes: 'Froggy Calls v1.0 starter catalog',
  );
  await repo.createSpecies(
    commonName: 'American Bullfrog',
    scientificName: 'Lithobates catesbeianus',
    taxonomicFamily: 'Ranidae',
    gbifTaxonKey: 2427091,
    amphibiaWebId: '5006',
    minFreqHz: 200,
    maxFreqHz: 1400,
    callDescription: 'Deep, resonant low-frequency bellow ("jug-o-rum").',
    habitatAndRegionNotes:
        'Permanent ponds, lakes, marshes, and slow-moving streams.',
    provenanceNotes: 'Froggy Calls v1.0 starter catalog',
  );
  await repo.createSpecies(
    commonName: 'Spring Peeper',
    scientificName: 'Pseudacris crucifer',
    taxonomicFamily: 'Hylidae',
    gbifTaxonKey: 2427646,
    amphibiaWebId: '1022',
    minFreqHz: 2500,
    maxFreqHz: 3500,
    callDescription: 'High, clear ascending peep repeated rapidly in chorus.',
    habitatAndRegionNotes:
        'Woodland marshes, flooded meadows, and temporary spring pools.',
    provenanceNotes: 'Froggy Calls v1.0 starter catalog',
  );
}

/// Top-level destinations matching `docs/developer/04_navigation_diagram.md`.
enum AppDestination {
  library(
    tab: AppNavTab.library,
    label: 'Library',
    icon: Icons.library_music_outlined,
    selectedIcon: Icons.library_music,
  ),
  workspace(
    tab: AppNavTab.workspace,
    label: 'Workspace',
    icon: Icons.graphic_eq_outlined,
    selectedIcon: Icons.graphic_eq,
  ),
  speciesGuide(
    tab: AppNavTab.speciesGuide,
    label: 'Species',
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book,
  ),
  settings(
    tab: AppNavTab.settings,
    label: 'Settings',
    icon: Icons.tune_outlined,
    selectedIcon: Icons.tune,
  ),
  userGuide(
    tab: AppNavTab.userGuide,
    label: 'User Guide',
    icon: Icons.help_outline,
    selectedIcon: Icons.help,
  );

  const AppDestination({
    required this.tab,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final AppNavTab tab;
  final String label;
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

class DesktopShellScreen extends ConsumerWidget {
  const DesktopShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(selectedNavTabProvider);
    final settings = ref.watch(engineSettingsProvider);
    final selectedIndex = AppDestination.values.indexWhere(
      (d) => d.tab == activeTab,
    );
    final colorScheme = Theme.of(context).colorScheme;

    final engineLabel = settings.engineKind == AnalysisEngineKind.mock
        ? 'Mock Engine v0.1'
        : 'Local HTTP Adapter';
    final connectivityLabel =
        settings.onlineMode ? 'Online Scaffold' : 'Offline Mode';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF14532D),
        foregroundColor: Colors.white,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/icons/froggy_icon.png',
                width: 26,
                height: 26,
                filterQuality: FilterQuality.high,
              ),
              const SizedBox(width: 10),
              const Text(
                'Froggy Calls',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
              const SizedBox(width: 8),
              const Text(
                'v1.0.0',
                style: TextStyle(fontSize: 12, color: Color(0xFFBBF7D0)),
              ),
            ],
          ),
        ),
        actions: [
          _StatusChip(
            icon: Icons.memory,
            label: engineLabel,
          ),
          const SizedBox(width: 8),
          _StatusChip(
            icon: settings.onlineMode ? Icons.cloud_queue : Icons.cloud_off,
            label: connectivityLabel,
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
            onDestinationSelected: (index) {
              ref.read(selectedNavTabProvider.notifier).state =
                  AppDestination.values[index].tab;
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
            child: switch (activeTab) {
              AppNavTab.library => const LibraryScreen(),
              AppNavTab.workspace => const AnalysisWorkspaceScreen(),
              AppNavTab.speciesGuide => const SpeciesGuideScreen(),
              AppNavTab.settings => const SettingsScreen(),
              AppNavTab.userGuide => const UserGuideScreen(),
            },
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
