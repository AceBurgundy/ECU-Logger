import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecu_logger/models/dashboard_layout.dart';
import 'package:ecu_logger/widgets/font_size_dialog.dart';
import 'package:ecu_logger/widgets/metric_card.dart';

void main() {
  group('Item 1: Card Settings Dialog & Alignment Controls Tests', () {
    test('CardConfig serialization and deserialization supports text alignments', () {
      const CardConfig config = CardConfig(
        metricId: 'rpm',
        colSpan: 3,
        rowSpan: 2,
        titleFontSize: 12.0,
        valueFontSize: 34.0,
        unitFontSize: 11.0,
        titleAlignment: TextAlign.center,
        valueAlignment: TextAlign.right,
        unitAlignment: TextAlign.center,
      );

      final Map<String, dynamic> json = config.toJson();
      expect(json['title_alignment'], equals('center'));
      expect(json['value_alignment'], equals('right'));
      expect(json['unit_alignment'], equals('center'));

      final CardConfig parsed = CardConfig.fromJson(json);
      expect(parsed.titleAlignment, equals(TextAlign.center));
      expect(parsed.valueAlignment, equals(TextAlign.right));
      expect(parsed.unitAlignment, equals(TextAlign.center));
    });

    testWidgets('CardSettingsDialog displays "Card Settings" and 3 sets of Left, Center, Right buttons',
        (WidgetTester tester) async {
      CardSettingsResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return ElevatedButton(
                onPressed: () async {
                  result = await CardSettingsDialog.show(
                    context: context,
                    cardTitle: 'Engine Speed',
                    currentTitleSize: 10.5,
                    currentValueSize: 28.0,
                    currentUnitSize: 9.5,
                    currentTitleAlignment: TextAlign.left,
                    currentValueAlignment: TextAlign.left,
                    currentUnitAlignment: TextAlign.left,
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

      // Check Dialog Title
      expect(find.text('Card Settings'), findsOneWidget);
      expect(find.text('Font Sizes: Engine Speed'), findsOneWidget);

      // Check that 3 Left, 3 Center, 3 Right buttons are present
      expect(find.text('Left'), findsNWidgets(3));
      expect(find.text('Center'), findsNWidgets(3));
      expect(find.text('Right'), findsNWidgets(3));

      // Tap Center on the first alignment selector (Title)
      await tester.tap(find.text('Center').at(0));
      await tester.pumpAndSettle();

      // Tap Right on the second alignment selector (Value)
      await tester.tap(find.text('Right').at(1));
      await tester.pumpAndSettle();

      // Tap Apply
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.titleAlignment, equals(TextAlign.center));
      expect(result!.valueAlignment, equals(TextAlign.right));
      expect(result!.unitAlignment, equals(TextAlign.left));
    });

    testWidgets('Reset Default resets font sizes and alignments to Left',
        (WidgetTester tester) async {
      CardSettingsResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return ElevatedButton(
                onPressed: () async {
                  result = await CardSettingsDialog.show(
                    context: context,
                    cardTitle: 'Coolant Temp',
                    currentTitleSize: 40.0,
                    currentValueSize: 50.0,
                    currentUnitSize: 30.0,
                    currentTitleAlignment: TextAlign.right,
                    currentValueAlignment: TextAlign.center,
                    currentUnitAlignment: TextAlign.right,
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

      await tester.tap(find.text('Reset Default'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.titleSize, equals(10.5));
      expect(result!.valueSize, equals(28.0));
      expect(result!.unitSize, equals(9.5));
      expect(result!.titleAlignment, equals(TextAlign.left));
      expect(result!.valueAlignment, equals(TextAlign.left));
      expect(result!.unitAlignment, equals(TextAlign.left));
    });

    testWidgets('MetricCard correctly aligns title and value when alignment is set',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MetricCard(
              label: 'Battery Voltage',
              value: '14.2',
              unit: 'V',
              titleAlignment: TextAlign.center,
              valueAlignment: TextAlign.right,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Text titleText = tester.widget<Text>(find.text('BATTERY VOLTAGE'));
      expect(titleText.textAlign, equals(TextAlign.center));

      final Text valueText = tester.widget<Text>(find.text('14.2'));
      expect(valueText.textAlign, equals(TextAlign.right));
    });
  });
}
