// ECU = Electronic Control Unit
import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/github_theme.dart';
import '../services/file_logger_service.dart';
import 'glass_dialog.dart';

/// Glassmorphic dialog allowing the rider to choose, browse, or create any
/// custom log storage folder on device without being locked to Downloads.
class LogFolderDialog extends StatefulWidget {
  /// Creates a [LogFolderDialog] instance.
  const LogFolderDialog({super.key});

  /// Displays the dialog with a glassmorphism blurred backdrop and returns
  /// the newly selected folder path if saved, or null if cancelled.
  static Future<String?> show(BuildContext context) {
    return showGlassDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => const LogFolderDialog(),
    );
  }

  @override
  State<LogFolderDialog> createState() => _LogFolderDialogState();
}

class _LogFolderDialogState extends State<LogFolderDialog> {
  final FileLoggerService _fileLogger = FileLoggerService.instance;
  late final TextEditingController _pathController;
  bool _hasAllFilesAccess = !Platform.isAndroid;
  bool _showGrantAccessAction = false;
  bool _isBusy = false;
  String? _statusMessage;
  bool _isError = false;

  static const List<({String label, String path})> _androidPresets =
      <({String label, String path})>[
    (label: 'Ecu Logger', path: '/storage/emulated/0/Ecu Logger'),
    (label: 'Documents / ECU Logger', path: '/storage/emulated/0/Documents/ECU Logger'),
    (label: 'Downloads / ECU Logger', path: '/storage/emulated/0/Download/ECU Logger'),
  ];

