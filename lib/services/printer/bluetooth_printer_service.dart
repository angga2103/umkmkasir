import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/transaction.dart';
import 'premium_receipt_builder.dart';

class BluetoothPrinterService extends ChangeNotifier {
  bool _connected = false;
  bool _busy = false;
  String? _connectedMac;
  String? _connectedName;
  List<BluetoothInfo> _pairedDevices = const [];
  String? _lastError;

  bool get isConnected => _connected;
  bool get isBusy => _busy;
  String? get connectedMac => _connectedMac;
  String? get connectedName => _connectedName;
  List<BluetoothInfo> get pairedDevices => _pairedDevices;
  String? get lastError => _lastError;

  Future<bool> ensureBluetoothPermissions() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return true;

    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
      ].request();

      final connectGranted =
          statuses[Permission.bluetoothConnect]?.isGranted ?? false;
      final scanGranted = statuses[Permission.bluetoothScan]?.isGranted ?? false;
      if (connectGranted && scanGranted) return true;
    }

    return PrintBluetoothThermal.isPermissionBluetoothGranted;
  }

  Future<void> refreshStatus({String? savedMac, String? savedName}) async {
    try {
      _connected = await PrintBluetoothThermal.connectionStatus;
      if (_connected && _connectedMac == null && savedMac != null) {
        _connectedMac = savedMac;
        _connectedName = savedName;
      }
      if (!_connected) {
        _connectedMac = null;
        _connectedName = null;
      }
    } catch (_) {
      _connected = false;
    }
    notifyListeners();
  }

  Future<List<BluetoothInfo>> loadPairedDevices() async {
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      final granted = await ensureBluetoothPermissions();
      if (!granted) {
        throw StateError('Izin Bluetooth belum diberikan');
      }
      final enabled = await PrintBluetoothThermal.bluetoothEnabled;
      if (!enabled) {
        throw StateError('Bluetooth HP belum dinyalakan');
      }
      _pairedDevices = await PrintBluetoothThermal.pairedBluetooths;
      return _pairedDevices;
    } catch (e) {
      _lastError = e.toString();
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> connect({required String mac, String? name}) async {
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      final granted = await ensureBluetoothPermissions();
      if (!granted) {
        throw StateError('Izin Bluetooth belum diberikan');
      }
      final enabled = await PrintBluetoothThermal.bluetoothEnabled;
      if (!enabled) {
        throw StateError('Nyalakan Bluetooth terlebih dahulu');
      }
      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
      _connected = ok;
      if (ok) {
        _connectedMac = mac;
        _connectedName = name ?? mac;
      } else {
        throw StateError('Gagal terhubung ke printer ($mac)');
      }
      return ok;
    } catch (e) {
      _lastError = e.toString();
      _connected = false;
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    try {
      await PrintBluetoothThermal.disconnect;
    } finally {
      _connected = false;
      _connectedMac = null;
      _connectedName = null;
      notifyListeners();
    }
  }

  Future<void> _ensureConnected(AppSettings settings) async {
    final status = await PrintBluetoothThermal.connectionStatus;
    if (status) {
      _connected = true;
      return;
    }
    if (settings.printerMac.isNotEmpty) {
      final ok = await PrintBluetoothThermal.connect(
        macPrinterAddress: settings.printerMac,
      );
      if (ok) {
        _connected = true;
        _connectedMac = settings.printerMac;
        _connectedName = settings.printerName;
        notifyListeners();
        return;
      }
    }
    _connected = false;
    notifyListeners();
    throw StateError('Printer Bluetooth belum terhubung. Hubungkan di Pengaturan.');
  }

  Future<void> printSaleReceipt(
    TransactionRecord transaction,
    AppSettings settings,
  ) async {
    await _ensureConnected(settings);
    final bytes = await PremiumReceiptBuilder.buildSaleReceipt(
      transaction: transaction,
      settings: settings,
    );
    await _sendBytesChunked(bytes);
  }

  Future<void> printDebtReminder({
    required String customerName,
    required int amount,
    required AppSettings settings,
  }) async {
    await _ensureConnected(settings);
    final bytes = await PremiumReceiptBuilder.buildDebtReminderReceipt(
      customerName: customerName,
      amount: amount,
      settings: settings,
    );
    await _sendBytesChunked(bytes);
  }

  Future<void> printTestReceipt(AppSettings settings) async {
    final now = DateTime.now();
    final testTx = TransactionRecord(
      id: 'test${now.millisecondsSinceEpoch}',
      date: now.toIso8601String(),
      localDate:
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
      items: const [
        TransactionItem(
          productId: '1',
          productName: 'Kopi Susu Gula Aren',
          price: 18000,
          buyPrice: 9000,
          quantity: 2,
          subtotal: 36000,
        ),
        TransactionItem(
          productId: '2',
          productName: 'Indomie Goreng Spesial',
          price: 3500,
          buyPrice: 2800,
          quantity: 1,
          subtotal: 3500,
        ),
      ],
      subtotal: 39500,
      total: 39500,
      paymentMethod: PaymentMethod.cash,
      cashReceived: 50000,
      changeAmount: 10500,
      createdAt: now.toIso8601String(),
    );
    await printSaleReceipt(testTx, settings);
  }

  Future<void> _sendBytesChunked(List<int> bytes) async {
    // Send in 512-byte chunks for reliable throughput across affordable printers
    const chunkSize = 512;
    for (var i = 0; i < bytes.length; i += chunkSize) {
      final end = (i + chunkSize < bytes.length) ? i + chunkSize : bytes.length;
      final chunk = bytes.sublist(i, end);
      final ok = await PrintBluetoothThermal.writeBytes(chunk);
      if (!ok) {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        final retryOk = await PrintBluetoothThermal.writeBytes(chunk);
        if (!retryOk) {
          throw StateError('Gagal mengirim data ke printer Bluetooth');
        }
      }
      if (end < bytes.length) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    }
  }
}
