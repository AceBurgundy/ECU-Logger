// BLE = Bluetooth Low Energy
// RSSI = Received Signal Strength Indicator
// GATT = Generic Attribute Profile
// UUID = Universally Unique Identifier
// OBD = On-Board Diagnostics
// UART = Universal Asynchronous Receiver-Transmitter
// PID = Parameter Identification
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'elm327_protocol.dart';
import 'telemetry_engine.dart';

/// Connection states for the Bluetooth Low Energy service.
enum BleConnectionState {
  /// Adapter is disconnected.
  disconnected,

  /// BLE scan is actively running.
  scanning,

  /// Connection attempt is in progress.
  connecting,

  /// Connected and authenticated with GATT peripheral.
  connected,

  /// Error occurred during scan, connection, or stream.
  error,
}

/// Representation of an OBD-II BLE peripheral discovered during scan.
class BleDiscoveredDevice {
  /// Remote hardware MAC address or peripheral identifier string.
  final String id;

  /// Advertised device name.
  final String name;

  /// Received signal strength in dBm.
  final int rssi;

  /// Whether this peripheral matches known OBD-II scanner signatures.
  final bool isObd;

  /// Underlying FlutterBluePlus BluetoothDevice instance (null in simulation).
  final BluetoothDevice? device;

  /// Creates a [BleDiscoveredDevice] instance.
  BleDiscoveredDevice({
    required this.id,
    required this.name,
    required this.rssi,
    this.isObd = false,
    this.device,
  });
}

/// Lightweight descriptor for GATT characteristic selection logic, enabling
/// deterministic unit testing of same-service UART pairing without RF hardware.
class GattCharacteristicDescriptor {
  /// Characteristic UUID string (16-bit or 128-bit).
  final String uuid;

  /// Whether characteristic supports GATT notifications.
  final bool canNotify;

  /// Whether characteristic supports GATT indications.
  final bool canIndicate;

  /// Whether characteristic supports write-with-response.
  final bool canWrite;

  /// Whether characteristic supports write-without-response.
  final bool canWriteWithoutResponse;

  /// Creates a [GattCharacteristicDescriptor].
  const GattCharacteristicDescriptor({
    required this.uuid,
    this.canNotify = false,
    this.canIndicate = false,
    this.canWrite = false,
    this.canWriteWithoutResponse = false,
  });

  /// True if peripheral can push RX serial bytes through this characteristic.
  bool get supportsRx => canNotify || canIndicate;

  /// True if client can write TX serial commands through this characteristic.
  bool get supportsTx => canWrite || canWriteWithoutResponse;
}

/// Lightweight descriptor for a GATT service and its characteristics.
class GattServiceDescriptor {
  /// Service UUID string (16-bit or 128-bit).
  final String uuid;

  /// Characteristics exposed within this service.
  final List<GattCharacteristicDescriptor> characteristics;

  /// Creates a [GattServiceDescriptor].
  const GattServiceDescriptor({
    required this.uuid,
    required this.characteristics,
  });
}

/// Result of resolving paired UART TX/RX indices within a single GATT service.
class ResolvedUartEndpoints {
  /// Index into the services list for the matched UART service.
  final int serviceIndex;

  /// Index into that service's characteristics list for RX (notify/indicate).
  final int rxIndex;

  /// Index into that service's characteristics list for TX (write).
  final int txIndex;

  /// Human-readable profile name (e.g. 'NexLink / FFF0 UART').
  final String profileName;

  /// Creates a [ResolvedUartEndpoints].
  const ResolvedUartEndpoints({
    required this.serviceIndex,
    required this.rxIndex,
    required this.txIndex,
    required this.profileName,
  });
}

class _KnownUartProfile {
  final String name;
  final String serviceToken;
  final List<String> rxPreferredTokens;
  final List<String> txPreferredTokens;

  const _KnownUartProfile({
    required this.name,
    required this.serviceToken,
    required this.rxPreferredTokens,
    required this.txPreferredTokens,
  });
}

/// Core Bluetooth Low Energy manager executing scan, connection,
/// ELM327 initialization handshakes, and continuous telemetry polling.
class BleService {
  /// Singleton instance of [BleService].
  static final BleService instance = BleService._internal();
  BleService._internal();

  /// Known OBD-II / BLE transparent UART profiles in priority order.
  static const List<_KnownUartProfile> _knownUartProfiles = <_KnownUartProfile>[
    _KnownUartProfile(
      name: 'NexLink / FFF0 UART',
      serviceToken: 'fff0',
      rxPreferredTokens: <String>['fff1', 'fff2'],
      txPreferredTokens: <String>['fff2', 'fff1'],
    ),
    _KnownUartProfile(
      name: 'OBD / 18F0 UART',
      serviceToken: '18f0',
      rxPreferredTokens: <String>['2af0'],
      txPreferredTokens: <String>['2af1'],
    ),
    _KnownUartProfile(
      name: 'HM-10 / FFE0 UART',
      serviceToken: 'ffe0',
      rxPreferredTokens: <String>['ffe1'],
      txPreferredTokens: <String>['ffe1'],
    ),
    _KnownUartProfile(
      name: 'ISSC / Microchip Transparent UART',
      serviceToken: '49535343',
      rxPreferredTokens: <String>['1e4d', '49535343'],
      txPreferredTokens: <String>['8841', '49535343'],
    ),
    _KnownUartProfile(
      name: 'Nordic UART Service (NUS)',
      serviceToken: '6e400001',
      rxPreferredTokens: <String>['6e400003'],
      txPreferredTokens: <String>['6e400002'],
    ),
  ];

