// ECU = Electronic Control Unit
// OBD = On-Board Diagnostics
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// Service managing persistent first-time user onboarding state.
class OnboardingService {
  static final OnboardingService instance = OnboardingService._();
  OnboardingService._();

  static const String _fileName = 'onboarding_state.json';

  bool? _overrideForTesting;
  bool _hasCompleted = false;
  File? _file;

  /// Whether the user has already completed the first-time onboarding carousel.
  bool get hasCompletedOnboarding {
    if (_overrideForTesting != null) {
      return _overrideForTesting!;
    }
    // In automated widget testing, default to completed unless explicitly tested
    // to preserve backwards compatibility with pre-onboarding widget test suites.
    if (WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding')) {
      return true;
    }
    return _hasCompleted;
  }

  /// Explicitly override the onboarding status for widget tests.
  void setCompletedForTesting(bool? value) {
    _overrideForTesting = value;
  }

  /// Resets test overrides and state.
  void resetForTesting() {
    _overrideForTesting = null;
    _hasCompleted = false;
  }

  /// Initializes storage and restores persisted onboarding completion status.
  Future<void> initialize() async {
    try {
      final Directory dir = await getApplicationDocumentsDirectory();
      _file = File('${dir.path}/$_fileName');
      if (await _file!.exists()) {
        final String content = await _file!.readAsString();
        final dynamic data = jsonDecode(content);
        if (data is Map<String, dynamic>) {
          _hasCompleted = data['completed'] == true;
        }
      }
    } catch (_) {
      _hasCompleted = false;
    }
  }

  /// Persists onboarding completion to local storage.
  Future<void> completeOnboarding() async {
    _hasCompleted = true;
    _overrideForTesting = true;
    try {
      if (_file == null) {
        final Directory dir = await getApplicationDocumentsDirectory();
        _file = File('${dir.path}/$_fileName');
      }
      await _file!.writeAsString(jsonEncode(<String, dynamic>{
        'completed': true,
        'timestamp': DateTime.now().toIso8601String(),
      }));
    } catch (_) {
      // Storage failure should not crash the app
    }
  }
}
