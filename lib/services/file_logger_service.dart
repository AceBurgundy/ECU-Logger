// CAN = Controller Area Network
// ECU = Electronic Control Unit
// CSV = Comma-Separated Values
// JSON = JavaScript Object Notation
// VE = Volumetric Efficiency
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/remap_matrix.dart';

/// Service managing disk logging for raw CAN frames, telemetry CSV rows,
/// and accumulated remap matrices, with support for customizable folder selection.
class FileLoggerService {
  /// Singleton instance of [FileLoggerService].
  static final FileLoggerService instance = FileLoggerService._internal();
  FileLoggerService._internal();

  IOSink? _rawCanSink;
  IOSink? _telemetrySink;
  File? _matrixFile;

  String? _sessionTimestamp;
  String? _customLogDirectoryPath;
  String? _activeSessionDirectoryPath;
  String? _lastStorageWarning;
  bool _usedFallbackDirectory = false;
  bool _isLogging = false;
  int _pendingFlushCount = 0;
  Future<void>? _activeFlush;
  Future<String?>? _startingSessionFuture;
  final List<String> _pendingRawLines = <String>[];
  final List<String> _pendingTelemetryLines = <String>[];

  /// Configuration file name for storing user-chosen log directory.
  static const String _configFileName = 'ecu_logger_storage_config.json';

  /// Whether a logging session is actively open on disk.
  bool get isLogging => _isLogging;

  /// Absolute filesystem path to the user-configured directory (if any).
  String? get logDirectoryPath => _customLogDirectoryPath;

  /// Absolute filesystem path where the current or most recent session wrote files.
  String? get activeSessionDirectoryPath => _activeSessionDirectoryPath;

  /// Human-readable warning if [startSession] had to fall back due to storage permissions.
  String? get lastStorageWarning => _lastStorageWarning;

  /// Whether the active session fell back to app-managed storage.
  bool get usedFallbackDirectory => _usedFallbackDirectory;

  /// Whether a valid custom directory has already been selected by the user.
  bool get hasConfiguredFolder =>
      _customLogDirectoryPath != null && _customLogDirectoryPath!.isNotEmpty;

  /// Initializes storage settings by restoring previously selected directory.
  Future<void> initialize() async {
    try {
      final Directory baseDirectory = await getApplicationDocumentsDirectory()
          .timeout(const Duration(seconds: 2));
      final File configFile = File('${baseDirectory.path}/$_configFileName');
      if (await configFile.exists()) {
        final String contents = await configFile.readAsString();
        // dynamic required here: JSON decode returns untyped map structure
        final dynamic decoded = jsonDecode(contents);
        if (decoded is Map<String, dynamic> && decoded['log_path'] is String) {
          final String restoredPath = (decoded['log_path'] as String).trim();
          if (restoredPath.isNotEmpty) {
            _customLogDirectoryPath = restoredPath;
          }
        }
      }
    } catch (exception) {
      // Ignore config read exceptions on initial startup
    }
  }