  /// Standard Bluetooth SIG system services that must NEVER be hijacked for UART RX/TX
  /// (e.g. Generic Attribute 0x1801 has 0x2A05 Service Changed with indicate=true).
  static const Set<String> _ignoredStandardServices = <String>{
    '1800', // Generic Access
    '1801', // Generic Attribute (contains 0x2A05 Service Changed!)
    '180a', // Device Information
    '180f', // Battery Service
  };

  /// Secondary Mode 01 PIDs rotated round-robin (1 per cycle, zero starvation).
  static const List<int> _secondaryPollPids = <int>[
    0x05, // ECT
    0x06, // STFT
    0x0E, // Ignition Timing Advance
    0x14, // O2 Sensor Voltage
    0x0F, // IAT
    0x07, // LTFT
    0x42, // ECU Control Module Voltage
    0x0D, // Vehicle Speed
    0x04, // Calculated Engine Load
    0x33, // Barometric Pressure
  ];

  BleConnectionState _state = BleConnectionState.disconnected;
  final StreamController<BleConnectionState> _stateController =
      StreamController<BleConnectionState>.broadcast();

  /// Stream broadcasting real-time connection state transitions.
  Stream<BleConnectionState> get stateStream => _stateController.stream;

  /// Current synchronous [BleConnectionState].
  BleConnectionState get currentState => _state;

  String? _lastError;

  /// Human-readable reason for the most recent connection failure, if any.
  String? get lastError => _lastError;

  final List<BleDiscoveredDevice> _discoveredDevices = [];

  /// Immutable list of discovered BLE devices from the current or latest scan.
  List<BleDiscoveredDevice> get discoveredDevices => List.unmodifiable(_discoveredDevices);

  final StreamController<List<BleDiscoveredDevice>> _deviceListController =
      StreamController<List<BleDiscoveredDevice>>.broadcast();

  /// Stream broadcasting updated lists of discovered BLE peripherals.
  Stream<List<BleDiscoveredDevice>> get deviceListStream => _deviceListController.stream;

  final StreamController<String> _dataStreamController =
      StreamController<String>.broadcast();

  /// Stream broadcasting incoming string chunks from the serial UART pipe.
  Stream<String> get dataStream => _dataStreamController.stream;

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _writeCharacteristic;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<bool>? _isScanningSubscription;
  final List<StreamSubscription<List<int>>> _notifySubscriptions = [];
  StreamSubscription<BluetoothConnectionState>? _deviceStateSubscription;

  Timer? _mockTimer;
  bool _isHardwarePollingActive = false;
  int _pollingGeneration = 0;

  // Serialized command queue & prompt synchronization state
  Future<void> _commandQueue = Future<void>.value();
  Completer<String>? _pendingCommandCompleter;
  final StringBuffer _commandResponseBuffer = StringBuffer();
  Future<void> Function(List<int> bytes)? _writeHandlerForTesting;

  // Negotiated ECU session state
  String _activeObdHeader = '7DF';
  String _activeProtocolCmd = 'ATSP6';
  bool _multiPidSupported = false;
  bool _ecuHandshakeVerified = false;
  final Set<int> _discoveredPids = <int>{};

  /// Whether multi-PID single-frame polling (`010B0C111`) was verified supported.
  @visibleForTesting
  bool get isMultiPidSupportedForTesting => _multiPidSupported;

  /// Active OBD-II CAN TX header locked during handshake (`7DF` or `7E0`).
  @visibleForTesting
  String get activeObdHeaderForTesting => _activeObdHeader;

  /// Active ELM327 protocol command locked during handshake (`ATSP6` or `ATSP0`).
  @visibleForTesting
  String get activeProtocolCmdForTesting => _activeProtocolCmd;

  /// Configures a simulated GATT write transport and connection state for unit tests.
  @visibleForTesting
  void configureTransportForTesting({
    required BleConnectionState state,
    Future<void> Function(List<int> bytes)? onWrite,
  }) {
    _writeHandlerForTesting = onWrite;
    _pendingCommandCompleter = null;
    _commandResponseBuffer.clear();
    _commandQueue = Future<void>.value();
    _discoveredPids.clear();
    _multiPidSupported = false;
    _ecuHandshakeVerified = false;
    _activeObdHeader = '7DF';
    _activeProtocolCmd = 'ATSP6';
    _lastError = null;
    _updateState(state);
  }

  /// Injects a raw incoming RX chunk into [dataStream] and command response parser for unit tests.
  @visibleForTesting
  void emitIncomingTextForTesting(String text) {
    _dataStreamController.add(text);
    _onDataReceived(text);
  }

  /// Exposes whether a command completer is currently awaiting prompt completion in tests.
  @visibleForTesting
  bool get hasPendingCommandForTesting => _pendingCommandCompleter != null;

  /// Runs the ELM327 initialization handshake against the configured test transport.
  @visibleForTesting
  Future<bool> runElm327InitSequenceForTesting() => _runElm327InitSequence();

  /// Executes a single hardware polling cycle against the configured test transport.
  @visibleForTesting
  Future<bool> runSinglePollCycleForTesting(int cycle) => _executePollCycle(cycle);

  void _updateState(BleConnectionState newState) {
    _state = newState;
    _stateController.add(newState);
  }

