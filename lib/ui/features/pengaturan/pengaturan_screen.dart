import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/app_settings.dart';
import '../../core/app_state.dart';
import '../../core/widgets/confirm_dialog.dart';

class PengaturanScreen extends StatefulWidget {
  const PengaturanScreen({super.key});

  @override
  State<PengaturanScreen> createState() => _PengaturanScreenState();
}

class _PengaturanScreenState extends State<PengaturanScreen> {
  late TextEditingController _nameCtrl;
  late TextEditingController _subtitleCtrl;
  late TextEditingController _addrCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _ownerCtrl;
  late TextEditingController _footerCtrl;
  late TextEditingController _igCtrl;
  late TextEditingController _taxCtrl;
  bool _saving = false;
  bool _printerBusy = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>().settings;
    _nameCtrl = TextEditingController(text: s.storeName);
    _subtitleCtrl = TextEditingController(text: s.storeSubtitle);
    _addrCtrl = TextEditingController(text: s.storeAddress);
    _phoneCtrl = TextEditingController(text: s.storePhone);
    _ownerCtrl = TextEditingController(text: s.ownerName);
    _footerCtrl = TextEditingController(text: s.footerNote);
    _igCtrl = TextEditingController(text: s.instagramHandle);
    _taxCtrl = TextEditingController(text: '${s.taxPercent}');
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _subtitleCtrl,
      _addrCtrl,
      _phoneCtrl,
      _ownerCtrl,
      _footerCtrl,
      _igCtrl,
      _taxCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveProfile(AppState state) async {
    setState(() => _saving = true);
    try {
      final tax = (int.tryParse(_taxCtrl.text) ?? 0).clamp(0, 100);
      final next = state.settings.copyWith(
        storeName: _nameCtrl.text.trim().isEmpty
            ? 'Warung Saya'
            : _nameCtrl.text.trim(),
        storeSubtitle: _subtitleCtrl.text.trim(),
        storeAddress: _addrCtrl.text.trim(),
        storePhone: _phoneCtrl.text.trim(),
        ownerName: _ownerCtrl.text.trim(),
        footerNote: _footerCtrl.text.trim(),
        instagramHandle: _igCtrl.text.trim(),
        taxPercent: tax,
      );
      await state.updateSettings(next);
      if (mounted) SnackbarHelper.showSuccess(context, 'Pengaturan disimpan');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickLogo(AppState state) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final appDir = await getApplicationDocumentsDirectory();
    final dest = File(p.join(appDir.path, 'store_logo.png'));
    await File(picked.path).copy(dest.path);
    await state.updateSettings(state.settings.copyWith(logoPath: dest.path));
    if (mounted) SnackbarHelper.showSuccess(context, 'Logo struk diperbarui');
  }

  Future<void> _selectBluetoothPrinter(AppState state) async {
    setState(() => _printerBusy = true);
    try {
      final devices = await state.printerService.loadPairedDevices();
      if (!mounted) return;
      if (devices.isEmpty) {
        SnackbarHelper.showWarning(
          context,
          'Tidak ada printer Bluetooth ter-pairing. Pair printer di Pengaturan Bluetooth HP terlebih dahulu.',
        );
        return;
      }

      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              const Text(
                'Pilih Printer Bluetooth',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ...devices.map(
                (d) => ListTile(
                  leading: const Icon(Icons.print_outlined),
                  title: Text(d.name),
                  subtitle: Text(d.macAdress),
                  onTap: () async {
                    Navigator.pop(ctx);
                    setState(() => _printerBusy = true);
                    try {
                      await state.printerService.connect(
                        mac: d.macAdress,
                        name: d.name,
                      );
                      await state.updateSettings(
                        state.settings.copyWith(
                          printerName: d.name,
                          printerMac: d.macAdress,
                        ),
                      );
                      if (mounted) {
                        SnackbarHelper.showSuccess(
                          context,
                          'Terhubung ke ${d.name}',
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        SnackbarHelper.showError(
                          context,
                          e.toString().replaceFirst('Bad state: ', ''),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => _printerBusy = false);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(
          context,
          e.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _printerBusy = false);
    }
  }

  Future<void> _restoreFromFile(AppState state) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked == null || picked.path == null || !mounted) return;

    final ok = await showConfirmDialog(
      context,
      title: 'Restore Data?',
      message:
          'Restore akan menimpa semua data saat ini dengan isi file backup. Lanjutkan?',
      confirmLabel: 'Restore',
    );
    if (!ok) return;

    try {
      final content = await File(picked.path!).readAsString();
      await state.backupRepo.restoreFromJsonString(content);
      await state.reloadSettings();
      state.notifyDataChanged();
      if (mounted) {
        SnackbarHelper.showSuccess(context, 'Data berhasil dipulihkan!');
      }
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(context, 'File backup tidak valid: $e');
      }
    }
  }

  Future<void> _resetAllData(AppState state) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Hapus Semua Data?',
      message:
          'SEMUA produk, transaksi, pelanggan, hutang, dan laporan akan dihapus permanen!',
      confirmLabel: 'Hapus Semua',
    );
    if (!ok) return;

    await state.backupRepo.clearAllBusinessData();
    state.notifyDataChanged();
    if (mounted) {
      SnackbarHelper.showSuccess(context, 'Semua data bisnis berhasil dihapus');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final settings = state.settings;
    final printer = state.printerService;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _saving ? null : () => _saveProfile(state),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
              child: Text(_saving ? 'Simpan...' : 'Simpan'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _SectionTitle(Icons.storefront_outlined, 'Info Toko & Struk'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Toko'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _subtitleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tagline / Subtitle Struk (Opsional)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<StoreType>(
                    initialValue: settings.storeType,
                    decoration: const InputDecoration(labelText: 'Tipe Usaha'),
                    items: StoreType.values
                        .map((t) =>
                            DropdownMenuItem(value: t, child: Text(t.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        state.updateSettings(settings.copyWith(storeType: v));
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _addrCtrl,
                    decoration: const InputDecoration(labelText: 'Alamat Toko'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Nomor Telepon'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _ownerCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Nama Kasir / Pemilik'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _footerCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Catatan Footer Struk'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _igCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Instagram Toko (Opsional)',
                      hintText: '@warungmakmur',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickLogo(state),
                          icon: const Icon(Icons.image_outlined),
                          label: Text(settings.logoPath.isEmpty
                              ? 'Pilih Logo Struk'
                              : 'Ganti Logo Struk'),
                        ),
                      ),
                      if (settings.logoPath.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.red),
                          onPressed: () => state.updateSettings(
                            settings.copyWith(logoPath: ''),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle(Icons.bluetooth, 'Printer Thermal Bluetooth'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              printer.isConnected
                                  ? 'Terhubung: ${printer.connectedName ?? settings.printerName}'
                                  : 'Printer Belum Terhubung',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: printer.isConnected
                                    ? Colors.blue
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                              ),
                            ),
                            if (settings.printerMac.isNotEmpty)
                              Text(
                                'MAC: ${settings.printerMac}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: _printerBusy
                            ? null
                            : () => printer.isConnected
                                ? printer.disconnect()
                                : _selectBluetoothPrinter(state),
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              printer.isConnected ? Colors.red.shade600 : null,
                          minimumSize: const Size(0, 40),
                        ),
                        child: Text(
                          _printerBusy
                              ? 'Memuat...'
                              : printer.isConnected
                                  ? 'Putuskan'
                                  : 'Hubungkan',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ReceiptPaperSize>(
                    initialValue: settings.paperSize,
                    decoration:
                        const InputDecoration(labelText: 'Ukuran Kertas'),
                    items: const [
                      DropdownMenuItem(
                        value: ReceiptPaperSize.mm58,
                        child: Text('58mm (32 karakter)'),
                      ),
                      DropdownMenuItem(
                        value: ReceiptPaperSize.mm80,
                        child: Text('80mm (48 karakter)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        state.updateSettings(settings.copyWith(paperSize: v));
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<QrPrintMode>(
                    initialValue: settings.qrPrintMode,
                    decoration:
                        const InputDecoration(labelText: 'Mode QR Struk'),
                    items: QrPrintMode.values
                        .map((m) =>
                            DropdownMenuItem(value: m, child: Text(m.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        state.updateSettings(settings.copyWith(qrPrintMode: v));
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await printer.printTestReceipt(settings);
                        if (context.mounted) {
                          SnackbarHelper.showSuccess(
                              context, 'Test cetak berhasil!');
                        }
                      } catch (e) {
                        if (context.mounted) {
                          SnackbarHelper.showError(
                            context,
                            e.toString().replaceFirst('Bad state: ', ''),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('Test Cetak Struk Premium'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle(Icons.tune, 'Preferensi'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Cetak struk otomatis'),
                    subtitle: const Text('Cetak setelah transaksi selesai'),
                    value: settings.printReceipt,
                    onChanged: (v) =>
                        state.updateSettings(settings.copyWith(printReceipt: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mode Gelap (Dark Mode)'),
                    value: settings.darkMode,
                    onChanged: (v) =>
                        state.updateSettings(settings.copyWith(darkMode: v)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _taxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Pajak (%)',
                      helperText: 'Isi 0 jika tanpa pajak',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle(Icons.backup_outlined, 'Backup & Data'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('Export Backup JSON Lengkap'),
                  subtitle:
                      const Text('Simpan / bagikan semua data ke WhatsApp/Drive'),
                  onTap: () async {
                    final file =
                        await state.backupRepo.exportFullJsonBackup();
                    await SharePlus.instance.share(
                      ShareParams(
                        files: [XFile(file.path)],
                        text: 'Backup Kasir UMKM',
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_outlined),
                  title: const Text('Restore dari File JSON'),
                  subtitle: const Text(
                      'Mendukung backup APK maupun backup PWA Termux'),
                  onTap: () => _restoreFromFile(state),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_forever_outlined,
                      color: Colors.red),
                  title: const Text('Hapus Semua Data',
                      style: TextStyle(color: Colors.red)),
                  subtitle: const Text('Reset seluruh data transaksi & produk'),
                  onTap: () => _resetAllData(state),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.icon, this.title);

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
