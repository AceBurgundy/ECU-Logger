// ECU = Electronic Control Unit
// OBD = On-Board Diagnostics
// RPM = Revolutions Per Minute
// TPS = Throttle Position Sensor
// MAP = Manifold Absolute Pressure
// ECT = Engine Coolant Temperature
import 'package:flutter/material.dart';
import '../theme/github_theme.dart';
import 'glass_dialog.dart';

/// Result record returned when the card settings dialog is applied.
typedef CardSettingsResult = ({
  double titleSize,
  double valueSize,
  double unitSize,
  TextAlign titleAlignment,
  TextAlign valueAlignment,
  TextAlign unitAlignment,
});

/// Modal dialog allowing riders to customize font sizes and text alignments
/// for the active card's title label, value readout, and engineering unit pill.
class CardSettingsDialog extends StatefulWidget {
  /// Current or initial title font size.
  final double currentTitleSize;

  /// Current or initial value readout font size.
  final double currentValueSize;

  /// Current or initial unit badge font size.
  final double currentUnitSize;

  /// Current title alignment.
  final TextAlign currentTitleAlignment;

  /// Current value readout alignment.
  final TextAlign currentValueAlignment;

  /// Current unit badge alignment.
  final TextAlign currentUnitAlignment;

  /// Card title name displayed in the dialog header.
  final String cardTitle;

  /// Creates a [CardSettingsDialog] instance.
  const CardSettingsDialog({
    super.key,
    required this.currentTitleSize,
    required this.currentValueSize,
    required this.currentUnitSize,
    this.currentTitleAlignment = TextAlign.left,
    this.currentValueAlignment = TextAlign.left,
    this.currentUnitAlignment = TextAlign.left,
    required this.cardTitle,
  });

  /// Static helper to display the Card Settings dialog and return the updated sizes & alignments.
  static Future<CardSettingsResult?> show({
    required BuildContext context,
    required String cardTitle,
    required double currentTitleSize,
    required double currentValueSize,
    required double currentUnitSize,
    TextAlign currentTitleAlignment = TextAlign.left,
    TextAlign currentValueAlignment = TextAlign.left,
    TextAlign currentUnitAlignment = TextAlign.left,
  }) {
    return showGlassDialog<CardSettingsResult>(
      context: context,
      builder: (BuildContext dialogContext) => CardSettingsDialog(
        cardTitle: cardTitle,
        currentTitleSize: currentTitleSize,
        currentValueSize: currentValueSize,
        currentUnitSize: currentUnitSize,
        currentTitleAlignment: currentTitleAlignment,
        currentValueAlignment: currentValueAlignment,
        currentUnitAlignment: currentUnitAlignment,
      ),
    );
  }

  @override
  State<CardSettingsDialog> createState() => _CardSettingsDialogState();
}

/// Backwards-compatibility alias and helper for [CardSettingsDialog].
class FontSizeDialog extends CardSettingsDialog {
  const FontSizeDialog({
    super.key,
    required super.currentTitleSize,
    required super.currentValueSize,
    required super.currentUnitSize,
    required super.cardTitle,
  });

  /// Legacy helper returning 3-field record for backwards compatibility with tests.
  static Future<({double titleSize, double valueSize, double unitSize})?> show({
    required BuildContext context,
    required String cardTitle,
    required double currentTitleSize,
    required double currentValueSize,
    required double currentUnitSize,
  }) async {
    final CardSettingsResult? res = await CardSettingsDialog.show(
      context: context,
      cardTitle: cardTitle,
      currentTitleSize: currentTitleSize,
      currentValueSize: currentValueSize,
      currentUnitSize: currentUnitSize,
    );
    if (res == null) return null;
    return (
      titleSize: res.titleSize,
      valueSize: res.valueSize,
      unitSize: res.unitSize,
    );
  }
}

class _CardSettingsDialogState extends State<CardSettingsDialog> {
  static const double _titleMin = 8.0;
  static const double _valueMin = 18.0;
  static const double _unitMin = 7.0;
  static const double _maxFontSize = 80.0;