  @override
  void initState() {
    super.initState();
    final String initial = _fileLogger.logDirectoryPath ??
        _fileLogger.activeSessionDirectoryPath ??
        (Platform.isAndroid ? '/storage/emulated/0/Ecu Logger' : '');
    _pathController = TextEditingController(text: initial);
    _refreshPermissionStatus();
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _refreshPermissionStatus() async {
    final bool granted = await _fileLogger.hasAllFilesAccess();
    if (mounted) {
      setState(() => _hasAllFilesAccess = granted);
    }
  }

  Future<void> _grantAllFilesAccess() async {
    setState(() => _isBusy = true);
    await _fileLogger.requestStoragePermissions();
    await _refreshPermissionStatus();
    if (!mounted) return;

    final String currentPath = _pathController.text.trim();
    if (_hasAllFilesAccess && currentPath.isNotEmpty) {
      final bool writable = await _fileLogger.setCustomLogDirectory(currentPath);
      if (!mounted) return;
      if (writable) {
        Navigator.of(context).pop(_fileLogger.logDirectoryPath ?? currentPath);
        return;
      }
    }

    setState(() {
      _isBusy = false;
      _statusMessage = _hasAllFilesAccess
          ? (_fileLogger.lastStorageWarning ??
              'All Files Access is enabled. If this specific folder is protected by Android, pick a folder in Internal Storage.')
          : 'Enable "All files access" in Android Settings to write outside Downloads.';
      _isError = !_hasAllFilesAccess || _fileLogger.lastStorageWarning != null;
      _showGrantAccessAction = !_hasAllFilesAccess || _isError;
    });
  }

  Future<void> _browseSystemFolder() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _isError = false;
      _showGrantAccessAction = false;
    });
    final String? picked = await _fileLogger.pickLogDirectory();
    await _refreshPermissionStatus();
    if (!mounted) return;

    if (picked != null && picked.isNotEmpty) {
      _pathController.text = picked;
      final String? warning = _fileLogger.lastStorageWarning;
      if (warning == null) {
        Navigator.of(context).pop(picked);
        return;
      }
      setState(() {
        _isBusy = false;
        _statusMessage = warning;
        _isError = true;
        _showGrantAccessAction = true;
      });
    } else {
      setState(() {
        _isBusy = false;
        final String? warning = _fileLogger.lastStorageWarning;
        if (warning != null) {
          _statusMessage = warning;
          _isError = true;
          _showGrantAccessAction = true;
        }
      });
    }
  }

  Future<void> _applyCustomPath() async {
    final String raw = _pathController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _statusMessage = 'Please enter or browse a folder path.';
        _isError = true;
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _isError = false;
      _showGrantAccessAction = false;
    });

    final bool writable = await _fileLogger.setCustomLogDirectory(raw);
    await _refreshPermissionStatus();
    if (!mounted) return;

    if (writable) {
      Navigator.of(context).pop(_fileLogger.logDirectoryPath ?? raw);
    } else {
      setState(() {
        _isBusy = false;
        _statusMessage = _fileLogger.lastStorageWarning ??
            'Folder is not writable. Tap "Grant All Files Access" or choose another folder.';
        _isError = true;
        _showGrantAccessAction = true;
      });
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
      titlePadding: const EdgeInsets.fromLTRB(20.0, 16.0, 12.0, 4.0),
      title: Row(
        children: [
          const Icon(Icons.folder_outlined, color: GitHubTheme.accent, size: 20.0),
          const SizedBox(width: 8.0),
          const Expanded(
            child: Text(
              'Log Storage Folder',
              style: TextStyle(
                fontFamily: GitHubTheme.fontCanela,
                fontSize: 18.0,
                fontWeight: FontWeight.w700,
                color: GitHubTheme.fgDefault,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 20.0, color: GitHubTheme.fgMuted),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 360.0,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (Platform.isAndroid && !_hasAllFilesAccess) ...[
                Container(
                  padding: const EdgeInsets.all(10.0),
                  decoration: BoxDecoration(
                    color: GitHubTheme.warningFg.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10.0),
                    border: Border.all(color: GitHubTheme.warningFg.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'All Files Access is OFF. Android may block custom folders outside Downloads.',
                        style: TextStyle(
                          fontFamily: GitHubTheme.fontGoogleSans,
                          fontSize: 12.0,
                          color: GitHubTheme.fgDefault,
                        ),
                      ),
                      const SizedBox(height: 8.0),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _grantAllFilesAccess,
                        icon: const Icon(Icons.security_rounded, size: 16.0),
                        label: const Text('Grant All Files Access'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: GitHubTheme.warningFg,
                          side: const BorderSide(color: GitHubTheme.warningFg),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12.0),
              ],
              const Text(
                'Target Folder Path',
                style: TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSans,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  color: GitHubTheme.fgMuted,
                ),
              ),
              const SizedBox(height: 6.0),
              TextField(
                key: const ValueKey('log_folder_path_field'),
                controller: _pathController,
                style: const TextStyle(
                  fontFamily: GitHubTheme.fontGoogleSansCode,
                  fontSize: 12.5,
                  color: GitHubTheme.fgDefault,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '/storage/emulated/0/Ecu Logger',
                  hintStyle: const TextStyle(color: GitHubTheme.fgSubtle),
                  filled: true,
                  fillColor: GitHubTheme.canvasInset,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.0),
                    borderSide: const BorderSide(color: GitHubTheme.borderDefault),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.0),
                    borderSide: const BorderSide(color: GitHubTheme.borderDefault),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.0),
                    borderSide: const BorderSide(color: GitHubTheme.accent),
                  ),
                ),
              ),
              const SizedBox(height: 10.0),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('browse_system_folder_button'),
                  onPressed: _isBusy ? null : _browseSystemFolder,
                  icon: const Icon(Icons.folder_open_rounded, size: 18.0),
                  label: const Text('Browse System Folders'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GitHubTheme.accent,
                    side: BorderSide(color: GitHubTheme.accent.withValues(alpha: 0.6)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.0),
                    ),
                  ),
                ),
              ),
              if (Platform.isAndroid) ...[
                const SizedBox(height: 12.0),
                const Text(
                  'Quick Folders',
                  style: TextStyle(
                    fontFamily: GitHubTheme.fontGoogleSans,
                    fontSize: 12.0,
                    fontWeight: FontWeight.w600,
                    color: GitHubTheme.fgMuted,
                  ),
                ),
                const SizedBox(height: 6.0),
                Wrap(
                  spacing: 6.0,
                  runSpacing: 6.0,
                  children: _androidPresets.map((({String label, String path}) preset) {
                    final bool isSelected = _pathController.text.trim() == preset.path;
                    return ActionChip(
                      label: Text(
                        preset.label,
                        style: TextStyle(
                          fontFamily: GitHubTheme.fontGoogleSans,
                          fontSize: 11.5,
                          color: isSelected ? Colors.black : GitHubTheme.fgDefault,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      backgroundColor:
                          isSelected ? const Color(0xFFCCFF00) : GitHubTheme.canvasSubtle,
                      side: BorderSide(
                        color: isSelected
                            ? const Color(0xFFCCFF00)
                            : GitHubTheme.borderDefault,
                      ),
                      onPressed: () {
                        setState(() {
                          _pathController.text = preset.path;
                          _statusMessage = null;
                          _isError = false;
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 10.0),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10.0),
                  decoration: BoxDecoration(
                    color: (_isError ? GitHubTheme.dangerFg : GitHubTheme.successFg)
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10.0),
                    border: Border.all(
                      color: (_isError ? GitHubTheme.dangerFg : GitHubTheme.successFg)
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontFamily: GitHubTheme.fontGoogleSans,
                          fontSize: 12.0,
                          color: _isError ? GitHubTheme.dangerFg : GitHubTheme.successFg,
                        ),
                      ),
                      if (_isError && (_showGrantAccessAction || !_hasAllFilesAccess)) ...[
                        const SizedBox(height: 8.0),
                        OutlinedButton.icon(
                          key: const ValueKey('grant_all_files_access_button'),
                          onPressed: _isBusy ? null : _grantAllFilesAccess,
                          icon: const Icon(Icons.security_rounded, size: 16.0),
                          label: const Text('Grant All Files Access'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: GitHubTheme.warningFg,
                            side: const BorderSide(color: GitHubTheme.warningFg),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel', style: TextStyle(color: GitHubTheme.fgSubtle)),
        ),
        ElevatedButton(
          key: const ValueKey('save_log_folder_button'),
          style: ElevatedButton.styleFrom(
            backgroundColor: GitHubTheme.accentEmphasis,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
          ),
          onPressed: _isBusy ? null : _applyCustomPath,
          child: const Text('Use Folder', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
