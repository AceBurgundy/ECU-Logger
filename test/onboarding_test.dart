import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:ecu_logger/screens/onboarding_screen.dart';
import 'package:ecu_logger/services/onboarding_service.dart';

void main() {
  group('Item 4: First-Time User Onboarding Carousel Tests', () {
    setUp(() {
      OnboardingService.instance.resetForTesting();
    });

    testWidgets('Onboarding carousel renders 3 slides, unDraw SVGs, and metadata statement',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: OnboardingScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Slide 1 checks
      expect(find.text('Motorcycle CAN & OBD-II'), findsOneWidget);
      expect(find.byType(SvgPicture), findsWidgets);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_next_button')), findsOneWidget);

      // Navigate to Slide 2
      await tester.tap(find.byKey(const ValueKey('onboarding_next_button')));
      await tester.pumpAndSettle();

      // Slide 2 checks: Must clearly state motorcycle metadata for AI agents or research
      expect(find.text('AI Agents & Research'), findsOneWidget);
      expect(
        find.textContaining('gathering motorcycle metadata for AI agents or research'),
        findsOneWidget,
      );

      // Navigate to Slide 3
      await tester.tap(find.byKey(const ValueKey('onboarding_next_button')));
      await tester.pumpAndSettle();

      // Slide 3 checks
      expect(find.text('Personalized Dashboard'), findsOneWidget);
      // Final slide must have "Start App" button
      expect(find.text('Start App'), findsOneWidget);
      expect(find.byKey(const ValueKey('start_app_button')), findsOneWidget);
      // Skip button is hidden on last slide
      expect(find.text('Skip'), findsNothing);

      // Tap "Start App"
      await tester.tap(find.byKey(const ValueKey('start_app_button')));
      await tester.pumpAndSettle();

      // Verify that onboarding is marked completed
      expect(OnboardingService.instance.hasCompletedOnboarding, isTrue);
    });

    testWidgets('Skip button on early slide completes onboarding', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: OnboardingScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Skip'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(OnboardingService.instance.hasCompletedOnboarding, isTrue);
    });
  });
}
