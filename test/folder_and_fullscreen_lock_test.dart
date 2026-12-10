// ECU = Electronic Control Unit
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecu_logger/screens/home_screen.dart';
import 'package:ecu_logger/services/file_logger_service.dart';
import 'package:ecu_logger/widgets/lock_overlay.dart';
import 'package:ecu_logger/widgets/log_folder_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Error 1: Custom Log Folder Selection & Persistence', () {
    test('normalizeDirectoryPath converts Android SAF tree URIs, raw prefixes, and home paths', () {
      expect(
        FileLoggerService.normalizeDirectoryPath('/tree/primary:Ecu%20Logger/Runs/'),
        equals('/storage/emulated/0/Ecu Logger/Runs'),
      );
      expect(
        FileLoggerService.normalizeDirectoryPath(
          'content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FECU%20Logs',
        ),
        equals('/storage/emulated/0/Documents/ECU Logs'),
      );
      expect(
        FileLoggerService.normalizeDirectoryPath('/storage/home/MyLogs'),
        equals('/storage/emulated/0/Documents/MyLogs'),
      );
      expect(
        FileLoggerService.normalizeDirectoryPath('/storage/raw//storage/emulated/0/Download/Runs/'),
        equals('/storage/emulated/0/Download/Runs'),
      );
      expect(
        FileLoggerService.normalizeDirectoryPath('/storage/emulated/0/CustomLogs///'),
        equals('/storage/emulated/0/CustomLogs'),
      );
    });

    testWidgets('LogFolderDialog auto-shows Grant All Files Access button when chosen folder is blocked',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => ElevatedButton(
              onPressed: () {
                LogFolderDialog.show(context);
              },
              child: const Text('Open Folder Dialog'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Folder Dialog'));
      await tester.pumpAndSettle();

      // Initially hidden before a blocked folder is picked on non-Android host
      expect(find.byKey(const ValueKey('grant_all_files_access_button')), findsNothing);

      // Enter an unwritable / blocked path
      await tester.enterText(
        find.byKey(const ValueKey('log_folder_path_field')),
        'content://com.android.providers.blocked/tree/invalid:dir',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('save_log_folder_button')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // Error message and Grant All Files Access button must auto-show immediately
      expect(find.textContaining('Android blocked direct writes'), findsOneWidget);
      expect(find.byKey(const ValueKey('grant_all_files_access_button')), findsOneWidget);
    });

    testWidgets('LogFolderDialog lets user choose a custom folder and startSession writes there',
        (WidgetTester tester) async {
      final Directory customDir = Directory.systemTemp.createTempSync('ecu_custom_folder_');
      addTearDown(() async {
        await tester.runAsync(() async {
          await FileLoggerService.instance.stopSession();
        });
        if (customDir.existsSync()) {
          customDir.deleteSync(recursive: true);
        }
      });

      String? selectedResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => ElevatedButton(
              onPressed: () async {
                selectedResult = await LogFolderDialog.show(context);
              },
              child: const Text('Open Folder Dialog'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Folder Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Log Storage Folder'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('log_folder_path_field')),
        customDir.path,
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('save_log_folder_button')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      expect(selectedResult, equals(customDir.path));
      expect(FileLoggerService.instance.logDirectoryPath, equals(customDir.path));

      // Subsequent startSession() must use the chosen custom folder (NOT auto-fallback)
      final String? activeDir = await tester.runAsync<String?>(
        () => FileLoggerService.instance.startSession(),
      );
      expect(activeDir, equals(customDir.path));
      expect(FileLoggerService.instance.usedFallbackDirectory, isFalse);
      await tester.runAsync(() => FileLoggerService.instance.stopSession());
    });
  });

  group('Error 2: Full-Screen Immersive Pocket Lock Overlay', () {
    testWidgets('LockOverlay covers the entire phone screen including AppBar and engages immersiveSticky',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080.0, 2400.0);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<MethodCall> systemUiCalls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          systemUiCalls.add(call);
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      // Tap Lock FAB
      await tester.tap(find.byIcon(Icons.lock_outline));
      await tester.pumpAndSettle();

      // 1. LockOverlay must cover the entire viewport from (0,0) to (1080,2400) — ABOVE the AppBar!
      final Rect lockRect = tester.getRect(find.byType(LockOverlay));
      expect(lockRect, equals(const Rect.fromLTWH(0.0, 0.0, 1080.0, 2400.0)));

      // 2. Must engage SystemUiMode.immersiveSticky to hide notification shade & home/nav bars
      final bool engagedImmersiveSticky = systemUiCalls.any(
        (MethodCall c) =>
            c.method == 'SystemChrome.setEnabledSystemUIMode' &&
            c.arguments == 'SystemUiMode.immersiveSticky',
      );
      expect(engagedImmersiveSticky, isTrue);

      // 3. Extract dynamic 4-digit PIN and unlock -> must restore SystemUiMode.edgeToEdge
      final Text challengeText = tester.widget<Text>(find.textContaining('Press "'));
      final RegExpMatch? pinMatch =
          RegExp(r'Press "(\d) (\d) (\d) (\d)"').firstMatch(challengeText.data ?? '');
      expect(pinMatch, isNotNull);

      for (int i = 1; i <= 4; i++) {
        await tester.tap(find.text(pinMatch!.group(i)!));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(find.byType(LockOverlay), findsNothing);
      final bool restoredEdgeToEdge = systemUiCalls.any(
        (MethodCall c) =>
            c.method == 'SystemChrome.setEnabledSystemUIMode' &&
            c.arguments == 'SystemUiMode.edgeToEdge',
      );
      expect(restoredEdgeToEdge, isTrue);

      await tester.pump(const Duration(seconds: 4));
    });
  });
}
