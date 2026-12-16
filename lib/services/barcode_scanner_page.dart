import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

class BarcodeScanFeedback {
  const BarcodeScanFeedback({required this.accepted, required this.message});

  final bool accepted;
  final String message;
}

class BarcodeScanValidation {
  BarcodeScanValidation._();

  static bool isValidCode(String? raw) {
    if (raw == null) return false;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 128) return false;
    // Reject control characters
    return !RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed);
  }
}

class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({
    super.key,
    this.title = 'Scan Barcode Produk',
    this.continuousMode = false,
    this.onContinuousScan,
  });

  final String title;

  /// When true, stays open after scanning so cashier can scan multiple items.
  final bool continuousMode;
  final BarcodeScanFeedback Function(String code)? onContinuousScan;

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage>
    with WidgetsBindingObserver {
  MobileScannerController? _controller;
  PermissionStatus _permissionStatus = PermissionStatus.denied;
  bool _checkingPermission = true;
  bool _starting = false;
  bool _isDisposed = false;
  String? _initError;

  String? _lastScannedCode;
  DateTime? _lastScannedAt;
  BarcodeScanFeedback? _feedback;
  Timer? _feedbackTimer;

  static const Duration _scanCooldown = Duration(milliseconds: 1500);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initScannerFlow();
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _feedbackTimer?.cancel();
    unawaited(_disposeController());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final ctrl = _controller;
    if (ctrl == null || !_permissionStatus.isGranted || _isDisposed) return;

    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        unawaited(ctrl.stop());
      case AppLifecycleState.resumed:
        unawaited(_safeStart(ctrl));
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _disposeController() async {
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      try {
        await ctrl.stop();
      } catch (_) {}
      try {
        await ctrl.dispose();
      } catch (_) {}
    }
  }

  Future<void> _initScannerFlow() async {
    if (!mounted) return;
    setState(() {
      _checkingPermission = true;
      _initError = null;
    });

    try {
      var status = await Permission.camera.status;
      if (!status.isGranted && !status.isPermanentlyDenied) {
        status = await Permission.camera.request();
      }
      if (!mounted || _isDisposed) return;

      _permissionStatus = status;
      _checkingPermission = false;

      if (!status.isGranted) {
        setState(() {});
        return;
      }

      await _disposeController();
      final ctrl = MobileScannerController(
        autoStart: false,
        detectionSpeed: DetectionSpeed.normal,
        detectionTimeoutMs: 400,
      );
      _controller = ctrl;
      setState(() {});
      await _safeStart(ctrl);
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _checkingPermission = false;
        _initError = 'Gagal mempersiapkan kamera: $e';
      });
    }
  }

  Future<void> _safeStart(MobileScannerController ctrl) async {
    if (_starting || _isDisposed) return;
    _starting = true;
    try {
      await ctrl.start();
      if (mounted && !_isDisposed) {
        setState(() => _initError = null);
      }
    } catch (e) {
      if (mounted && !_isDisposed) {
        setState(() => _initError = 'Kamera gagal dijalankan: $e');
      }
    } finally {
      _starting = false;
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isDisposed || !mounted) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (!BarcodeScanValidation.isValidCode(raw)) continue;
      final code = raw!;

      final now = DateTime.now();
      if (_lastScannedCode == code &&
          _lastScannedAt != null &&
          now.difference(_lastScannedAt!) < _scanCooldown) {
        return;
      }
      _lastScannedCode = code;
      _lastScannedAt = now;

      if (!widget.continuousMode) {
        Navigator.of(context).pop(code);
        return;
      }

      final result = widget.onContinuousScan?.call(code) ??
          BarcodeScanFeedback(accepted: true, message: 'Barcode: $code');
      _showInlineFeedback(result);
      return;
    }
  }

  void _showInlineFeedback(BarcodeScanFeedback fb) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = fb);
    _feedbackTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  Future<void> _openManualInput() async {
    final ctrl = TextEditingController();
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Input Barcode Manual'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          decoration: const InputDecoration(
            labelText: 'Kode Barcode',
            hintText: 'Contoh: 8999999900001',
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Gunakan'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (entered == null || !BarcodeScanValidation.isValidCode(entered) || !mounted) {
      return;
    }
    if (!widget.continuousMode) {
      Navigator.of(context).pop(entered);
    } else {
      final res = widget.onContinuousScan?.call(entered) ??
          BarcodeScanFeedback(accepted: true, message: 'Barcode: $entered');
      _showInlineFeedback(res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.keyboard_alt_outlined),
            tooltip: 'Input Manual',
            onPressed: _openManualInput,
          ),
          if (ctrl != null && _permissionStatus.isGranted) ...[
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: ctrl,
              builder: (_, state, child) {
                final unavailable = state.torchState == TorchState.unavailable;
                final on = state.torchState == TorchState.on;
                return IconButton(
                  icon: Icon(on ? Icons.flash_on : Icons.flash_off),
                  tooltip: 'Senter',
                  onPressed: unavailable
                      ? null
                      : () async {
                          try {
                            await ctrl.toggleTorch();
                          } catch (_) {}
                        },
                );
              },
            ),
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: ctrl,
              builder: (_, state, child) {
                final cams = state.availableCameras;
                final canSwitch = cams == null || cams >= 2;
                return IconButton(
                  icon: const Icon(Icons.cameraswitch),
                  tooltip: 'Ganti Kamera',
                  onPressed: !canSwitch
                      ? null
                      : () async {
                          try {
                            await ctrl.switchCamera();
                          } catch (_) {}
                        },
                );
              },
            ),
          ],
        ],
      ),
      body: _buildBody(ctrl),
    );
  }

  Widget _buildBody(MobileScannerController? ctrl) {
    if (_checkingPermission) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.amber),
      );
    }

    if (!_permissionStatus.isGranted) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined,
                  color: Colors.amber, size: 60),
              const SizedBox(height: 16),
              const Text(
                'Izin Kamera Diperlukan',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Aktifkan izin kamera agar dapat memindai barcode produk, atau gunakan input kode barcode secara manual.',
                style: TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _permissionStatus.isPermanentlyDenied
                        ? openAppSettings
                        : _initScannerFlow,
                    icon: Icon(_permissionStatus.isPermanentlyDenied
                        ? Icons.settings
                        : Icons.camera_alt),
                    label: Text(_permissionStatus.isPermanentlyDenied
                        ? 'Buka Pengaturan'
                        : 'Izinkan Kamera'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                    onPressed: _openManualInput,
                    icon: const Icon(Icons.keyboard),
                    label: const Text('Input Manual'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (_initError != null || ctrl == null) {
      return _buildErrorFallback(_initError ?? 'Kamera tidak tersedia');
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: ctrl,
          onDetect: _onDetect,
          errorBuilder: (context, error) {
            final msg = error.errorDetails?.message ?? error.errorCode.message;
            return _buildErrorFallback(msg);
          },
        ),
        Center(
          child: Container(
            width: 260,
            height: 160,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.amber, width: 2.5),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        if (_feedback != null)
          Positioned(
            top: 16,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: (_feedback!.accepted
                        ? Colors.green.shade700
                        : Colors.orange.shade800)
                    .withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _feedback!.message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        Positioned(
          bottom: 24,
          left: 20,
          right: 20,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  widget.continuousMode
                      ? 'Arahkan kamera ke barcode untuk langsung menambah ke keranjang'
                      : 'Arahkan kamera ke barcode produk',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              if (widget.continuousMode) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Selesai Scan'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorFallback(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off_outlined,
                color: Colors.redAccent, size: 56),
            const SizedBox(height: 14),
            const Text(
              'Kamera Tidak Dapat Dibuka',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _initScannerFlow,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba Lagi'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                  ),
                  onPressed: _openManualInput,
                  icon: const Icon(Icons.keyboard),
                  label: const Text('Input Manual'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