  late double _titleSize;
  late double _valueSize;
  late double _unitSize;
  late TextAlign _titleAlignment;
  late TextAlign _valueAlignment;
  late TextAlign _unitAlignment;

  @override
  void initState() {
    super.initState();
    _titleSize = widget.currentTitleSize.clamp(_titleMin, _maxFontSize);
    _valueSize = widget.currentValueSize.clamp(_valueMin, _maxFontSize);
    _unitSize = widget.currentUnitSize.clamp(_unitMin, _maxFontSize);
    _titleAlignment = widget.currentTitleAlignment;
    _valueAlignment = widget.currentValueAlignment;
    _unitAlignment = widget.currentUnitAlignment;
  }

  static Alignment _alignmentFromTextAlign(TextAlign align) {
    switch (align) {
      case TextAlign.center:
        return Alignment.center;
      case TextAlign.right:
        return Alignment.centerRight;
      default:
        return Alignment.centerLeft;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: GitHubTheme.canvasDefault,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16.0),
        side: const BorderSide(color: GitHubTheme.borderDefault),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6.0),
            decoration: BoxDecoration(
              color: const Color(0xFFCCFF00).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8.0),
            ),
            child: const Icon(
              Icons.tune_rounded,
              color: Color(0xFFCCFF00),
              size: 20.0,
            ),
          ),
          const SizedBox(width: 10.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Card Settings',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: GitHubTheme.fontCanela,
                    fontSize: 17.0,
                    fontWeight: FontWeight.w700,
                    color: GitHubTheme.fgDefault,
                  ),
                ),
                Text(
                  'Font Sizes: ${widget.cardTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: GitHubTheme.fontGoogleSans,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: GitHubTheme.fgMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Title Font Size & Alignment
            _buildSliderRow(
              label: 'Title Label',
              value: _titleSize,
              min: _titleMin,
              max: _maxFontSize,
              onChanged: (double val) => setState(() => _titleSize = val),
            ),
            _buildAlignmentSelector(
              selected: _titleAlignment,
              onSelected: (TextAlign val) => setState(() => _titleAlignment = val),
            ),
            const Divider(color: GitHubTheme.borderMuted, height: 20.0),

            // 2. Value Font Size & Alignment
            _buildSliderRow(
              label: 'Numeric Value',
              value: _valueSize,
              min: _valueMin,
              max: _maxFontSize,
              onChanged: (double val) => setState(() => _valueSize = val),
            ),
            _buildAlignmentSelector(
              selected: _valueAlignment,
              onSelected: (TextAlign val) => setState(() => _valueAlignment = val),
            ),
            const Divider(color: GitHubTheme.borderMuted, height: 20.0),

            // 3. Unit Pill Font Size & Alignment
            _buildSliderRow(
              label: 'Unit Badge Pill',
              value: _unitSize,
              min: _unitMin,
              max: _maxFontSize,
              onChanged: (double val) => setState(() => _unitSize = val),
            ),
            _buildAlignmentSelector(
              selected: _unitAlignment,
              onSelected: (TextAlign val) => setState(() => _unitAlignment = val),
            ),

            const SizedBox(height: 16.0),
            // Live Preview Box (overflow-safe up to 80.0 pt across all 3 texts)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(
                color: GitHubTheme.canvasSubtle,
                borderRadius: BorderRadius.circular(10.0),
                border: Border.all(color: const Color(0xFFCCFF00), width: 1.5),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: _alignmentFromTextAlign(_titleAlignment),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 56.0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: _alignmentFromTextAlign(_titleAlignment),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.cardTitle.toUpperCase(),
                              textAlign: _titleAlignment,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: GitHubTheme.fontGoogleSans,
                                fontSize: _titleSize,
                                fontWeight: FontWeight.w600,
                                color: GitHubTheme.fgMuted,
                              ),
                            ),
                            const SizedBox(width: 4.0),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: GitHubTheme.canvasInset,
                                borderRadius: BorderRadius.circular(4.0),
                                border: Border.all(color: GitHubTheme.borderMuted, width: 0.8),
                              ),
                              child: Text(
                                'UNIT',
                                textAlign: _unitAlignment,
                                style: TextStyle(
                                  fontFamily: GitHubTheme.fontGoogleSansCode,
                                  fontSize: _unitSize,
                                  fontWeight: FontWeight.w500,
                                  color: GitHubTheme.fgSubtle,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4.0),
                  Align(
                    alignment: _alignmentFromTextAlign(_valueAlignment),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 92.0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: _alignmentFromTextAlign(_valueAlignment),
                        child: Text(
                          '8888',
                          textAlign: _valueAlignment,
                          style: TextStyle(
                            fontFamily: GitHubTheme.fontGoogleSansCode,
                            fontSize: _valueSize,
                            fontWeight: FontWeight.w700,
                            color: GitHubTheme.fgDefault,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() {
              _titleSize = 10.5;
              _valueSize = 28.0;
              _unitSize = 9.5;
              _titleAlignment = TextAlign.left;
              _valueAlignment = TextAlign.left;
              _unitAlignment = TextAlign.left;
            });
          },
          child: const Text(
            'Reset Default',
            style: TextStyle(color: GitHubTheme.fgSubtle),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFCCFF00),
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
          ),
          onPressed: () {
            Navigator.of(context).pop((
              titleSize: _titleSize,
              valueSize: _valueSize,
              unitSize: _unitSize,
              titleAlignment: _titleAlignment,
              valueAlignment: _valueAlignment,
              unitAlignment: _unitAlignment,
            ));
          },
          child: const Text(
            'Apply',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildAlignmentSelector({
    required TextAlign selected,
    required ValueChanged<TextAlign> onSelected,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 4.0, bottom: 4.0),
      child: Row(
        children: [
          _buildAlignmentButton(
            label: 'Left',
            icon: Icons.format_align_left_rounded,
            isSelected: selected == TextAlign.left,
            onTap: () => onSelected(TextAlign.left),
          ),
          const SizedBox(width: 8.0),
          _buildAlignmentButton(
            label: 'Center',
            icon: Icons.format_align_center_rounded,
            isSelected: selected == TextAlign.center,
            onTap: () => onSelected(TextAlign.center),
          ),
          const SizedBox(width: 8.0),
          _buildAlignmentButton(
            label: 'Right',
            icon: Icons.format_align_right_rounded,
            isSelected: selected == TextAlign.right,
            onTap: () => onSelected(TextAlign.right),
          ),
        ],
      ),
    );
  }

  Widget _buildAlignmentButton({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6.0),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6.0),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFCCFF00).withValues(alpha: 0.15)
                : GitHubTheme.canvasInset,
            borderRadius: BorderRadius.circular(6.0),
            border: Border.all(
              color: isSelected ? const Color(0xFFCCFF00) : GitHubTheme.borderDefault,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14.0,
                color: isSelected ? const Color(0xFFCCFF00) : GitHubTheme.fgSubtle,
              ),
              const SizedBox(width: 4.0),
              Text(
                label,
                style: TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSans,
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? const Color(0xFFCCFF00) : GitHubTheme.fgMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSliderRow({
    required String label,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: GitHubTheme.fontGoogleSans,
                fontSize: 13.0,
                fontWeight: FontWeight.w600,
                color: GitHubTheme.fgDefault,
              ),
            ),
            Text(
              '${value.toStringAsFixed(1)} pt',
              style: const TextStyle(
                fontFamily: GitHubTheme.fontGoogleSansCode,
                fontSize: 12.0,
                color: GitHubTheme.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: const Color(0xFFCCFF00),
            inactiveTrackColor: GitHubTheme.borderDefault,
            thumbColor: const Color(0xFFCCFF00),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.0),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14.0),
          ),
          child: Slider(
            value: value,
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
