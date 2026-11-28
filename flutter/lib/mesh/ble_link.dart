// Bluetooth-Anbindung an das Meshtastic-Gerät (übernommen aus MeshTAK, flutter/lib/mesh/ble_link.dart).
// damit sie sich später austauschen lässt (flutter_blue_ultra = freie Fortführung von flutter_blue_plus 1.x).
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_blue_ultra/flutter_blue_ultra.dart';

import '../protokoll.dart';
import 'meshtastic.dart';

class FoundRadio {
  final BluetoothDevice device;
  final String name;
  final int rssi;
  FoundRadio(this.device, this.name, this.rssi);
  String get id => device.remoteId.str;
}

class BleLink {
  final BluetoothDevice device;
  late BluetoothCharacteristic _to, _from, _num;
  StreamSubscription? _notifySub, _stateSub;
  BleLink._(this.device);

  static Stream<List<FoundRadio>> scan({Duration timeout = const Duration(seconds: 12)}) {
    FlutterBlueUltra.startScan(withServices: [Guid(bleService)], timeout: timeout);
    return FlutterBlueUltra.scanResults.map((rs) => rs
        .map((r) => FoundRadio(r.device, r.advertisementData.advName.isNotEmpty ? r.advertisementData.advName : r.device.platformName, r.rssi))
        .toList());
  }

  static Future<void> stopScan() => FlutterBlueUltra.stopScan();

  /// Verbindet, sucht die Meshtastic-Eigenschaften und meldet neue Pakete (fromNum) über [onData].
  static Future<BleLink> connect(BluetoothDevice dev, {required void Function() onData, required void Function() onGone}) async {
    final l = BleLink._(dev);
    protokoll('Verbinde mit ${dev.platformName} (${dev.remoteId})');
    await dev.connect(autoConnect: false, timeout: const Duration(seconds: 20));
    if (Platform.isAndroid) {
      try {
        await dev.requestMtu(512);
      } catch (e) {
        protokoll('MTU 512 nicht möglich: $e');
      }
    }
    final svcs = await dev.discoverServices();
    final s = svcs.firstWhere((s) => s.uuid == Guid(bleService), orElse: () => throw StateError('Kein Meshtastic-Dienst auf diesem Gerät'));
    BluetoothCharacteristic c(String u) => s.characteristics.firstWhere((c) => c.uuid == Guid(u), orElse: () => throw StateError('Eigenschaft $u fehlt'));
    l._to = c(bleToRadio);
    l._from = c(bleFromRadio);
    l._num = c(bleFromNum);
    l._stateSub = dev.connectionState.listen((st) {
      protokoll('Verbindungszustand: ${st.name}');
      if (st == BluetoothConnectionState.disconnected) onGone();
    });
    await l._num.setNotifyValue(true);
    l._notifySub = l._num.onValueReceived.listen((_) => onData());
    return l;
  }

  Future<List<int>> read() => _from.read();
  Future<void> write(List<int> bytes) => _to.write(bytes, withoutResponse: false);

  Future<void> close() async {
    await _notifySub?.cancel();
    await _stateSub?.cancel();
    try {
      await device.disconnect();
    } catch (_) {}
  }
}
