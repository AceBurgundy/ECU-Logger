import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecu_logger/screens/home_screen.dart';
import 'package:ecu_logger/screens/about_screen.dart';
import 'package:ecu_logger/services/dashboard_layout_service.dart';

void main() {
  group('Item 5: Info Icon & About Page Tests', () {
    setUp(() async {
      final DashboardLayoutService service = DashboardLayoutService.instance;
      service.resetForTesting();
      await service.initialize();
    });

    testWidgets('Superscript info icon exists next to title and opens About page',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080.0, 2400.0);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Verify ECU Logger title is present
      expect(find.text('ECU Logger'), findsOneWidget);

      // Verify superscript info icon is present
      expect(find.byKey(const ValueKey('about_info_button')), findsOneWidget);
      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);

      // Tap the info icon
      await tester.tap(find.byKey(const ValueKey('about_info_button')));
      await tester.pumpAndSettle();

      // AboutScreen is now displayed
      expect(find.byType(AboutScreen), findsOneWidget);
      expect(find.text('About ECU Logger'), findsOneWidget);
      expect(find.text('v1.0.3'), findsOneWidget);

      // Verify README-derived user-friendly sections exist
      expect(find.text('Overview & Mission'), findsOneWidget);
      expect(find.text('Modular Cockpit & Customization'), findsOneWidget);
      expect(find.text('Road & Pocket Protection'), findsOneWidget);
      expect(find.text('Dataset Ingestion for AI & Research'), findsOneWidget);
      expect(find.text('Quick Start Guide'), findsOneWidget);
      expect(find.text('Project Information'), findsOneWidget);

      // Verify back button closes About page
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(AboutScreen), findsNothing);
      expect(find.text('ECU Logger'), findsOneWidget);
    });
  });
}
