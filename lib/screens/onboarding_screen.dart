// ECU = Electronic Control Unit
// OBD = On-Board Diagnostics
// BLE = Bluetooth Low Energy
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../theme/github_theme.dart';
import '../services/onboarding_service.dart';
import 'home_screen.dart';

/// Presentation model representing a single onboarding slide.
class OnboardingSlide {
  final String svgAsset;
  final String tag;
  final String title;
  final String description;

  const OnboardingSlide({
    required this.svgAsset,
    required this.tag,
    required this.title,
    required this.description,
  });
}

/// Onboarding carousel screen presented to first-time users.
class OnboardingScreen extends StatefulWidget {
  /// Optional destination screen after completing onboarding. Defaults to [HomeScreen].
  final Widget nextScreen;

  /// Creates an [OnboardingScreen] widget.
  const OnboardingScreen({
    super.key,
    this.nextScreen = const HomeScreen(),
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const List<OnboardingSlide> _slides = [
    OnboardingSlide(
      svgAsset: 'assets/illustrations/undraw_motorcycle_metadata.svg',
      tag: 'REAL-TIME TELEMETRY',
      title: 'Motorcycle CAN & OBD-II',
      description:
          'Connect to your motorcycle\'s Electronic Control Unit (ECU) via Bluetooth Low Energy to stream high-frequency engine sensor parameters.',
    ),
    OnboardingSlide(
      svgAsset: 'assets/illustrations/undraw_ai_agent_research.svg',
      tag: 'DATASET GENERATION',
      title: 'AI Agents & Research',
      description:
          'The app is designed for gathering motorcycle metadata for AI agents or research, capturing precision-synchronized sensor logs for training autonomous agents and analytics.',
    ),
    OnboardingSlide(
      svgAsset: 'assets/illustrations/undraw_cockpit_analytics.svg',
      tag: 'MODULAR COCKPIT',
      title: 'Personalized Dashboard',
      description:
          'Freely customize card dimensions, font sizes, and text alignments with responsive multi-column layouts and zero cloud dependence.',
    ),
  ];

  Future<void> _handleFinishOnboarding() async {
    await OnboardingService.instance.completeOnboarding();
    if (mounted) {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          pageBuilder: (BuildContext context, _, __) => widget.nextScreen,
          transitionsBuilder: (BuildContext context, Animation<double> animation, _, Widget child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
      );
    }
  }

  void _handleNext() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _handleFinishOnboarding();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isLastPage = _currentPage == _slides.length - 1;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: GitHubTheme.canvasDefault,
        body: SafeArea(
          child: Column(
            children: [
              // Header bar: Tag / Skip button
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'ECU Logger',
                      style: const TextStyle(
                        fontFamily: GitHubTheme.fontCanela,
                        fontSize: 18.0,
                        fontWeight: FontWeight.w700,
                        color: GitHubTheme.fgDefault,
                      ),
                    ),
                    if (!isLastPage)
                      TextButton(
                        onPressed: _handleFinishOnboarding,
                        style: TextButton.styleFrom(
                          foregroundColor: GitHubTheme.fgSubtle,
                        ),
                        child: const Text(
                          'Skip',
                          style: TextStyle(
                            fontFamily: GitHubTheme.fontGoogleSans,
                            fontWeight: FontWeight.w600,
                            fontSize: 14.0,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 48.0, height: 36.0),
                  ],
                ),
              ),

              // PageView Slides Carousel
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (int page) {
                    setState(() => _currentPage = page);
                  },
                  itemBuilder: (BuildContext context, int index) {
                    final OnboardingSlide slide = _slides[index];
                    return LayoutBuilder(
                      builder: (BuildContext ctx, BoxConstraints constraints) {
                        final double maxSvgHeight =
                            math.min(220.0, math.max(100.0, constraints.maxHeight * 0.40));
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: constraints.maxHeight),
                            child: IntrinsicHeight(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    // unDraw SVG Illustration
                                    SizedBox(
                                      height: maxSvgHeight,
                                      child: SvgPicture.asset(
                                        slide.svgAsset,
                                        fit: BoxFit.contain,
                                        placeholderBuilder: (BuildContext context) => const Center(
                                          child: CircularProgressIndicator(color: Color(0xFFCCFF00)),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 20.0),

                                    // Pill badge tag
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10.0, vertical: 4.0),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFCCFF00).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12.0),
                                        border:
                                            Border.all(color: const Color(0xFFCCFF00), width: 1.0),
                                      ),
                                      child: Text(
                                        slide.tag,
                                        style: const TextStyle(
                                          fontFamily: GitHubTheme.fontGoogleSansCode,
                                          fontSize: 11.0,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFCCFF00),
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14.0),

                                    // Slide Title in Canela
                                    Text(
                                      slide.title,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontFamily: GitHubTheme.fontCanela,
                                        fontSize: 22.0,
                                        fontWeight: FontWeight.w700,
                                        color: GitHubTheme.fgDefault,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 10.0),

                                    // Slide Description
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                      child: Text(
                                        slide.description,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontFamily: GitHubTheme.fontGoogleSans,
                                          fontSize: 13.0,
                                          height: 1.45,
                                          color: GitHubTheme.fgMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),

              // Bottom control bar: Page indicators & Next / Start App button
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Carousel Dots Indicator
                    Row(
                      children: List<Widget>.generate(_slides.length, (int index) {
                        final bool isActive = _currentPage == index;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          margin: const EdgeInsets.symmetric(horizontal: 4.0),
                          width: isActive ? 24.0 : 8.0,
                          height: 8.0,
                          decoration: BoxDecoration(
                            color: isActive ? const Color(0xFFCCFF00) : GitHubTheme.borderMuted,
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                        );
                      }),
                    ),

                    // Navigation Action Button
                    if (isLastPage)
                      ElevatedButton.icon(
                        key: const ValueKey('start_app_button'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFCCFF00),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 14.0),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24.0)),
                          elevation: 4.0,
                        ),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18.0),
                        label: const Text(
                          'Start App',
                          style: TextStyle(
                            fontFamily: GitHubTheme.fontGoogleSans,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        onPressed: _handleFinishOnboarding,
                      )
                    else
                      IconButton.filled(
                        key: const ValueKey('onboarding_next_button'),
                        style: IconButton.styleFrom(
                          backgroundColor: GitHubTheme.canvasSubtle,
                          foregroundColor: GitHubTheme.fgDefault,
                          side: const BorderSide(color: GitHubTheme.borderDefault),
                          padding: const EdgeInsets.all(14.0),
                        ),
                        icon: const Icon(Icons.chevron_right_rounded, size: 22.0),
                        onPressed: _handleNext,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