  /// Resolves paired RX (notify/indicate) and TX (write) characteristics strictly
  /// within the SAME GATT service, preferring known OBD-II UART profiles and
  /// skipping standard GAP/GATT/Device-Info services (preventing `0x1801:0x2A05` hijacking).
  static ResolvedUartEndpoints? resolveUartEndpoints(
    List<GattServiceDescriptor> services,
  ) {
    bool isIgnoredStandardService(String uuidLower) {
      final String compact = uuidLower.replaceAll('-', '');
      for (final String token in _ignoredStandardServices) {
        if (compact == token || compact.startsWith('0000$token')) {
          return true;
        }
      }
      return false;
    }

    int? findBestCharIndex(
      List<GattCharacteristicDescriptor> chars,
      List<String> preferredTokens,
      bool Function(GattCharacteristicDescriptor c) predicate, {
      int? avoidIndex,
    }) {
      for (final String token in preferredTokens) {
        for (int i = 0; i < chars.length; i++) {
          if (i == avoidIndex) continue;
          if (chars[i].uuid.toLowerCase().contains(token) && predicate(chars[i])) {
            return i;
          }
        }
      }
      for (int i = 0; i < chars.length; i++) {
        if (i == avoidIndex) continue;
        if (predicate(chars[i])) return i;
      }
      if (avoidIndex != null &&
          avoidIndex >= 0 &&
          avoidIndex < chars.length &&
          predicate(chars[avoidIndex])) {
        return avoidIndex;
      }
      return null;
    }

    // Pass 1: Match known OBD/BLE UART profiles in priority order within the same service
    for (final _KnownUartProfile profile in _knownUartProfiles) {
      for (int sIdx = 0; sIdx < services.length; sIdx++) {
        final GattServiceDescriptor svc = services[sIdx];
        if (!svc.uuid.toLowerCase().contains(profile.serviceToken)) continue;

        final int? rxIdx = findBestCharIndex(
          svc.characteristics,
          profile.rxPreferredTokens,
          (GattCharacteristicDescriptor c) => c.supportsRx,
        );
        final int? txIdx = findBestCharIndex(
          svc.characteristics,
          profile.txPreferredTokens,
          (GattCharacteristicDescriptor c) => c.supportsTx,
          avoidIndex: rxIdx,
        );
        if (rxIdx != null && txIdx != null) {
          return ResolvedUartEndpoints(
            serviceIndex: sIdx,
            rxIndex: rxIdx,
            txIndex: txIdx,
            profileName: profile.name,
          );
        }
      }
    }

    // Pass 2: Generic vendor fallback — skip standard system services and require
    // BOTH RX and TX inside the exact same service.
    for (int sIdx = 0; sIdx < services.length; sIdx++) {
      final GattServiceDescriptor svc = services[sIdx];
      if (isIgnoredStandardService(svc.uuid.toLowerCase())) continue;

      int? rxIdx;
      int? txIdx;
      for (int cIdx = 0; cIdx < svc.characteristics.length; cIdx++) {
        final GattCharacteristicDescriptor c = svc.characteristics[cIdx];
        if (c.supportsRx && rxIdx == null) {
          rxIdx = cIdx;
        }
        if (c.supportsTx && (txIdx == null || txIdx == rxIdx)) {
          txIdx = cIdx;
        }
      }
      if (rxIdx != null && txIdx != null) {
        return ResolvedUartEndpoints(
          serviceIndex: sIdx,
          rxIndex: rxIdx,
          txIndex: txIdx,
          profileName: 'Generic UART (${svc.uuid})',
        );
      }
    }

    return null;
  }

