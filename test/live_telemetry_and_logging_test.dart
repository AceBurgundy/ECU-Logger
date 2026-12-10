// BLE = Bluetooth Low Energy
// GATT = Generic Attribute Profile
// ECU = Electronic Control Unit
// OBD = On-Board Diagnostics
// PID = Parameter Identification
// CAN = Controller Area Network
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecu_logger/models/remap_matrix.dart';
import 'package:ecu_logger/services/ble_service.dart';
import 'package:ecu_logger/services/elm327_protocol.dart';
import 'package:ecu_logger/services/file_logger_service.dart';
import 'package:ecu_logger/services/telemetry_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GATT UART Endpoint Pairing (Anti-0x1801 Hijacking)', () {
    test('Skips 0x1801:0x2A05 Service Changed and pairs FFE0/FFE1 cleanly', () {
      const List<GattServiceDescriptor> services = <GattServiceDescriptor>[
        GattServiceDescriptor(
          uuid: '00001800-0000-1000-8000-00805f9b34fb',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(uuid: '00002a00-0000-1000-8000-00805f9b34fb'),
          ],
        ),
        GattServiceDescriptor(
          uuid: '00001801-0000-1000-8000-00805f9b34fb',
          characteristics: <GattCharacteristicDescriptor>[
            // Service Changed has indicate=true — used to hijack RX!
            GattCharacteristicDescriptor(
              uuid: '00002a05-0000-1000-8000-00805f9b34fb',
              canIndicate: true,
            ),
          ],
        ),
        GattServiceDescriptor(
          uuid: '0000ffe0-0000-1000-8000-00805f9b34fb',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(
              uuid: '0000ffe1-0000-1000-8000-00805f9b34fb',
              canNotify: true,
              canWrite: true,
              canWriteWithoutResponse: true,
            ),
          ],
        ),
      ];

      final ResolvedUartEndpoints? resolved = BleService.resolveUartEndpoints(services);
      expect(resolved, isNotNull);
      expect(resolved!.serviceIndex, equals(2));
      expect(resolved.rxIndex, equals(0));
      expect(resolved.txIndex, equals(0));
      expect(resolved.profileName, contains('FFE0'));
    });

    test('Prefers FFF1 for RX and FFF2 for TX inside FFF0 even when FFF1 also supports write', () {
      const List<GattServiceDescriptor> services = <GattServiceDescriptor>[
        GattServiceDescriptor(
          uuid: '00001801-0000-1000-8000-00805f9b34fb',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(uuid: '00002a05', canIndicate: true),
          ],
        ),
        GattServiceDescriptor(
          uuid: '0000fff0-0000-1000-8000-00805f9b34fb',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(
              uuid: '0000fff1-0000-1000-8000-00805f9b34fb',
              canNotify: true,
              canWrite: true,
            ),
            GattCharacteristicDescriptor(
              uuid: '0000fff2-0000-1000-8000-00805f9b34fb',
              canWrite: true,
              canWriteWithoutResponse: true,
            ),
          ],
        ),
      ];

      final ResolvedUartEndpoints? resolved = BleService.resolveUartEndpoints(services);
      expect(resolved, isNotNull);
      expect(resolved!.serviceIndex, equals(1));
      expect(resolved.rxIndex, equals(0)); // FFF1
      expect(resolved.txIndex, equals(1)); // FFF2
    });

    test('Pairs 18F0 (2AF0/2AF1) and Nordic NUS (6E400003/6E400002) accurately', () {
      const List<GattServiceDescriptor> services18F0 = <GattServiceDescriptor>[
        GattServiceDescriptor(
          uuid: '1801',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(uuid: '2a05', canIndicate: true),
          ],
        ),
        GattServiceDescriptor(
          uuid: '000018f0-0000-1000-8000-00805f9b34fb',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(uuid: '2af0', canNotify: true),
            GattCharacteristicDescriptor(uuid: '2af1', canWriteWithoutResponse: true),
          ],
        ),
      ];
      final ResolvedUartEndpoints? r1 = BleService.resolveUartEndpoints(services18F0);
      expect(r1, isNotNull);
      expect(r1!.serviceIndex, equals(1));
      expect(r1.rxIndex, equals(0));
      expect(r1.txIndex, equals(1));

      const List<GattServiceDescriptor> servicesNus = <GattServiceDescriptor>[
        GattServiceDescriptor(
          uuid: '6e400001-b5a3-f393-e0a9-e50e24dcca9e',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(uuid: '6e400002-b5a3-f393-e0a9-e50e24dcca9e', canWrite: true),
            GattCharacteristicDescriptor(uuid: '6e400003-b5a3-f393-e0a9-e50e24dcca9e', canNotify: true),
          ],
        ),
      ];
      final ResolvedUartEndpoints? r2 = BleService.resolveUartEndpoints(servicesNus);
      expect(r2, isNotNull);
      expect(r2!.rxIndex, equals(1));
      expect(r2.txIndex, equals(0));
    });

    test('Generic fallback skips 0x1801 and never pairs RX and TX across different services', () {
      const List<GattServiceDescriptor> splitServices = <GattServiceDescriptor>[
        GattServiceDescriptor(
          uuid: '1801',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(uuid: '2a05', canIndicate: true),
          ],
        ),
        GattServiceDescriptor(
          uuid: 'aaaa',
          characteristics: <GattCharacteristicDescriptor>[
            GattCharacteristicDescriptor(uuid: 'aa01', canWrite: true),
          ],
        ),
      ];
      expect(BleService.resolveUartEndpoints(splitServices), isNull);
    });
  });

  group('ELM327 Multi-PID Parsing & Collision Resistance', () {
    test('Decodes multi-PID single-frame response (MAP + RPM + TPS) completely', () {
      final Map<int, List<int>> parsed =
          Elm327Protocol.parseMode01ResponseBytes('7E8 07 41 0B 3A 0C 20 F0 11 22');
      expect(parsed.keys, containsAll(<int>[0x0B, 0x0C, 0x11]));
      expect(parsed[0x0B], equals(<int>[0x3A])); // 58 kPa
      expect(parsed[0x0C], equals(<int>[0x20, 0xF0])); // 2108 RPM
      expect(parsed[0x11], equals(<int>[0x22])); // 13.33%
    });

    test('Rejects non-OBD CAN broadcast containing accidental 410C bytes', () {
      final Map<int, List<int>> parsed =
          Elm327Protocol.parseMode01ResponseBytes('750 00 41 0C 1F 40 00 00 00');
      expect(parsed, isEmpty);
    });

    test('parseAtVoltage supports both integer and decimal voltages', () {
      expect(Elm327Protocol.parseAtVoltage('12V'), equals(12.0));
      expect(Elm327Protocol.parseAtVoltage('14.04 V'), equals(14.04));
    });
  });

  group('Desync-Proof Command Queue & Full XSR155 Handshake + Live Telemetry + Logging', () {
    test('Timeout recovery sends flush CR and prevents desyncing next command', () async {
      final BleService ble = BleService.instance;
      final List<String> written = <String>[];

      ble.configureTransportForTesting(
        state: BleConnectionState.connected,
        onWrite: (List<int> bytes) async {
          final String cmd = utf8.decode(bytes);
          written.add(cmd);
          if (cmd == ' \r') {
            Future<void>.microtask(() => ble.emitIncomingTextForTesting('STOPPED\r>'));
          } else if (cmd == '0111\r') {
            Future<void>.microtask(() => ble.emitIncomingTextForTesting('7E803411122\r>'));
          }
        },
      );

      // 010D never replies -> times out and triggers ' \r' flush drain
      final String timedOut = await ble.sendCommand(
        '010D',
        timeout: const Duration(milliseconds: 80),
      );
      expect(timedOut, isEmpty);
      expect(written, contains(' \r'));

      // Next command gets its own clean 0111 response (NOT stale STOPPED!)
      final String nextResp = await ble.sendCommand(
        '0111',
        timeout: const Duration(milliseconds: 300),
      );
      expect(nextResp, contains('411122'));

      await ble.disconnect();
    });

    test('Full Yamaha XSR155 (124A3040U) handshake + live polling populates TelemetryEngine & saves logs',
        () async {
      final Directory tempDir = await Directory.systemTemp.createTemp('xsr155_e2e_');
      addTearDown(() async {
        await FileLoggerService.instance.stopSession();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await FileLoggerService.instance.setCustomLogDirectory(tempDir.path);
      final TelemetryEngine engine = TelemetryEngine.instance;
      final BleService ble = BleService.instance;
      final List<String> sentCommands = <String>[];

      ble.configureTransportForTesting(
        state: BleConnectionState.connected,
        onWrite: (List<int> bytes) async {
          final String cmd = utf8.decode(bytes).trim().toUpperCase();
          sentCommands.add(cmd);
          String reply = 'OK\r>';
          switch (cmd) {
            case 'ATWS':
            case 'ATZ':
              reply = 'ELM327 v2.2\r>';
              break;
            case 'ATRV':
              reply = '14.0V\r>';
              break;
            case '0100':
              // Exact XSR155 supported PIDs 01..20 (includes 04,05,06,07,0B,0C,0D,0E,0F,11,13,14,20)
              reply = '7E8064100BE3FB813\r>';
              break;
            case '0120':
              // Supports 0x21, 0x33 (Baro), and 0x40
              reply = '7E806412080002001\r>';
              break;
            case '0140':
              // Supports 0x42 (ECU Voltage)
              reply = '7E806414040000000\r>';
              break;
            case '010B0C111':
              // Live idle XSR155 multi-PID: MAP=58 (0x3A), RPM=2108 (0x20F0), TPS=13.3% (0x22)
              reply = '7E807410B3A0C20F01122\r>';
              break;
            case '010B':
              reply = '7E803410B3A\r>';
              break;
            case '010C':
              reply = '7E804410C20F0\r>';
              break;
            case '0111':
              reply = '7E803411122\r>';
              break;
            case '0105':
              reply = '7E80341054D\r>'; // 77 - 40 = 37 C
              break;
            case '010F':
              // Prompt-terminated without \r to verify delimiter handling
              reply = '7E803410F4C>'; // 76 - 40 = 36 C
              break;
            case '0133':
              reply = '7E803413365\r>'; // 101 kPa
              break;
            case '0142':
              reply = '7E804414236D8\r>'; // 14.040 V
              break;
            case '0106':
              reply = '7E803410680\r>'; // 0.0%
              break;
          }
          Future<void>.microtask(() => ble.emitIncomingTextForTesting(reply));
        },
      );

      // Give TelemetryEngine state listener a tick to start the session
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final bool ok = await ble.runElm327InitSequenceForTesting();
      expect(ok, isTrue);
      expect(ble.activeProtocolCmdForTesting, equals('ATSP6'));
      expect(ble.activeObdHeaderForTesting, equals('7DF'));
      expect(ble.isMultiPidSupportedForTesting, isTrue);

      // Verify ATCRA and ATAR come AFTER ATSP6
      final int idxSp6 = sentCommands.indexOf('ATSP6');
      final int idxCra = sentCommands.indexOf('ATCRA');
      final int idxAr = sentCommands.indexOf('ATAR');
      expect(idxSp6, greaterThan(-1));
      expect(idxCra, greaterThan(idxSp6));
      expect(idxAr, greaterThan(idxCra));

      // Execute a live polling cycle
      final bool polled = await ble.runSinglePollCycleForTesting(1);
      expect(polled, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Live TelemetryEngine snapshot must contain real decoded values!
      expect(engine.currentData.rpm, equals(2108.0));
      expect(engine.currentData.mapKpa, equals(58.0));
      expect(engine.currentData.tps, closeTo(13.33, 0.1));
      expect(engine.currentData.ectC, equals(37.0));
      expect(engine.currentData.iatC, equals(36.0));
      expect(engine.currentData.baroKpa, equals(101.0));
      expect(engine.currentData.batteryVoltage, closeTo(14.04, 0.05));
      expect(engine.currentData.veCorrected, greaterThan(50.0));
      expect(engine.supportedMetricIds, containsAll(<String>['rpm', 'tps', 'map', 'ect', 'baro', 'volt']));

      // Disconnect cleanly -> flushes raw CAN, telemetry CSV, and remap matrix JSON!
      await ble.disconnect();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final List<FileSystemEntity> files = tempDir.listSync();
      final File rawFile = files.whereType<File>().firstWhere((File f) => f.path.contains('raw_can_'));
      final File csvFile = files.whereType<File>().firstWhere((File f) => f.path.contains('telemetry_'));
      final File matrixFile = files.whereType<File>().firstWhere((File f) => f.path.contains('remap_matrix_'));

      expect(await rawFile.readAsString(), contains('7E807410B3A0C20F01122'));
      final List<String> csvLines = (await csvFile.readAsString()).trim().split('\n');
      expect(csvLines.length, greaterThan(2));
      expect(csvLines.last, contains('2108.0'));
      expect(await matrixFile.readAsString(), contains('low_cam_matrix'));
    });

    test('Falls back to ATSP0 and physical 0x7E0 when ATSP6 / 0x7DF return NO DATA', () async {
      final BleService ble = BleService.instance;
      String currentProto = 'ATSP6';
      String currentHeader = '7DF';

      ble.configureTransportForTesting(
        state: BleConnectionState.connected,
        onWrite: (List<int> bytes) async {
          final String cmd = utf8.decode(bytes).trim().toUpperCase();
          String reply = 'OK\r>';
          if (cmd.startsWith('ATSP')) {
            currentProto = cmd;
          } else if (cmd.startsWith('ATSH')) {
            currentHeader = cmd.substring(4);
          } else if (cmd == '0100') {
            if (currentProto == 'ATSP0' && currentHeader == '7E0') {
              reply = '7E8 06 41 00 98 3B 80 10\r>';
            } else {
              reply = 'NO DATA\r>';
            }
          }
          Future<void>.microtask(() => ble.emitIncomingTextForTesting(reply));
        },
      );

      final bool ok = await ble.runElm327InitSequenceForTesting();
      expect(ok, isTrue);
      expect(ble.activeProtocolCmdForTesting, equals('ATSP0'));
      expect(ble.activeObdHeaderForTesting, equals('7E0'));

      await ble.disconnect();
    });
  });

  group('FileLoggerService Unwritable Path Fallback', () {
    test('Automatically falls back to writable directory when requested path is blocked', () async {
      final FileLoggerService logger = FileLoggerService.instance;
      // Invalid/unwritable path on Windows & Unix (contains illegal null/reserved characters or non-existent drive)
      final String? resolvedPath = await logger.startSession(
        explicitDirectoryPath: Platform.isWindows
            ? 'Z:\\__nonexistent_blocked_drive__\\ecu_logs'
            : '/proc/1/__blocked_ecu_logs__',
      );

      expect(resolvedPath, isNotNull);
      expect(logger.isLogging, isTrue);
      expect(logger.usedFallbackDirectory, isTrue);
      expect(logger.lastStorageWarning, isNotNull);

      logger.logRawCan('7E8 04 41 0C 20 F0');
      logger.logTelemetryRow(
        rpm: 2108.0,
        tps: 13.3,
        mapKpa: 58.0,
        ectC: 37.0,
        iatC: 36.0,
        stft: 0.0,
        ltft: -10.94,
        veDensity: 54.0,
        veCorrected: 48.1,
        isVvaActive: false,
      );
      await logger.stopSession(RemapMatrix());

      final Directory activeDir = Directory(resolvedPath!);
      expect(await activeDir.exists(), isTrue);
      final List<String> names = activeDir
          .listSync()
          .map((FileSystemEntity e) => e.uri.pathSegments.last)
          .toList();
      expect(names.any((String n) => n.startsWith('raw_can_')), isTrue);
      expect(names.any((String n) => n.startsWith('telemetry_')), isTrue);
      expect(names.any((String n) => n.startsWith('remap_matrix_')), isTrue);
    });

    test('Concurrent startSession() calls coalesce without duplicating CSV/raw headers', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp('ecu_coalesce_');
      addTearDown(() async {
        await FileLoggerService.instance.stopSession();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final FileLoggerService logger = FileLoggerService.instance;
      await logger.setCustomLogDirectory(tempDir.path);
      final List<String?> results = await Future.wait<String?>(<Future<String?>>[
        logger.startSession(),
        logger.startSession(),
      ]);
      expect(results[0], equals(tempDir.path));
      expect(results[1], equals(tempDir.path));
      await logger.stopSession(RemapMatrix());

      final File csvFile = tempDir
          .listSync()
          .whereType<File>()
          .firstWhere((File f) => f.path.contains('telemetry_'));
      final List<String> lines = (await csvFile.readAsString()).trim().split('\n');
      expect(lines.length, equals(1));
    });
  });
}
