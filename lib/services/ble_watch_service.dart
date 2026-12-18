import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Standard & custom BLE UUIDs matching the NeroBand LILYGO T-Watch (ESP32-S3) sketch.
class NeroBleUuids {
  static const String serviceUuid = '4fafc201-1fb5-459e-8fcc-c5c9c331914b';
  static const String telemetryCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a8';
  static const String commandCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a9';

  // Standard GATT services supported by most BLE wearables
  static const String heartRateService = '180d';
  static const String heartRateMeasurement = '2a37';
  static const String batteryService = '180f';
  static const String batteryLevel = '2a19';
}

enum WatchConnectionState { disconnected, connecting, connected, simulator }

class BleTelemetry {
  final int? heartRate;
  final int? spo2;
  final int? steps;
  final int? sleepMinutes;
  final int? battery;

  const BleTelemetry({
    this.heartRate,
    this.spo2,
    this.steps,
    this.sleepMinutes,
    this.battery,
  });
}

/// Manages Bluetooth Low Energy communication with the LILYGO T-Watch.
class BleWatchService {
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _commandChar;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  final List<StreamSubscription<List<int>>> _notifySubs = [];

  final _scanResultsController = StreamController<List<ScanResult>>.broadcast();
  final _telemetryController = StreamController<BleTelemetry>.broadcast();
  final _stateController = StreamController<WatchConnectionState>.broadcast();

  Stream<List<ScanResult>> get scanResults => _scanResultsController.stream;
  Stream<BleTelemetry> get telemetryStream => _telemetryController.stream;
  Stream<WatchConnectionState> get stateStream => _stateController.stream;

  String? get connectedDeviceName => _connectedDevice?.platformName;
  bool get isConnected => _connectedDevice != null;

  Future<void> startScan({Duration timeout = const Duration(seconds: 8)}) async {
    try {
      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        final named = results
            .where((r) =>
                r.device.platformName.isNotEmpty ||
                r.advertisementData.advName.isNotEmpty)
            .toList();
        _scanResultsController.add(named);
      });
      await FlutterBluePlus.startScan(timeout: timeout);
    } catch (_) {
      _scanResultsController.add(const []);
    }
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  Future<bool> connect(BluetoothDevice device) async {
    try {
      await stopScan();
      _stateController.add(WatchConnectionState.connecting);
      await device.connect(
        timeout: const Duration(seconds: 12),
        autoConnect: false,
      );
      _connectedDevice = device;

      await _connSub?.cancel();
      _connSub = device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _cleanupConnection();
          _stateController.add(WatchConnectionState.disconnected);
        }
      });

      await _discoverAndSubscribe(device);
      _stateController.add(WatchConnectionState.connected);
      return true;
    } catch (_) {
      _cleanupConnection();
      _stateController.add(WatchConnectionState.disconnected);
      return false;
    }
  }

  Future<void> _discoverAndSubscribe(BluetoothDevice device) async {
    final services = await device.discoverServices();
    for (final service in services) {
      final sUuid = service.uuid.toString().toLowerCase();
      for (final char in service.characteristics) {
        final cUuid = char.uuid.toString().toLowerCase();

        // Custom NeroBand JSON telemetry: {"hr":76,"spo2":98,"steps":6420,"sleep":440,"bat":82}
        if (sUuid == NeroBleUuids.serviceUuid &&
            cUuid == NeroBleUuids.telemetryCharUuid) {
          await _subscribe(char, _parseCustomJson);
        }

        // Custom NeroBand vibration command characteristic
        if (sUuid == NeroBleUuids.serviceUuid &&
            cUuid == NeroBleUuids.commandCharUuid) {
          _commandChar = char;
        }

        // Standard Heart Rate Measurement
        if (sUuid.contains(NeroBleUuids.heartRateService) &&
            cUuid.contains(NeroBleUuids.heartRateMeasurement)) {
          await _subscribe(char, _parseStandardHeartRate);
        }

        // Standard Battery Level
        if (sUuid.contains(NeroBleUuids.batteryService) &&
            cUuid.contains(NeroBleUuids.batteryLevel)) {
          try {
            final val = await char.read();
            if (val.isNotEmpty) {
              _telemetryController.add(BleTelemetry(battery: val[0]));
            }
          } catch (_) {}
          await _subscribe(char, (bytes) {
            if (bytes.isNotEmpty) {
              _telemetryController.add(BleTelemetry(battery: bytes[0]));
            }
          });
        }
      }
    }
  }

  Future<void> _subscribe(
    BluetoothCharacteristic char,
    void Function(List<int>) handler,
  ) async {
    try {
      if (char.properties.notify || char.properties.indicate) {
        await char.setNotifyValue(true);
        _notifySubs.add(char.onValueReceived.listen(handler));
      }
    } catch (_) {}
  }

  void _parseCustomJson(List<int> bytes) {
    try {
      final raw = utf8.decode(bytes);
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _telemetryController.add(
        BleTelemetry(
          heartRate: (map['hr'] as num?)?.toInt(),
          spo2: (map['spo2'] as num?)?.toInt(),
          steps: (map['steps'] as num?)?.toInt(),
          sleepMinutes: (map['sleep'] as num?)?.toInt(),
          battery: (map['bat'] as num?)?.toInt(),
        ),
      );
    } catch (_) {}
  }

  void _parseStandardHeartRate(List<int> bytes) {
    if (bytes.length < 2) return;
    final isUint16 = (bytes[0] & 0x01) != 0;
    final hr = isUint16 && bytes.length >= 3
        ? bytes[1] | (bytes[2] << 8)
        : bytes[1];
    if (hr > 30 && hr < 230) {
      _telemetryController.add(BleTelemetry(heartRate: hr));
    }
  }

  Future<bool> sendVibrateCommand({String pattern = 'VIBRATE'}) async {
    final char = _commandChar;
    if (char == null || _connectedDevice == null) return false;
    try {
      await char.write(utf8.encode(pattern), withoutResponse: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> disconnect() async {
    try {
      await _connectedDevice?.disconnect();
    } catch (_) {}
    _cleanupConnection();
    _stateController.add(WatchConnectionState.disconnected);
  }

  void _cleanupConnection() {
    for (final s in _notifySubs) {
      s.cancel();
    }
    _notifySubs.clear();
    _connSub?.cancel();
    _connSub = null;
    _commandChar = null;
    _connectedDevice = null;
  }

  void dispose() {
    _scanSub?.cancel();
    _cleanupConnection();
    _scanResultsController.close();
    _telemetryController.close();
    _stateController.close();
  }
}