  /// Requests required runtime permissions for Bluetooth scanning and connectivity.
  Future<bool> requestPermissions() async {
    try {
      final Map<Permission, PermissionStatus> statuses = await <Permission>[
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      return statuses.values.every(
        (PermissionStatus status) => status.isGranted || status.isLimited,
      );
    } catch (exception) {
      return true; // Fallback in test/desktop environments without Android handler
    }
  }

  /// Checks whether a discovered peripheral matches known OBD-II scanner signatures.
  static bool checkIsObd(String id, String name, List<Guid> serviceUuids) {
    final String upperId = id.toUpperCase();
    final String lowerName = name.toLowerCase();

    if (upperId.contains('8C:DE:52:DF:42:C3')) return true;

    const List<String> obdKeywords = <String>[
      'nexas',
      'nexlink',
      'obd',
      'vlink',
      'v-link',
      'ios-vlink',
      'carista',
      'elm327',
      'viecar',
      'konnwei',
      'icar',
    ];

    for (final String keyword in obdKeywords) {
      if (lowerName.contains(keyword)) return true;
    }

    for (final Guid uuid in serviceUuids) {
      final String strUuid = uuid.str.toLowerCase();
      if (strUuid.contains('fff0') ||
          strUuid.contains('ffe0') ||
          strUuid.contains('18f0') ||
          strUuid.contains('49535343') ||
          strUuid.contains('6e400001')) {
        return true;
      }
    }

    return false;
  }

  void _sortDiscoveredDevices() {
    _discoveredDevices.sort((BleDiscoveredDevice a, BleDiscoveredDevice b) {
      // 1. Target NEXAS NexLink MAC or named NexLink always absolute first
      final bool aTarget = a.id.toUpperCase().contains('8C:DE:52:DF:42:C3') ||
          a.name.toUpperCase().contains('NEXAS') ||
          a.name.toUpperCase().contains('NEXLINK');
      final bool bTarget = b.id.toUpperCase().contains('8C:DE:52:DF:42:C3') ||
          b.name.toUpperCase().contains('NEXAS') ||
          b.name.toUpperCase().contains('NEXLINK');
      if (aTarget && !bTarget) return -1;
      if (!aTarget && bTarget) return 1;

      // 2. Other OBD devices next
      if (a.isObd && !b.isObd) return -1;
      if (!a.isObd && b.isObd) return 1;

      // 3. Named devices next
      final bool aNamed = a.name.isNotEmpty && a.name != 'Unknown BLE Device';
      final bool bNamed = b.name.isNotEmpty && b.name != 'Unknown BLE Device';
      if (aNamed && !bNamed) return -1;
      if (!aNamed && bNamed) return 1;

      // 4. Higher RSSI (stronger signal)
      return b.rssi.compareTo(a.rssi);
    });
  }

  /// Initiates a BLE peripheral scan searching for NexLink / OBD-II adapters.
  Future<void> startScan() async {
    await requestPermissions();
    _discoveredDevices.clear();

    // 1. Check system bonded / paired devices first
    try {
      final List<BluetoothDevice> bondedList = await FlutterBluePlus.bondedDevices;
      for (final BluetoothDevice bondedDevice in bondedList) {
        final String bondedId = bondedDevice.remoteId.str;
        String bondedName = bondedDevice.platformName;
        if (bondedName.isEmpty && bondedId.toUpperCase().contains('8C:DE:52:DF:42:C3')) {
          bondedName = 'NEXAS NexLink OBD2';
        }
        if (bondedName.isEmpty) {
          bondedName = 'Paired Bluetooth Device';
        }

        final bool isObd = checkIsObd(bondedId, bondedName, <Guid>[]);
        _discoveredDevices.add(
          BleDiscoveredDevice(
            id: bondedId,
            name: bondedName,
            rssi: -50,
            isObd: isObd,
            device: bondedDevice,
          ),
        );
      }
    } catch (exception) {
      // Ignore bonded query errors on unsupported platforms
    }

    _sortDiscoveredDevices();
    _deviceListController.add(List<BleDiscoveredDevice>.from(_discoveredDevices));
    _updateState(BleConnectionState.scanning);

    try {
      _scanSubscription?.cancel();
      _isScanningSubscription?.cancel();
      _isScanningSubscription = FlutterBluePlus.isScanning.listen((bool scanning) {
        if (!scanning && _state == BleConnectionState.scanning) {
          _updateState(BleConnectionState.disconnected);
        }
      });

      _scanSubscription = FlutterBluePlus.scanResults.listen((List<ScanResult> results) {
        for (final ScanResult scanResult in results) {
          final String deviceIdentifier = scanResult.device.remoteId.str;
          final int existingIndex = _discoveredDevices
              .indexWhere((BleDiscoveredDevice item) => item.id == deviceIdentifier);

          String name = scanResult.advertisementData.advName;
          if (name.isEmpty) {
            name = scanResult.device.platformName;
          }
          if (name.isEmpty && existingIndex >= 0) {
            final String previousName = _discoveredDevices[existingIndex].name;
            if (previousName.isNotEmpty && previousName != 'Unknown BLE Device') {
              name = previousName;
            }
          }
          if ((name.isEmpty || name == 'Unknown BLE Device') &&
              deviceIdentifier.toUpperCase().contains('8C:DE:52:DF:42:C3')) {
            name = 'NEXAS NexLink OBD2';
          }
          if (name.isEmpty) {
            name = 'Unknown BLE Device';
          }

          final bool isObd = checkIsObd(
            deviceIdentifier,
            name,
            scanResult.advertisementData.serviceUuids,
          );

          final BleDiscoveredDevice discoveredDevice = BleDiscoveredDevice(
            id: deviceIdentifier,
            name: name,
            rssi: scanResult.rssi,
            isObd: isObd,
            device: scanResult.device,
          );

          if (existingIndex >= 0) {
            _discoveredDevices[existingIndex] = discoveredDevice;
          } else {
            _discoveredDevices.add(discoveredDevice);
          }
        }
        _sortDiscoveredDevices();
        _deviceListController.add(List<BleDiscoveredDevice>.from(_discoveredDevices));
      });

      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 10),
        continuousUpdates: true,
        androidScanMode: AndroidScanMode.lowLatency,
        androidCheckLocationServices: false,
      );
    } catch (exception) {
      // Add simulated NexLink device if physical scan fails (e.g. mock/emulator)
      _discoveredDevices.add(
        BleDiscoveredDevice(
          id: '8C:DE:52:DF:42:C3',
          name: 'NEXAS NexLink (Mock/Sim)',
          rssi: -58,
          isObd: true,
        ),
      );
      _sortDiscoveredDevices();
      _deviceListController.add(List<BleDiscoveredDevice>.from(_discoveredDevices));
      if (_state == BleConnectionState.scanning) {
        _updateState(BleConnectionState.disconnected);
      }
    }
  }

  /// Terminates any active BLE scanning session.
  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (exception) {
      // Ignore background stop scan exceptions
    }
    _scanSubscription?.cancel();
    _scanSubscription = null;
    _isScanningSubscription?.cancel();
    _isScanningSubscription = null;
    if (_state == BleConnectionState.scanning) {
      _updateState(BleConnectionState.disconnected);
    }
  }

  /// Connects to a target [BleDiscoveredDevice], resolves same-service UART GATT
  /// endpoints, executes the ELM327 handshake, and starts live telemetry polling.
  ///
  /// Returns `true` when connected and ready, or `false` if connection failed.
  Future<bool> connectToDevice(BleDiscoveredDevice target) async {
    await stopScan();
    _lastError = null;
    _discoveredPids.clear();
    _multiPidSupported = false;
    _ecuHandshakeVerified = false;
    _activeObdHeader = '7DF';
    _activeProtocolCmd = 'ATSP6';
    _updateState(BleConnectionState.connecting);

    if (target.device == null) {
      // Simulated connection mode when hardware adapter is not physically discovered
      await Future<void>.delayed(const Duration(milliseconds: 600));
      _connectedDevice = null;
      _updateState(BleConnectionState.connected);
      _startMockDataStream();
      return true;
    }

    try {
      _connectedDevice = target.device;
      await _connectedDevice!.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 12),
      );

      // Listen for unexpected hardware disconnection
      _deviceStateSubscription?.cancel();
      _deviceStateSubscription =
          _connectedDevice!.connectionState.listen((BluetoothConnectionState connectionState) {
        if (connectionState == BluetoothConnectionState.disconnected &&
            _state == BleConnectionState.connected) {
          _dataStreamController.add('[SYSTEM] Hardware adapter disconnected.\r\n');
          disconnect();
        }
      });

      final List<BluetoothService> services = await _connectedDevice!.discoverServices();
      final List<GattServiceDescriptor> descriptors = services
          .map(
            (BluetoothService svc) => GattServiceDescriptor(
              uuid: svc.uuid.str,
              characteristics: svc.characteristics
                  .map(
                    (BluetoothCharacteristic c) => GattCharacteristicDescriptor(
                      uuid: c.uuid.str,
                      canNotify: c.properties.notify,
                      canIndicate: c.properties.indicate,
                      canWrite: c.properties.write,
                      canWriteWithoutResponse: c.properties.writeWithoutResponse,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList();

      final ResolvedUartEndpoints? resolved = resolveUartEndpoints(descriptors);
      if (resolved == null) {
        throw Exception('No compatible OBD-II BLE UART TX/RX service found on device.');
      }

      final BluetoothService matchedService = services[resolved.serviceIndex];
      final BluetoothCharacteristic rxCharacteristic =
          matchedService.characteristics[resolved.rxIndex];
      final BluetoothCharacteristic txCharacteristic =
          matchedService.characteristics[resolved.txIndex];

      _writeCharacteristic = txCharacteristic;

      // Subscribe exclusively to the resolved same-service RX characteristic
      await rxCharacteristic.setNotifyValue(true);
      final StreamSubscription<List<int>> notifySubscription =
          rxCharacteristic.onValueReceived.listen((List<int> value) {
        final String text = utf8.decode(value, allowMalformed: true);
        _dataStreamController.add(text);
        _onDataReceived(text);
      });
      _notifySubscriptions.add(notifySubscription);

      // Transition to connected BEFORE handshake so TelemetryEngine starts logging
      // from packet #1 (capturing full GATT profile & ELM327 handshake diagnostics!)
      _updateState(BleConnectionState.connected);

      _dataStreamController.add(
        '[SYSTEM] GATT Profile: ${resolved.profileName} '
        '(SVC=${matchedService.uuid.str}, TX=${txCharacteristic.uuid.str}, '
        'RX=${rxCharacteristic.uuid.str})\r\n',
      );

      // Execute ELM327 initialization handshake sequence
      await _runElm327InitSequence();

      // Start hardware polling loop for continuous live telemetry
      _startHardwarePollingLoop();
      return true;
    } catch (exception) {
      _lastError = exception.toString().replaceFirst('Exception: ', '');
      _dataStreamController.add('[SYSTEM] Connection error: $_lastError\r\n');
      await _cleanupConnection(targetState: BleConnectionState.error);
      return false;
    }
  }

  void _onDataReceived(String text) {
    _commandResponseBuffer.write(text);
    if (_commandResponseBuffer.toString().contains('>')) {
      if (_pendingCommandCompleter != null && !_pendingCommandCompleter!.isCompleted) {
        _pendingCommandCompleter!.complete(_commandResponseBuffer.toString());
      }
    }
  }

  Future<void> Function(List<int> bytes)? _resolveWriteFn() {
    if (_writeCharacteristic != null) {
      final BluetoothCharacteristic tx = _writeCharacteristic!;
      final bool preferWithoutResponse = tx.properties.writeWithoutResponse;
      return (List<int> bytes) async {
        try {
          await tx.write(bytes, withoutResponse: preferWithoutResponse);
        } catch (exception) {
          await tx.write(bytes, withoutResponse: !preferWithoutResponse);
        }
      };
    }
    if (_writeHandlerForTesting != null) {
      return _writeHandlerForTesting;
    }
    return null;
  }

  /// Sends a raw command string terminated by carriage return and awaits the `>` prompt.
  ///
  /// Serialized via an internal command mutex and equipped with desync-proof timeout
  /// recovery (sends ` \r` and drains any delayed `STOPPED >` prompt so subsequent
  /// commands never shift out of sync).
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) {
    final Completer<String> resultCompleter = Completer<String>();
    _commandQueue = _commandQueue.then((_) async {
      try {
        final String response = await _sendCommandSerialized(command, timeout: timeout);
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete(response);
        }
      } catch (e) {
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete('');
        }
      }
    });
    return resultCompleter.future;
  }

  Future<String> _sendCommandSerialized(
    String command, {
    required Duration timeout,
  }) async {
    if (_state != BleConnectionState.connected &&
        _state != BleConnectionState.connecting) {
      return '';
    }

    final Future<void> Function(List<int> bytes)? writeBytes = _resolveWriteFn();
    if (writeBytes == null) {
      _dataStreamController.add('>$command\rOK\r');
      return 'OK>';
    }

    _commandResponseBuffer.clear();
    final Completer<String> commandCompleter = Completer<String>();
    _pendingCommandCompleter = commandCompleter;
    bool timedOut = false;

    try {
      final List<int> bytes = utf8.encode('$command\r');
      await writeBytes(bytes);

      final String response = await commandCompleter.future.timeout(
        timeout,
        onTimeout: () {
          timedOut = true;
          if (_pendingCommandCompleter == commandCompleter) {
            _pendingCommandCompleter = null;
          }
          return _commandResponseBuffer.toString();
        },
      );

      // Desync-proof recovery: flush any in-flight ELM327 query on timeout and wait
      // briefly for the 'STOPPED >' prompt so the next command never reads stale bytes.
      if (timedOut &&
          (_state == BleConnectionState.connected ||
              _state == BleConnectionState.connecting)) {
        final Completer<String> drainCompleter = Completer<String>();
        _commandResponseBuffer.clear();
        _pendingCommandCompleter = drainCompleter;
        try {
          await writeBytes(utf8.encode(' \r'));
          await drainCompleter.future.timeout(
            const Duration(milliseconds: 400),
            onTimeout: () => '',
          );
        } catch (_) {
          // Ignore flush drain errors
        } finally {
          if (_pendingCommandCompleter == drainCompleter) {
            _pendingCommandCompleter = null;
          }
          _commandResponseBuffer.clear();
        }
      }

      return response;
    } catch (exception) {
      return '';
    } finally {
      if (_pendingCommandCompleter == commandCompleter) {
        _pendingCommandCompleter = null;
      }
    }
  }

  bool _hasValidPid00Response(String response) {
    final String compact =
        response.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (compact.contains('CANERROR') ||
        compact.contains('NODATA') ||
        compact.contains('UNABLETOCONNECT')) {
      return false;
    }
    return compact.contains('4100');
  }

  Future<bool> _pingAndRegisterPidBanks() async {
    // 1. Functional broadcast 0x7DF first
    await sendCommand('ATSH7DF', timeout: const Duration(milliseconds: 800));
    String pingResponse =
        await sendCommand('0100', timeout: const Duration(milliseconds: 2500));
    if (_hasValidPid00Response(pingResponse)) {
      _activeObdHeader = '7DF';
    } else {
      // 2. Direct physical Engine ECU address 0x7E0
      _dataStreamController.add(
        '[SYSTEM] 0x7DF unacknowledged. Trying physical ECU 0x7E0...\r\n',
      );
      await sendCommand('ATSH7E0', timeout: const Duration(milliseconds: 800));
      pingResponse =
          await sendCommand('0100', timeout: const Duration(milliseconds: 2500));
      if (_hasValidPid00Response(pingResponse)) {
        _activeObdHeader = '7E0';
      } else {
        return false;
      }
    }

    // Register 0100 supported PIDs
    final List<int> pids00 =
        Elm327Protocol.decodeSupportedPidsBitmask(0x00, pingResponse);
    for (final int pid in pids00) {
      _discoveredPids.add(pid);
      TelemetryEngine.instance.registerSupportedPid(pid);
    }

    // Query 0120 bank (Baro 0x33, etc.) if advertised
    if (pids00.contains(0x20)) {
      final String resp20 =
          await sendCommand('0120', timeout: const Duration(milliseconds: 1500));
      final List<int> pids20 =
          Elm327Protocol.decodeSupportedPidsBitmask(0x20, resp20);
      for (final int pid in pids20) {
        _discoveredPids.add(pid);
        TelemetryEngine.instance.registerSupportedPid(pid);
      }

      // Query 0140 bank (Control Module Voltage 0x42, etc.) if advertised
      if (pids20.contains(0x40)) {
        final String resp40 =
            await sendCommand('0140', timeout: const Duration(milliseconds: 1500));
        final List<int> pids40 =
            Elm327Protocol.decodeSupportedPidsBitmask(0x40, resp40);
        for (final int pid in pids40) {
          _discoveredPids.add(pid);
          TelemetryEngine.instance.registerSupportedPid(pid);
        }
      }
    }

    return true;
  }

  Future<bool> _runElm327InitSequence() async {
    _dataStreamController.add('[SYSTEM] Starting ELM327 protocol handshake...\r\n');

    // 1. Warm start & full reset to clear any sticky hardware/filter registers
    await sendCommand('ATWS', timeout: const Duration(milliseconds: 2000));
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final String atzResp =
        await sendCommand('ATZ', timeout: const Duration(milliseconds: 2500));
    await Future<void>.delayed(const Duration(milliseconds: 250));

    final String cleanAtz = atzResp.replaceAll(RegExp(r'[\r\n>]+'), ' ').trim();
    if (cleanAtz.isNotEmpty) {
      _dataStreamController.add('[SYSTEM] Adapter Reset: $cleanAtz\r\n');
    }

    // 2. Transceiver setup (matches proven Yamaha XSR155 ELM327 v2.2 sequence)
    await sendCommand('ATE0', timeout: const Duration(milliseconds: 1000));
    await sendCommand('ATL0', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATS0', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATSP6', timeout: const Duration(milliseconds: 1000));
    // Clear custom CAN receive filters AFTER protocol selection and enable auto-receive
    await sendCommand('ATCRA', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATAR', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATST32', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATAT1', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATCAF1', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATH1', timeout: const Duration(milliseconds: 800));

    // Read adapter supply battery voltage immediately
    final String batteryResponse =
        await sendCommand('ATRV', timeout: const Duration(milliseconds: 1000));
    final double? batteryVolts = Elm327Protocol.parseAtVoltage(batteryResponse);
    if (batteryVolts != null) {
      TelemetryEngine.instance.updateBatteryVoltage(batteryVolts);
      TelemetryEngine.instance.addLogLine(
        '[SYSTEM] ECU Battery Voltage: ${batteryVolts.toStringAsFixed(1)}V',
      );
    }

    // 3. Ping ECU under strict ISO 15765-4 CAN 11-bit 500kbps (ATSP6)
    _activeProtocolCmd = 'ATSP6';
    bool handshakeOk = await _pingAndRegisterPidBanks();

    // 4. Fallback to Automatic Protocol Detection (ATSP0) for non-CAN / 29-bit / K-Line ECUs
    if (!handshakeOk) {
      _dataStreamController.add(
        '[SYSTEM] ATSP6 (CAN 500k) unacknowledged. Falling back to ATSP0 (Auto Protocol)...\r\n',
      );
      _activeProtocolCmd = 'ATSP0';
      await sendCommand('ATSP0', timeout: const Duration(milliseconds: 1000));
      await sendCommand('ATCRA', timeout: const Duration(milliseconds: 800));
      await sendCommand('ATAR', timeout: const Duration(milliseconds: 800));
      handshakeOk = await _pingAndRegisterPidBanks();
    }

    _ecuHandshakeVerified = handshakeOk;

    if (handshakeOk) {
      _dataStreamController.add(
        '[SYSTEM] ECU Verified ($_activeProtocolCmd / 0x$_activeObdHeader). '
        'Discovered ${_discoveredPids.length} Mode 01 PIDs.\r\n',
      );

      // 5. Probe multi-PID single-frame support (01 0B 0C 11 1 -> 3x polling speed)
      final String multiResp =
          await sendCommand('010B0C111', timeout: const Duration(milliseconds: 1200));
      final Map<int, List<int>> multiDecoded =
          Elm327Protocol.parseMode01ResponseBytes(
        multiResp,
        expectedPids: const <int>{0x0B, 0x0C, 0x11},
      );
      if (multiDecoded.length >= 2) {
        _multiPidSupported = true;
        _dataStreamController.add(
          '[SYSTEM] Fast Multi-PID Mode active (010B0C111).\r\n',
        );
      }

      // 6. Immediate Key-ON snapshot so dashboard populates right away even with Engine OFF
      for (final int snapshotPid in <int>[0x0B, 0x0C, 0x11, 0x05, 0x0F, 0x33, 0x42]) {
        if (_discoveredPids.isEmpty || _discoveredPids.contains(snapshotPid)) {
          final String pidHex =
              snapshotPid.toRadixString(16).padLeft(2, '0').toUpperCase();
          await sendCommand('01$pidHex', timeout: const Duration(milliseconds: 1000));
        }
      }
    } else {
      _dataStreamController.add(
        '[SYSTEM] ECU did not reply to 0100 (Check Ignition Key ON & Kill Switch RUN). '
        'Polling loop will auto-retry.\r\n',
      );
    }

    return handshakeOk;
  }

  Future<void> _restoreObdQueryMode() async {
    _dataStreamController.add(
      '[SYSTEM] No ECU telemetry detected — running ATWS self-healing reset...\r\n',
    );
    await sendCommand('ATWS', timeout: const Duration(milliseconds: 1500));
    await sendCommand('ATE0', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATL0', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATS0', timeout: const Duration(milliseconds: 800));
    await sendCommand(_activeProtocolCmd, timeout: const Duration(milliseconds: 1000));
    await sendCommand('ATCRA', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATAR', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATST32', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATAT1', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATCAF1', timeout: const Duration(milliseconds: 800));
    await sendCommand('ATH1', timeout: const Duration(milliseconds: 800));
    final bool ok = await _pingAndRegisterPidBanks();
    if (ok) {
      _ecuHandshakeVerified = true;
      _dataStreamController.add(
        '[SYSTEM] Self-healing recovery succeeded on 0x$_activeObdHeader.\r\n',
      );
    }
  }

  Future<bool> _executePollCycle(int cycle) async {
    bool gotValidData = false;

    // 1. High-frequency core trio: MAP (010B), RPM (010C), TPS (0111)
    if (_multiPidSupported) {
      final String resp =
          await sendCommand('010B0C111', timeout: const Duration(milliseconds: 1000));
      final Map<int, List<int>> parsed = Elm327Protocol.parseMode01ResponseBytes(
        resp,
        expectedPids: const <int>{0x0B, 0x0C, 0x11},
      );
      if (parsed.isNotEmpty) {
        gotValidData = true;
      } else {
        // Fallback to single-PID queries if multi-PID returned NO DATA
        _multiPidSupported = false;
      }
    }

    if (!_multiPidSupported) {
      for (final String cmd in const <String>['010C', '0111', '010B']) {
        if (_state != BleConnectionState.connected) return gotValidData;
        final String resp =
            await sendCommand(cmd, timeout: const Duration(milliseconds: 1000));
        if (Elm327Protocol.parseMode01ResponseBytes(resp).isNotEmpty) {
          gotValidData = true;
        }
      }
    }

    // 2. Non-starving round-robin secondary PID (1 per cycle)
    if (_state == BleConnectionState.connected) {
      final List<int> eligibleSecondary = _discoveredPids.isEmpty
          ? _secondaryPollPids
          : _secondaryPollPids
              .where((int pid) => _discoveredPids.contains(pid))
              .toList();

      if (eligibleSecondary.isNotEmpty) {
        final int targetPid = eligibleSecondary[cycle % eligibleSecondary.length];
        final String pidHex =
            targetPid.toRadixString(16).padLeft(2, '0').toUpperCase();
        final String resp =
            await sendCommand('01$pidHex', timeout: const Duration(milliseconds: 1000));
        if (Elm327Protocol.parseMode01ResponseBytes(resp).isNotEmpty) {
          gotValidData = true;
        }
      }
    }

    // 3. Battery supply voltage via ATRV every 6 cycles (also acts as adapter keep-alive)
    if (_state == BleConnectionState.connected && cycle % 6 == 0) {
      final String atrv =
          await sendCommand('ATRV', timeout: const Duration(milliseconds: 800));
      final double? volts = Elm327Protocol.parseAtVoltage(atrv);
      if (volts != null) {
        TelemetryEngine.instance.updateBatteryVoltage(volts);
      }
    }

    return gotValidData;
  }

  void _startHardwarePollingLoop() {
    _isHardwarePollingActive = true;
    final int myGeneration = ++_pollingGeneration;
    int cycle = 0;
    int consecutiveNoData = 0;

    Future<void>.microtask(() async {
      while (_state == BleConnectionState.connected &&
          _isHardwarePollingActive &&
          myGeneration == _pollingGeneration) {
        cycle++;
        try {
          if (!_ecuHandshakeVerified && cycle % 4 == 1) {
            final bool recovered = await _pingAndRegisterPidBanks();
            if (recovered) {
              _ecuHandshakeVerified = true;
              consecutiveNoData = 0;
            }
          }

          final bool gotSample = await _executePollCycle(cycle);
          if (gotSample) {
            consecutiveNoData = 0;
          } else {
            consecutiveNoData++;
            if (consecutiveNoData == 4) {
              await _restoreObdQueryMode();
              consecutiveNoData = 0;
            }
          }

          await Future<void>.delayed(const Duration(milliseconds: 30));
        } catch (exception) {
          // Ignore transient single-cycle transport errors
        }
      }
    });
  }

  void _startMockDataStream() {
    _mockTimer?.cancel();
    int count = 0;

    // Register simulated metrics into TelemetryEngine
    TelemetryEngine.instance.registerDiscoveredMetric('rpm');
    TelemetryEngine.instance.registerDiscoveredMetric('tps');
    TelemetryEngine.instance.registerDiscoveredMetric('map');
    TelemetryEngine.instance.registerDiscoveredMetric('ve');
    TelemetryEngine.instance.registerDiscoveredMetric('ect');
    TelemetryEngine.instance.registerDiscoveredMetric('iat');
    TelemetryEngine.instance.registerDiscoveredMetric('baro');
    TelemetryEngine.instance.registerDiscoveredMetric('volt');
    TelemetryEngine.instance.registerDiscoveredMetric('vva');

    // Simulate initial handshake responses
    _dataStreamController.add('>ATZ\rELM327 v1.5\r');
    _dataStreamController.add('>ATE0\rOK\r');
    _dataStreamController.add('>ATL0\rOK\r');
    _dataStreamController.add('>ATH1\rOK\r');
    _dataStreamController.add('>ATSP6\rOK\r');

    _mockTimer = Timer.periodic(const Duration(milliseconds: 120), (Timer timer) {
      if (_state != BleConnectionState.connected) {
        timer.cancel();
        return;
      }
      count++;
      final double rpmValue = 1800.0 + ((count * 180) % 7600);
      final String rawRpmHex =
          ((rpmValue * 4).toInt()).toRadixString(16).padLeft(4, '0').toUpperCase();
      final String byte0 = rawRpmHex.substring(0, 2);
      final String byte1 = rawRpmHex.substring(2, 4);

      final double tpsPercentage = 12.0 + ((count % 50) * 1.6);
      final String rawTpsHex =
          ((tpsPercentage * 255) / 100).toInt().toRadixString(16).padLeft(2, '0').toUpperCase();

      final String can770 = '770 08 $byte0 $byte1 $rawTpsHex 00 00 00 00 00';
      _dataStreamController.add('$can770\r');

      if (count % 3 == 0) {
        final int mapKpa = 42 + ((count * 3) % 58);
        final String mapHex = mapKpa.toRadixString(16).padLeft(2, '0').toUpperCase();
        _dataStreamController.add('41 0B $mapHex\r');
      }

      if (count % 5 == 0) {
        const int ectValue = 84;
        final String ectHex = (ectValue + 40).toRadixString(16).padLeft(2, '0').toUpperCase();
        _dataStreamController.add('41 05 $ectHex\r');
      }

      if (count % 6 == 0) {
        const int iatValue = 35;
        final String iatHex = (iatValue + 40).toRadixString(16).padLeft(2, '0').toUpperCase();
        _dataStreamController.add('41 0F $iatHex\r');
      }

      if (count % 7 == 0) {
        final bool isVva = rpmValue >= 7400;
        _dataStreamController.add('212 04 ${isVva ? "01" : "00"} 00 00 00\r');
      }

      if (count % 8 == 0) {
        _dataStreamController.add('41 33 65\r'); // Baro 101 kPa
        _dataStreamController.add('41 42 30 20\r'); // Voltage 12.32V
      }
    });
  }

  Future<void> _cleanupConnection({
    required BleConnectionState targetState,
  }) async {
    _isHardwarePollingActive = false;
    _pollingGeneration++;
    _mockTimer?.cancel();
    _mockTimer = null;
    if (_pendingCommandCompleter != null && !_pendingCommandCompleter!.isCompleted) {
      _pendingCommandCompleter!.complete(_commandResponseBuffer.toString());
    }
    _pendingCommandCompleter = null;
    _commandResponseBuffer.clear();
    _deviceStateSubscription?.cancel();
    _deviceStateSubscription = null;

    for (final StreamSubscription<List<int>> subscription in _notifySubscriptions) {
      subscription.cancel();
    }
    _notifySubscriptions.clear();

    try {
      await _connectedDevice?.disconnect();
    } catch (exception) {
      // Ignore disconnect cleanup errors
    }
    _connectedDevice = null;
    _writeCharacteristic = null;
    _writeHandlerForTesting = null;
    _discoveredPids.clear();
    _multiPidSupported = false;
    _ecuHandshakeVerified = false;

    _updateState(targetState);
  }

  /// Terminates connection, cancels polling timers, and clears stream listeners.
  Future<void> disconnect() async {
    await _cleanupConnection(targetState: BleConnectionState.disconnected);
  }
}
