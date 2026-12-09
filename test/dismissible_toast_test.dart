import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecu_logger/widgets/toast_overlay.dart';

void main() {
  group('Item 3: Dismissible Toast Messages Tests', () {
    testWidgets('Toast is dismissed early when tapped by user', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) {
                return ElevatedButton(
                  onPressed: () {
                    ToastService.show(
                      context,
                      'Test dismissible message',
                      duration: const Duration(seconds: 10),
                    );
                  },
                  child: const Text('Show Toast'),
                );
              },
            ),
          ),
        ),
      );

      // Tap to show toast
      await tester.tap(find.text('Show Toast'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Test dismissible message'), findsOneWidget);

      // Tap on the toast message early to dismiss it
      await tester.tap(find.text('Test dismissible message'));
      await tester.pump();
      // Pump past dismiss animation (250ms)
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // Toast must now be gone, well before the 10-second duration!
      expect(find.text('Test dismissible message'), findsNothing);
    });

    testWidgets('Toast auto-dismisses after duration when not tapped', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) {
                return ElevatedButton(
                  onPressed: () {
                    ToastService.show(
                      context,
                      'Auto dismiss message',
                      duration: const Duration(seconds: 1),
                    );
                  },
                  child: const Text('Show Toast'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Toast'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Auto dismiss message'), findsOneWidget);

      // Wait 1.5 seconds without tapping
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();

      expect(find.text('Auto dismiss message'), findsNothing);
    });
  });
}
