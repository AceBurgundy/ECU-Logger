// ECU = Electronic Control Unit
// OBD = On-Board Diagnostics
// BLE = Bluetooth Low Energy
// VE = Volumetric Efficiency
import 'package:flutter/material.dart';
import '../theme/github_theme.dart';

/// Screen presenting a simplified, user-friendly, cleanly formatted version of the app README.
class AboutScreen extends StatelessWidget {
  /// Creates an [AboutScreen] instance.
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GitHubTheme.canvasDefault,
      appBar: AppBar(
        backgroundColor: GitHubTheme.canvasDefault,
        elevation: 0.0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: GitHubTheme.fgDefault),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            const Text(
              'About ECU Logger',
              style: TextStyle(
                fontFamily: GitHubTheme.fontCanela,
                fontSize: 19.0,
                fontWeight: FontWeight.w700,
                color: GitHubTheme.fgDefault,
              ),
            ),
            const SizedBox(width: 8.0),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: const Color(0xFFCCFF00).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6.0),
                border: Border.all(color: const Color(0xFFCCFF00), width: 0.8),
              ),
              child: const Text(
                'v1.0.3',
                style: TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSansCode,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFCCFF00),
                ),
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(color: GitHubTheme.borderMuted, height: 1.0),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
        children: [
          // 1. Mission / Overview Card
          _buildCard(
            icon: Icons.speed_rounded,
            accentColor: const Color(0xFFCCFF00),
            title: 'Overview & Mission',
            children: const [
              Text(
                'ECU Logger is a high-frequency CAN bus and OBD-II telemetry logger built specifically for motorcycle engine tuning, real-time diagnostics, and gathering high-fidelity motorcycle metadata for AI agents or research.',
                style: TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSans,
                  fontSize: 14.0,
                  height: 1.5,
                  color: GitHubTheme.fgDefault,
                ),
              ),
              SizedBox(height: 10.0),
              Text(
                'Engineered to withstand demanding road and track environments, the app delivers crash-resilient 50–100Hz background logging directly from your motorcycle\'s diagnostic port over Bluetooth Low Energy (BLE 5.0).',
                style: TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSans,
                  fontSize: 13.0,
                  height: 1.5,
                  color: GitHubTheme.fgMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16.0),

          // 2. Cockpit Customization Card
          _buildCard(
            icon: Icons.dashboard_customize_rounded,
            accentColor: GitHubTheme.accent,
            title: 'Modular Cockpit & Customization',
            children: [
              _buildFeatureRow(
                icon: Icons.view_column_rounded,
                title: 'Adaptive Multi-Column Grid',
                desc: 'Dynamically adapts across 4 columns (phones), 6 columns (landscape/tablets), and 8 columns (wide displays) with 2x2 card defaults.',
              ),
              _buildFeatureRow(
                icon: Icons.tune_rounded,
                title: 'Card Settings & Alignment Controls',
                desc: 'Customize font sizes up to 80pt and configure individual Left, Center, and Right text alignments for Title, Numeric Value, and Unit badges.',
              ),
              _buildFeatureRow(
                icon: Icons.drag_indicator_rounded,
                title: 'Interactive Fluid Edit Mode',
                desc: 'Long-press any card to enter Edit Mode. Drag to reorder with real-time physical card reflow, or resize via 8 edge and corner handles.',
              ),
              _buildFeatureRow(
                icon: Icons.bookmarks_rounded,
                title: 'Saved Cockpit Layouts',
                desc: 'Save and preview custom dashboard arrangements with automated deduplication and Factory Cockpit baseline protection.',
              ),
            ],
          ),
          const SizedBox(height: 16.0),

          // 3. Security & Road Resilience Card
          _buildCard(
            icon: Icons.lock_outline_rounded,
            accentColor: GitHubTheme.warningFg,
            title: 'Road & Pocket Protection',
            children: [
              _buildFeatureRow(
                icon: Icons.screen_lock_portrait_rounded,
                title: 'Full-Screen Immersive Pocket Lock',
                desc: 'Covers the entire screen—including notification shade and navigation bar (immersiveSticky)—using a randomized 4-digit PIN challenge while live telemetry and logging continue underneath.',
              ),
              _buildFeatureRow(
                icon: Icons.folder_open_rounded,
                title: 'Custom Log Storage Folder & SAF Support',
                desc: 'Choose any custom folder via system browser, direct path, or quick presets with automatic Android SAF URI normalization and one-tap All Files Access prompts.',
              ),
              _buildFeatureRow(
                icon: Icons.save_rounded,
                title: 'Lifecycle Auto-Save Engine',
                desc: 'Automatically snapshots active logs when backgrounded or disconnected, ensuring zero telemetry loss during road runs.',
              ),
            ],
          ),
          const SizedBox(height: 16.0),

          // 4. Data Acquisition & AI Research Card
          _buildCard(
            icon: Icons.hub_rounded,
            accentColor: const Color(0xFF58A6FF),
            title: 'Dataset Ingestion for AI & Research',
            children: [
              _buildFeatureRow(
                icon: Icons.storage_rounded,
                title: 'Dual-Stream Local Storage',
                desc: 'Simultaneously captures raw incoming CAN frames (.log), normalized CSV metrics (.csv), and tuning remap accumulation matrices (.json).',
              ),
              _buildFeatureRow(
                icon: Icons.calculate_rounded,
                title: 'Volumetric Efficiency (VE) Model',
                desc: 'Real-time thermodynamic speed-density calculation with short/long-term fuel trim adjustments, safely clamped when engine is off.',
              ),
              _buildFeatureRow(
                icon: Icons.cloud_off_rounded,
                title: '100% Offline & Private',
                desc: 'All telemetry stays on your local device. No telemetry pings, no cloud tracking, and zero account requirements.',
              ),
            ],
          ),
          const SizedBox(height: 16.0),

          // 5. Quick Start Instructions Card
          _buildCard(
            icon: Icons.play_arrow_rounded,
            accentColor: GitHubTheme.successFg,
            title: 'Quick Start Guide',
            children: [
              _buildStepRow('1', 'Plug your BLE 5.0 OBD-II adapter (e.g. NEXAS NexLink) into the motorcycle diagnostic port.'),
              _buildStepRow('2', 'Turn motorcycle ignition ON.'),
              _buildStepRow('3', 'Tap the Bluetooth icon on the bottom right and select your adapter.'),
              _buildStepRow('4', 'Configure your desired log folder when prompted.'),
              _buildStepRow('5', 'Tap the Lock icon before putting the phone in your pocket or tank bag.'),
            ],
          ),
          const SizedBox(height: 16.0),

          // 6. Project & Open Source Card
          _buildCard(
            icon: Icons.code_rounded,
            accentColor: GitHubTheme.fgMuted,
            title: 'Project Information',
            children: const [
              Text(
                'ECU Logger is free, open-source software built with Flutter and Dart for motorcycle telemetry enthusiasts and researchers worldwide.',
                style: TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSans,
                  fontSize: 13.0,
                  height: 1.5,
                  color: GitHubTheme.fgMuted,
                ),
              ),
              SizedBox(height: 10.0),
              Text(
                'GitHub: https://github.com/AceBurgundy/ECU-Logger\nDocumentation: https://aceburgundy.github.io/ECU-Logger/',
                style: TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSansCode,
                  fontSize: 11.0,
                  height: 1.6,
                  color: GitHubTheme.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 32.0),
        ],
      ),
    );
  }

  Widget _buildCard({
    required IconData icon,
    required Color accentColor,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(18.0),
      decoration: BoxDecoration(
        color: GitHubTheme.canvasSubtle,
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: GitHubTheme.borderDefault, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6.0),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8.0),
                ),
                child: Icon(icon, color: accentColor, size: 18.0),
              ),
              const SizedBox(width: 10.0),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: GitHubTheme.fontCanela,
                    fontSize: 17.0,
                    fontWeight: FontWeight.w700,
                    color: GitHubTheme.fgDefault,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14.0),
          ...children,
        ],
      ),
    );
  }

  Widget _buildFeatureRow({
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2.0),
            child: Icon(icon, size: 16.0, color: GitHubTheme.accent),
          ),
          const SizedBox(width: 10.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: GitHubTheme.fontGoogleSans,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: GitHubTheme.fgDefault,
                  ),
                ),
                const SizedBox(height: 2.0),
                Text(
                  desc,
                  style: const TextStyle(
                    fontFamily: GitHubTheme.fontGoogleSans,
                    fontSize: 12.5,
                    height: 1.4,
                    color: GitHubTheme.fgMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepRow(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22.0,
            height: 22.0,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: GitHubTheme.canvasInset,
              border: Border.all(color: GitHubTheme.borderMuted, width: 1.0),
            ),
            child: Text(
              number,
              style: const TextStyle(
                fontFamily: GitHubTheme.fontGoogleSansCode,
                fontSize: 11.0,
                fontWeight: FontWeight.w700,
                color: GitHubTheme.fgDefault,
              ),
            ),
          ),
          const SizedBox(width: 10.0),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: GitHubTheme.fontGoogleSans,
                fontSize: 13.0,
                height: 1.4,
                color: GitHubTheme.fgDefault,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
