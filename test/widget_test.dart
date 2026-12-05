import 'dart:io';

import 'package:drift/native.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/core/providers/app_providers.dart';
import 'package:froggy_calls/core/storage/app_storage_paths.dart';
import 'package:froggy_calls/data/database/app_database.dart';
import 'package:froggy_calls/main.dart';

void main() {
  late Directory tempDir;
  late AppStoragePaths storage;
  late AppDatabase db;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('froggy_widget_');
    storage = await AppStoragePaths.initialize(overrideRootDir: tempDir);
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('Desktop shell renders status badges and navigates all 5 screens',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStoragePathsProvider.overrideWithValue(storage),
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const FroggyCallsApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump();

    // Verify top status bar badges.
    expect(find.text('Froggy Calls'), findsOneWidget);
    expect(find.text('Mock Engine v0.1'), findsOneWidget);
    expect(find.text('Offline Mode'), findsOneWidget);

    // Default screen is Library & Recordings Dashboard.
    expect(find.text('Library & Recordings Dashboard'), findsOneWidget);

    // Navigate to Analysis Workspace.
    await tester.tap(find.text('Workspace'));
    await tester.pump();
    expect(find.text('Go to Library'), findsOneWidget);

    // Navigate to Species Guide.
    await tester.tap(find.text('Species'));
    await tester.pump();
    expect(find.text('Species Guide & Editable Catalog'), findsOneWidget);

    // Navigate to Settings.
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(find.text('Settings & Engine Configuration'), findsOneWidget);

    // Navigate to Biologist User Guide.
    await tester.tap(find.text('User Guide'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump();
    expect(find.text('In-App Biologist User Guide'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