  /// Persists the custom log directory path to application storage.
  Future<void> _persistConfig(String directoryPath) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final Directory baseDirectory = await getApplicationDocumentsDirectory()
          .timeout(const Duration(seconds: 2));
      final File configFile = File('${baseDirectory.path}/$_configFileName');
      final Map<String, String> payload = <String, String>{
        'log_path': directoryPath,
      };
      await configFile.writeAsString(jsonEncode(payload));
    } catch (exception) {
      // Ignore background persistence errors
    }
  }

  /// Explicitly requests runtime storage and external management permissions.
  Future<bool> requestStoragePermissions() async {
    try {
      if (Platform.isAndroid) {
        final PermissionStatus manageStatus =
            await Permission.manageExternalStorage.status;
        if (manageStatus.isGranted) {
          return true;
        }
        final PermissionStatus requestManage =
            await Permission.manageExternalStorage.request();
        if (requestManage.isGranted) {
          return true;
        }
        final PermissionStatus storageStatus = await Permission.storage.request();
        return storageStatus.isGranted || storageStatus.isLimited;
      }
      return true;
    } catch (exception) {
      return true; // Desktop / simulated environment fallback
    }
  }

  /// Returns true when Android All Files Access (`MANAGE_EXTERNAL_STORAGE`) is granted
  /// (or when running on non-Android platforms).
  Future<bool> hasAllFilesAccess() async {
    try {
      if (Platform.isAndroid) {
        return (await Permission.manageExternalStorage.status).isGranted;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  /// Normalizes directory paths returned by Android SAF / system file pickers.
  static String normalizeDirectoryPath(String rawPath) {
    String cleaned = rawPath.trim();

    // Decode percent-encoded SAF tree segments (e.g. primary%3ADocuments%2FLogs)
    if (cleaned.contains('%')) {
      try {
        cleaned = Uri.decodeFull(cleaned);
      } catch (_) {
        // Keep original string if malformed percent sequence
      }
    }

    // Handle Android file_picker raw: prefix bug (/storage/raw//storage/emulated/0/...)
    final RegExp rawStoragePrefix = RegExp(r'^/storage/raw/+(/storage/.*)$');
    final Match? rawPrefixMatch = rawStoragePrefix.firstMatch(cleaned);
    if (rawPrefixMatch != null) {
      cleaned = rawPrefixMatch.group(1)!;
    } else if (cleaned.startsWith('raw:/')) {
      cleaned = cleaned.substring(4);
    }

    // Handle SAF tree paths for primary external storage
    final RegExp primaryTree = RegExp(r'^(?:.*/)?tree/primary:(.*)$');
    final Match? primaryMatch = primaryTree.firstMatch(cleaned);
    if (primaryMatch != null) {
      final String rel = primaryMatch.group(1) ?? '';
      cleaned = rel.isEmpty ? '/storage/emulated/0' : '/storage/emulated/0/$rel';
    }

    // Handle SAF tree paths for Documents ("home:") or /storage/home/...
    final RegExp homeTree = RegExp(r'^(?:.*/)?tree/home:(.*)$');
    final Match? homeMatch = homeTree.firstMatch(cleaned);
    if (homeMatch != null) {
      final String rel = homeMatch.group(1) ?? '';
      cleaned = rel.isEmpty
          ? '/storage/emulated/0/Documents'
          : '/storage/emulated/0/Documents/$rel';
    } else if (cleaned == '/storage/home' || cleaned.startsWith('/storage/home/')) {
      final String rel = cleaned.length > '/storage/home'.length
          ? cleaned.substring('/storage/home/'.length)
          : '';
      cleaned = rel.isEmpty
          ? '/storage/emulated/0/Documents'
          : '/storage/emulated/0/Documents/$rel';
    }

    // Handle SAF Downloads root URI
    if (cleaned.endsWith('/tree/downloads') || cleaned == '/storage/downloads') {
      cleaned = '/storage/emulated/0/Download';
    }

    while (cleaned.length > 1 && (cleaned.endsWith('/') || cleaned.endsWith('\\'))) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    return cleaned;
  }

  /// Checks whether [path] can be created and written to right now.
  Future<bool> isDirectoryWritable(String path) async {
    return (await _tryPrepareWritableDirectory(normalizeDirectoryPath(path))) != null;
  }

  /// Opens the native system folder picker and persists the chosen folder if valid.
  ///
  /// Returns the newly chosen folder path string, or null if cancelled or rejected by OS.
  Future<String?> pickLogDirectory() async {
    await requestStoragePermissions();

    String? selectedDirectory;
    try {
      selectedDirectory = await FilePickerPlatform.instance.getDirectoryPath(
        dialogTitle: 'Select ECU Telemetry Log Folder',
        initialDirectory: Platform.isAndroid ? null : _customLogDirectoryPath,
      );
    } catch (e) {
      _lastStorageWarning =
          'System folder picker could not resolve that folder ($e). Enter a path or pick a subfolder inside Internal Storage.';
      return null;
    }

    if (selectedDirectory != null && selectedDirectory.isNotEmpty) {
      final String normalized = normalizeDirectoryPath(selectedDirectory);
      final Directory? writable = await _tryPrepareWritableDirectory(normalized);
      _customLogDirectoryPath = normalized;
      await _persistConfig(normalized);
      if (writable == null) {
        _lastStorageWarning =
            'Android blocked direct writes to "$normalized". Tap "Grant All Files Access" so logs save there.';
      } else {
        _lastStorageWarning = null;
      }
      return normalized;
    }

    return null;
  }

  /// Sets and persists the custom log directory directly without opening the system picker.
  /// Returns `true` if verified writable on disk, `false` if blocked by OS permissions.
  Future<bool> setCustomLogDirectory(String path) async {
    final String normalized = normalizeDirectoryPath(path);
    if (normalized.isEmpty) return false;
    final Directory? writable = await _tryPrepareWritableDirectory(normalized);
    _customLogDirectoryPath = normalized;
    await _persistConfig(normalized);
    if (writable == null) {
      _lastStorageWarning =
          'Android blocked direct writes to "$normalized". Grant "All files access" to write there.';
      return false;
    }
    _lastStorageWarning = null;
    return true;
  }

  /// Verifies that [directoryPath] can be created and written to on disk.
  /// Returns the verified [Directory] or null if blocked by OS/Scoped Storage permissions.
  Future<Directory?> _tryPrepareWritableDirectory(String directoryPath) async {
    try {
      final Directory dir = Directory(directoryPath);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final File probeFile = File(
        '${dir.path}/.ecu_write_probe_${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await probeFile.writeAsString('ok', flush: true);
      if (await probeFile.exists()) {
        await probeFile.delete();
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// Resolves a writable fallback directory.
  ///
  /// On Android, prefers user-visible public folders (`Download/ECU Logger`,
  /// `Documents/ECU Logger`, `Ecu Logger`) first so riders can immediately find
  /// their logs in the Files app, falling back to app-specific external storage
  /// (`Android/data/.../files/ecu_logs`) only if Scoped Storage blocks public roots.
  Future<Directory> _resolveFallbackDirectory() async {
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      if (Platform.isAndroid) {
        const List<String> publicCandidates = <String>[
          '/storage/emulated/0/Download/ECU Logger',
          '/storage/emulated/0/Documents/ECU Logger',
          '/storage/emulated/0/Ecu Logger',
        ];
        for (final String candidate in publicCandidates) {
          final Directory? prepared = await _tryPrepareWritableDirectory(candidate);
          if (prepared != null) return prepared;
        }

        try {
          final Directory? extDir = await getExternalStorageDirectory()
              .timeout(const Duration(seconds: 2));
          if (extDir != null) {
            final Directory? prepared =
                await _tryPrepareWritableDirectory('${extDir.path}/ecu_logs');
            if (prepared != null) return prepared;
          }
        } catch (_) {
          // Continue to app documents fallback
        }
      }

      try {
        final Directory docsDir = await getApplicationDocumentsDirectory()
            .timeout(const Duration(seconds: 2));
        final Directory? prepared =
            await _tryPrepareWritableDirectory('${docsDir.path}/ecu_logs');
        if (prepared != null) return prepared;
      } catch (_) {
        // Continue to system temp fallback
      }
    }

    final Directory tempFallback = Directory('${Directory.systemTemp.path}/ecu_logs');
    if (!await tempFallback.exists()) {
      await tempFallback.create(recursive: true);
    }
    return tempFallback;
  }

  /// Initializes file streams on disk for a new logging session.
  ///
  /// Attempts [explicitDirectoryPath] or the saved custom folder first; if blocked by
  /// Android Scoped Storage (`PathAccessException`) or unconfigured, automatically falls
  /// back to app-specific external storage so logger data is ALWAYS captured cleanly.
  /// Returns the resolved directory path where active session logs are written.
  Future<String?> startSession({String? explicitDirectoryPath}) async {
    if (_startingSessionFuture != null) {
      if (explicitDirectoryPath == null || explicitDirectoryPath.isEmpty) {
        return _startingSessionFuture!.timeout(
          const Duration(seconds: 2),
          onTimeout: () => _activeSessionDirectoryPath,
        );
      }
      await _startingSessionFuture!.timeout(
        const Duration(seconds: 1),
        onTimeout: () => null,
      );
    }

    final Future<String?> run = _startSessionInternal(
      explicitDirectoryPath: explicitDirectoryPath,
    );
    _startingSessionFuture = run;
    try {
      return await run;
    } finally {
      if (identical(_startingSessionFuture, run)) {
        _startingSessionFuture = null;
      }
    }
  }

  Future<String?> _startSessionInternal({String? explicitDirectoryPath}) async {
    if (_isLogging) {
      await stopSession();
    }

    final DateTime now = DateTime.now();
    _sessionTimestamp = DateFormat('yyyyMMdd_HHmmss').format(now);
    _lastStorageWarning = null;
    _usedFallbackDirectory = false;
    _pendingFlushCount = 0;
    _pendingRawLines.clear();
    _pendingTelemetryLines.clear();

    Directory? logsDir;
    String? requestedPath;
    if (explicitDirectoryPath != null && explicitDirectoryPath.isNotEmpty) {
      requestedPath = explicitDirectoryPath;
    } else if (_customLogDirectoryPath != null && _customLogDirectoryPath!.isNotEmpty) {
      requestedPath = _customLogDirectoryPath!;
    }

    if (requestedPath != null) {
      logsDir = await _tryPrepareWritableDirectory(requestedPath);
      if (logsDir != null &&
          explicitDirectoryPath != null &&
          explicitDirectoryPath.isNotEmpty) {
        _customLogDirectoryPath = explicitDirectoryPath;
        await _persistConfig(explicitDirectoryPath);
      } else if (logsDir == null) {
        _usedFallbackDirectory = true;
        _lastStorageWarning =
            'Storage permission denied for "$requestedPath". Saved to app storage instead.';
      }
    } else {
      _usedFallbackDirectory = true;
    }

    logsDir ??= await _resolveFallbackDirectory();
    _activeSessionDirectoryPath = logsDir.path;

    // 1. Raw CAN file
    final File rawCanFile = File('${logsDir.path}/raw_can_$_sessionTimestamp.log');
    final IOSink rawSink = rawCanFile.openWrite(mode: FileMode.append);
    rawSink.done.catchError((Object _) {});
    _rawCanSink = rawSink;
    _rawCanSink?.writeln('# ECU Logger Raw CAN Session Started: ${now.toIso8601String()}');

    // 2. Telemetry CSV file
    final File telemetryFile = File('${logsDir.path}/telemetry_$_sessionTimestamp.csv');
    final IOSink telemetrySink = telemetryFile.openWrite(mode: FileMode.append);
    telemetrySink.done.catchError((Object _) {});
    _telemetrySink = telemetrySink;
    _telemetrySink?.writeln(
      'timestamp,rpm,tps,map_kpa,ect_c,iat_c,stft,ltft,ve_density,ve_corrected,vva_status',
    );

    // 3. Matrix JSON file
    _matrixFile = File('${logsDir.path}/remap_matrix_$_sessionTimestamp.json');

    _isLogging = true;
    await flush();
    return _activeSessionDirectoryPath;
  }

  void _drainPendingBuffers() {
    if (_activeFlush != null) return;
    if (_rawCanSink != null && _pendingRawLines.isNotEmpty) {
      final List<String> toWrite = List<String>.from(_pendingRawLines);
      _pendingRawLines.clear();
      for (final String entry in toWrite) {
        _rawCanSink?.writeln(entry);
      }
    }
    if (_telemetrySink != null && _pendingTelemetryLines.isNotEmpty) {
      final List<String> toWrite = List<String>.from(_pendingTelemetryLines);
      _pendingTelemetryLines.clear();
      for (final String entry in toWrite) {
        _telemetrySink?.writeln(entry);
      }
    }
  }

  /// Appends a raw CAN frame line to the raw frame disk log.
  void logRawCan(String line) {
    if (!_isLogging || _rawCanSink == null) return;
    final String timestamp = DateTime.now().toIso8601String();
    final String formatted = '[$timestamp] $line';
    if (_activeFlush != null) {
      _pendingRawLines.add(formatted);
      return;
    }
    try {
      _drainPendingBuffers();
      _rawCanSink?.writeln(formatted);
      _maybePeriodicFlush();
    } catch (_) {
      _pendingRawLines.add(formatted);
    }
  }

  /// Appends a structured telemetry row to the active CSV file.
  void logTelemetryRow({
    required double rpm,
    required double tps,
    required double mapKpa,
    required double ectC,
    required double iatC,
    required double stft,
    required double ltft,
    required double veDensity,
    required double veCorrected,
    required bool isVvaActive,
  }) {
    if (!_isLogging || _telemetrySink == null) return;
    final String timestamp = DateTime.now().toIso8601String();
    final String formatted =
        '$timestamp,${rpm.toStringAsFixed(1)},${tps.toStringAsFixed(1)},'
        '${mapKpa.toStringAsFixed(1)},${ectC.toStringAsFixed(1)},${iatC.toStringAsFixed(1)},'
        '${stft.toStringAsFixed(2)},${ltft.toStringAsFixed(2)},'
        '${veDensity.toStringAsFixed(2)},${veCorrected.toStringAsFixed(2)},'
        '${isVvaActive ? "ACTIVE" : "INACTIVE"}';
    if (_activeFlush != null) {
      _pendingTelemetryLines.add(formatted);
      return;
    }
    try {
      _drainPendingBuffers();
      _telemetrySink?.writeln(formatted);
      _maybePeriodicFlush();
    } catch (_) {
      _pendingTelemetryLines.add(formatted);
    }
  }

  void _maybePeriodicFlush() {
    _pendingFlushCount++;
    if (_pendingFlushCount >= 25 && _activeFlush == null) {
      _pendingFlushCount = 0;
      flush();
    }
  }

  /// Flushes all active file sinks to guarantee persistence without overlapping flushes.
  Future<void> flush() async {
    if (_activeFlush != null) {
      return _activeFlush!;
    }
    _drainPendingBuffers();
    final Future<void> run = () async {
      try {
        await _rawCanSink?.flush();
      } catch (_) {
        // Ignore background disk flush exceptions during app lifecycle transitions
      }
      try {
        await _telemetrySink?.flush();
      } catch (_) {
        // Ignore background disk flush exceptions during app lifecycle transitions
      }
    }();
    _activeFlush = run;
    try {
      await run;
    } finally {
      if (identical(_activeFlush, run)) {
        _activeFlush = null;
      }
      if (_isLogging) {
        _drainPendingBuffers();
      }
    }
  }

  /// Writes the accumulated remap matrix to disk in formatted JSON.
  Future<void> saveRemapMatrix(RemapMatrix matrix) async {
    if (_matrixFile != null) {
      try {
        await _matrixFile?.writeAsString(matrix.toFormattedJson(), flush: true);
      } catch (exception) {
        // Ignore background write exceptions
      }
    }
  }

  /// Finalizes and closes the active logging session and persists the [matrix].
  Future<void> stopSession([RemapMatrix? matrix]) async {
    if (!_isLogging) return;
    _isLogging = false;

    // Detach file & sink handles synchronously BEFORE any await so concurrent
    // lifecycle saveRemapMatrix() calls cannot race with finalization.
    final File? matrixFileToFinalize = _matrixFile;
    _matrixFile = null;

    final IOSink? rawSink = _rawCanSink;
    _rawCanSink = null;

    final IOSink? telemetrySink = _telemetrySink;
    _telemetrySink = null;

    // Wait for any in-flight periodic flush before draining & closing sinks
    if (_activeFlush != null) {
      try {
        await _activeFlush;
      } catch (_) {}
    }

    // Drain any lines buffered while the last periodic flush was in flight
    final List<String> trailingRaw = List<String>.from(_pendingRawLines);
    _pendingRawLines.clear();
    final List<String> trailingCsv = List<String>.from(_pendingTelemetryLines);
    _pendingTelemetryLines.clear();

    if (matrix != null && matrixFileToFinalize != null) {
      try {
        await matrixFileToFinalize.writeAsString(
          matrix.toFormattedJson(),
          flush: true,
        );
      } catch (exception) {
        // Ignore final matrix write exceptions
      }
    }

    try {
      if (rawSink != null) {
        for (final String line in trailingRaw) {
          rawSink.writeln(line);
        }
        await rawSink.flush();
        await rawSink.close();
      }
    } catch (exception) {
      // Ignore sink close exceptions
    }

    try {
      if (telemetrySink != null) {
        for (final String line in trailingCsv) {
          telemetrySink.writeln(line);
        }
        await telemetrySink.flush();
        await telemetrySink.close();
      }
    } catch (exception) {
      // Ignore sink close exceptions
    }
  }
}
