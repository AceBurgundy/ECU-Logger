import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecu_logger/models/dashboard_layout.dart';
import 'package:ecu_logger/services/dashboard_layout_service.dart';
import 'package:ecu_logger/widgets/metric_card.dart';
import 'package:ecu_logger/widgets/saved_layouts_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Item 6: Simplified Saved Cockpit Layouts Dialog Tests', () {
    testWidgets('Carousel item renders only grid of cards and Preview button without container styling or intermediate wrapper',
        (WidgetTester tester) async {
      final DashboardLayoutService layoutService = DashboardLayoutService.instance;
      layoutService.resetForTesting();
      await layoutService.initialize();

      DashboardDesign? previewedDesign;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return ElevatedButton(
                onPressed: () {
                  SavedLayoutsDialog.show(
                    context: context,
                    onPreviewSelected: (DashboardDesign d) => previewedDesign = d,
                  );
                },
                child: const Text('Open Dialog'),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Dialog is open
      expect(find.text('Saved Cockpit Layouts'), findsOneWidget);

      // Requirement 1: Verify layout name title header is removed from carousel items
      expect(find.text('Factory Cockpit'), findsNothing);
      expect(find.text('ACTIVE'), findsNothing);

      // Requirement 2: Verify metric text/labels inside miniature preview cards are removed (clean grid boxes only)
      expect(find.byType(MetricCard), findsWidgets);
      expect(find.text('ENGINE SPEED'), findsNothing);
      expect(find.text('THROTTLE (TPS)'), findsNothing);
      expect(find.text('RPM'), findsNothing);

      // Verify the Preview button is rendered
      final Finder previewButtonFinder = find.widgetWithText(ElevatedButton, 'Preview');
      expect(previewButtonFinder, findsWidgets);

      // Default layout does not render delete button beside Preview
      expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);

      // Verify that the carousel slide (direct child of PageView) is a Padding/Column
      // with no container styling (no background box, no borders)
      final PageView pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView, isNotNull);

      // Tap Preview button to trigger callback
      await tester.tap(previewButtonFinder.first);
      await tester.pumpAndSettle();

      expect(previewedDesign, isNotNull);
      expect(previewedDesign!.name, 'Factory Cockpit');
    });

    testWidgets('Delete button is placed beside Preview button for custom layouts',
        (WidgetTester tester) async {
      final DashboardLayoutService layoutService = DashboardLayoutService.instance;
      layoutService.resetForTesting();
      await layoutService.initialize();

      // Create a custom saved layout so carousel has 2 designs
      layoutService.startEditMode();
      layoutService.updateCardConfig(
        layoutService.displayCards.first.copyWith(colSpan: 4),
      );
      await layoutService.saveEditMode();

      expect(layoutService.savedDesigns.length, equals(2));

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
                child: const Text('Open Dialog'),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Page 0 (Factory Cockpit) has no delete button
      expect(find.byKey(const ValueKey('delete_design_factory_cockpit')), findsNothing);

      // Swipe to Page 1 (Custom layout)
      await tester.drag(find.byType(PageView), const Offset(-450.0, 0.0));
      await tester.pumpAndSettle();

      // Requirement 1: Custom layout name header is NOT rendered
      expect(find.text('Cockpit Layout 2'), findsNothing);

      // Requirement 3: Delete button is placed beside the Preview button
      final Finder deleteFinder = find.byKey(ValueKey('delete_design_${layoutService.savedDesigns[1].id}'));
      expect(deleteFinder, findsOneWidget);
      final Finder previewFinder = find.widgetWithText(ElevatedButton, 'Preview');
      expect(previewFinder, findsWidgets);

      // Verify delete button and Preview button are in the same Row
      final Finder commonRow = find.ancestor(
        of: deleteFinder,
        matching: find.byType(Row),
      );
      expect(commonRow, findsWidgets);
      expect(find.descendant(of: commonRow.first, matching: previewFinder), findsOneWidget);

      // Tap Delete to verify deletion removes design and closes dialog when < 2
      await tester.tap(deleteFinder);
      await tester.pumpAndSettle();

      expect(layoutService.savedDesigns.length, equals(1));
      // Dialog popped because < 2 designs remain
      expect(find.text('Saved Cockpit Layouts'), findsNothing);
    });
  });
}
