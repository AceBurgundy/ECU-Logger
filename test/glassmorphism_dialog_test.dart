import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecu_logger/widgets/glass_dialog.dart';
import 'package:ecu_logger/widgets/font_size_dialog.dart';
import 'package:ecu_logger/widgets/bluetooth_dialog.dart';
import 'package:ecu_logger/widgets/saved_layouts_dialog.dart';
import 'package:ecu_logger/services/dashboard_layout_service.dart';

void main() {
  group('Item 2: Glassmorphism Dialog Backdrops Tests', () {
    setUp(() async {
      final DashboardLayoutService service = DashboardLayoutService.instance;
      service.resetForTesting();
      await service.initialize();
    });

    testWidgets('showGlassDialog creates BackdropFilter with blur', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return ElevatedButton(
                onPressed: () {
                  showGlassDialog<void>(
                    context: context,
                    builder: (BuildContext dialogContext) => const AlertDialog(
                      title: Text('Test Dialog'),
                    ),
                  );
                },
                child: const Text('Open Glass Dialog'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Glass Dialog'));
      await tester.pumpAndSettle();

      expect(find.byType(BackdropFilter), findsOneWidget);
      final BackdropFilter backdrop = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      final ImageFilter? filter = backdrop.filter;
      expect(filter, isNotNull);
    });

    testWidgets('CardSettingsDialog renders with BackdropFilter backdrop', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return ElevatedButton(
                onPressed: () {
                  CardSettingsDialog.show(
                    context: context,
                    cardTitle: 'RPM',
                    currentTitleSize: 10.5,
                    currentValueSize: 28.0,
                    currentUnitSize: 9.5,
                  );
                },
                child: const Text('Open Settings'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Card Settings'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('SavedLayoutsDialog renders with BackdropFilter backdrop', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return ElevatedButton(
                onPressed: () {
                  SavedLayoutsDialog.show(
                    context: context,
                    onPreviewSelected: (_) {},
                  );
                },
                child: const Text('Open Saved Layouts'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Saved Layouts'));
      await tester.pumpAndSettle();

      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('BluetoothDialog renders with BackdropFilter backdrop', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return ElevatedButton(
                onPressed: () {
                  BluetoothDialog.show(context);
                },
                child: const Text('Open Bluetooth'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Bluetooth'));
      await tester.pumpAndSettle();

      expect(find.byType(BackdropFilter), findsOneWidget);
    });
  });
}
