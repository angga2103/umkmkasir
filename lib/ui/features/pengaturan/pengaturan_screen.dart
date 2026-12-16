import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/app_settings.dart';
import '../../../domain/models/user_account.dart';
import '../../../services/security/backup_crypto_service.dart';
import '../../core/app_state.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../tentang/tentang_aplikasi_screen.dart';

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
  bool _cryptoBusy = false;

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

  Future<bool> _ensureAdminVerified(AppState state) async {
    if (!state.isAdmin) {
      SnackbarHelper.showError(
        context,
        'Akses ditolak: fitur ini khusus Admin.',
      );
      return false;
    }

    final admin = await state.authRepo.getAdminUser();
    if (admin == null) return false;

    if (!admin.hasPasswordConfigured) {
      if (!mounted) return false;
      final created = await _showSetAdminPasswordDialog(state);
      return created;
    }

    if (!mounted) return false;
    final passCtrl = TextEditingController();
    final verified = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Autentikasi Admin'),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Password Admin'),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              final ok = await state.authRepo.verifyAdminPassword(passCtrl.text);
              if (!ctx.mounted) return;
              if (!ok) {
                SnackbarHelper.showError(ctx, 'Password Admin salah');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Verifikasi'),
          ),
        ],
      ),
    );
    passCtrl.dispose();
    return verified == true;
  }

  Future<bool> _showSetAdminPasswordDialog(AppState state) async {
    final p1 = TextEditingController();
    final p2 = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Atur Password Admin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Password Admin melindungi hak akses backup, restore, dan reset data.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: p1,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'Password Baru (min 6 karakter)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: p2,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'Ulangi Password Baru'),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (p1.text.trim().length < 6) {
                SnackbarHelper.showError(ctx, 'Minimal 6 karakter');
                return;
              }
              if (p1.text != p2.text) {
                SnackbarHelper.showError(ctx, 'Konfirmasi password tidak cocok');
                return;
              }
              await state.authRepo.setAdminPassword(p1.text);
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    p1.dispose();
    p2.dispose();
    if (saved == true && mounted) {
      SnackbarHelper.showSuccess(context, 'Password Admin disimpan');
    }
    return saved == true;
  }

  Future<void> _switchRoleDialog(AppState state) async {
    final users = await state.authRepo.getUsers();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Pilih Peran Pengguna',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            ...users.map(
              (u) => ListTile(
                leading: Icon(
                  u.role == UserRole.admin
                      ? Icons.admin_panel_settings
                      : Icons.badge_outlined,
                ),
                title: Text(u.displayName),
                subtitle: Text(u.role.label),
                trailing: state.activeUser.id == u.id
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  String? adminPass;
                  if (u.role == UserRole.admin && u.hasPasswordConfigured) {
                    final ctrl = TextEditingController();
                    adminPass = await showDialog<String>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('Masukkan Password Admin'),
                        content: TextField(
                          controller: ctrl,
                          obscureText: true,
                          autofocus: true,
                          decoration:
                              const InputDecoration(labelText: 'Password Admin'),
                        ),
                        actions: [
                          OutlinedButton(
                            onPressed: () => Navigator.pop(dCtx),
                            child: const Text('Batal'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dCtx, ctrl.text),
                            child: const Text('Masuk'),
                          ),
                        ],
                      ),
                    );
                    ctrl.dispose();
                    if (adminPass == null) return;
                  }
                  try {
                    await state.switchUserRole(
                      targetUserId: u.id,
                      adminPassword: adminPass,
                    );
                    if (mounted) {
                      SnackbarHelper.showSuccess(
                        context,
                        'Aktif sebagai ${u.displayName}',
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      SnackbarHelper.showError(
                        context,
                        e.toString().replaceFirst('Bad state: ', ''),
                      );
                    }
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Future<void> _exportEncryptedBackup(AppState state) async {
    if (!await _ensureAdminVerified(state)) return;
    if (!mounted) return;

    final p1 = TextEditingController();
    final p2 = TextEditingController();
    final passphrase = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Passphrase Backup Terenkripsi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'File .kbackup dienkripsi dengan AES-256-GCM + PBKDF2-HMAC-SHA256. '
              'Jangan gunakan PIN pendek; minimal 8 karakter.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: p1,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'Passphrase (min 8 karakter)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: p2,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'Konfirmasi Passphrase'),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (p1.text.trim().length < 8) {
                SnackbarHelper.showError(ctx, 'Passphrase minimal 8 karakter');
                return;
              }
              if (p1.text != p2.text) {
                SnackbarHelper.showError(ctx, 'Passphrase tidak cocok');
                return;
              }
              Navigator.pop(ctx, p1.text);
            },
            child: const Text('Enkripsi & Ekspor'),
          ),
        ],
      ),
    );
    p1.dispose();
    p2.dispose();
    if (passphrase == null || !mounted) return;

    setState(() => _cryptoBusy = true);
    try {
      final file = await state.backupRepo.exportEncryptedBackup(
        actor: state.activeUser,
        passphrase: passphrase,
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Backup Terenkripsi Kasir UMKM (.kbackup)',
        ),
      );
      if (mounted) {
        SnackbarHelper.showSuccess(
          context,
          'Backup terenkripsi dibuat: ${p.basename(file.path)}',
        );
      }
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(context, '$e');
      }
    } finally {
      if (mounted) setState(() => _cryptoBusy = false);
    }
  }

  Future<void> _restoreEncryptedBackup(AppState state) async {
    if (!await _ensureAdminVerified(state)) return;

    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null || picked.path == null || !mounted) return;

    final bytes = await File(picked.path!).readAsBytes();
    BackupHeader header;
    try {
      header = BackupCryptoService.inspectHeader(bytes);
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(context, '$e');
      }
      return;
    }

    if (!mounted) return;
    final passCtrl = TextEditingController();
    final passphrase = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Backup Terenkripsi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Format: ${header.algorithm} (DB v${header.dbVersion})\n'
              'Dibuat: ${AppFormatters.dateTimeShortFromIso(header.createdAt)}\n'
              'Snapshot keamanan database saat ini akan disimpan otomatis sebelum restore.',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passCtrl,
              obscureText: true,
              autofocus: true,
              decoration:
                  const InputDecoration(labelText: 'Masukkan Passphrase Backup'),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, passCtrl.text),
            child: const Text('Dekripsi & Restore'),
          ),
        ],
      ),
    );
    passCtrl.dispose();
    if (passphrase == null || passphrase.isEmpty || !mounted) return;

    setState(() => _cryptoBusy = true);
    try {
      final summary = await state.backupRepo.restoreEncryptedBackup(
        actor: state.activeUser,
        fileBytes: bytes,
        passphrase: passphrase,
      );
      await state.reloadSettings();
      state.notifyDataChanged();
      if (mounted) {
        SnackbarHelper.showSuccess(
          context,
          'Restore sukses (${summary.transactionsCount} transaksi, ${summary.productsCount} produk)',
        );
      }
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(context, '$e');
      }
    } finally {
      if (mounted) setState(() => _cryptoBusy = false);
    }
  }

  Future<void> _importLegacyJson(AppState state) async {
    if (!await _ensureAdminVerified(state)) return;

    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked == null || picked.path == null || !mounted) return;

    final ok = await showConfirmDialog(
      context,
      title: 'Impor Backup JSON Lama?',
      message:
          'Format JSON lama tidak terenkripsi. Aplikasi akan membuat snapshot pengaman terlebih dahulu sebelum mengimpor data.',
      confirmLabel: 'Impor JSON',
    );
    if (!ok || !mounted) return;

    final snapPassCtrl = TextEditingController();
    final snapPass = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Passphrase Snapshot Pengaman'),
        content: TextField(
          controller: snapPassCtrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Passphrase Snapshot (min 8 karakter)',
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (snapPassCtrl.text.trim().length < 8) {
                SnackbarHelper.showError(ctx, 'Minimal 8 karakter');
                return;
              }
              Navigator.pop(ctx, snapPassCtrl.text);
            },
            child: const Text('Lanjut Impor'),
          ),
        ],
      ),
    );
    snapPassCtrl.dispose();
    if (snapPass == null || !mounted) return;

    setState(() => _cryptoBusy = true);
    try {
      final content = await File(picked.path!).readAsString();
      final summary = await state.backupRepo.restoreLegacyJsonBackup(
        actor: state.activeUser,
        jsonContent: content,
        safetySnapshotPassphrase: snapPass,
      );
      await state.reloadSettings();
      state.notifyDataChanged();
      if (mounted) {
        final createNow = await showConfirmDialog(
          context,
          title: 'Impor Berhasil (${summary.transactionsCount} transaksi)',
          message:
              'Disarankan segera membuat ulang backup dalam format terenkripsi (.kbackup). Buat sekarang?',
          confirmLabel: 'Buat .kbackup',
          isDestructive: false,
        );
        if (createNow && mounted) {
          await _exportEncryptedBackup(state);
        }
      }
    } catch (e) {
      if (mounted) SnackbarHelper.showError(context, 'Gagal impor JSON: $e');
    } finally {
      if (mounted) setState(() => _cryptoBusy = false);
    }
  }

  Future<void> _showAuditLogs(AppState state) async {
    final logs = await state.authRepo.getAuditLogs(limit: 40);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.7,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Log Audit Keamanan',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: logs.isEmpty
                    ? const Center(child: Text('Belum ada aktivitas tercatat'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: logs.length,
                        separatorBuilder: (_, idx) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final l = logs[idx];
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              l.success ? Icons.verified_user : Icons.gpp_bad,
                              color: l.success ? Colors.green : Colors.red,
                            ),
                            title: Text('${l.action} • ${l.actorName}'),
                            subtitle: Text(
                              '${AppFormatters.dateTimeShortFromIso(l.timestamp)}\n${l.details}',
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _resetAllData(AppState state) async {
    if (!await _ensureAdminVerified(state)) return;
    if (!mounted) return;

    final ok = await showConfirmDialog(
      context,
      title: 'Hapus Semua Data?',
      message:
          'SEMUA produk, transaksi, pelanggan, hutang, dan laporan akan dihapus permanen!',
      confirmLabel: 'Hapus Semua',
    );
    if (!ok) return;

    await state.backupRepo.clearAllBusinessData(actor: state.activeUser);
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
    final isAdmin = state.isAdmin;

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
          _SectionTitle(Icons.security_outlined, 'Akses Pengguna & Keamanan'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    isAdmin
                        ? Icons.admin_panel_settings
                        : Icons.badge_outlined,
                    color: isAdmin ? Colors.green : Colors.orange,
                  ),
                  title: Text('Aktif: ${state.activeUser.displayName}'),
                  subtitle: Text(state.activeUser.role.label),
                  trailing: OutlinedButton(
                    onPressed: () => _switchRoleDialog(state),
                    child: const Text('Ganti Peran'),
                  ),
                ),
                if (isAdmin) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.password_outlined),
                    title: const Text('Atur / Ubah Password Admin'),
                    subtitle: const Text(
                        'Melindungi akses backup, restore & reset data'),
                    onTap: () => _showSetAdminPasswordDialog(state),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.history_edu_outlined),
                    title: const Text('Log Audit Keamanan'),
                    subtitle: const Text(
                        'Riwayat backup, restore & percobaan autentikasi'),
                    onTap: () => _showAuditLogs(state),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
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
          _SectionTitle(Icons.enhanced_encryption_outlined,
              'Backup Terenkripsi (.kbackup)'),
          Card(
            child: !isAdmin
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline, color: Colors.orange),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Khusus Admin: Karyawan kasir tidak memiliki otorisasi membuat backup, restore, atau mereset database.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      if (_cryptoBusy) const LinearProgressIndicator(),
                      ListTile(
                        leading: const Icon(Icons.lock_outlined),
                        title: const Text('Buat Backup Terenkripsi (.kbackup)'),
                        subtitle: const Text(
                            'AES-256-GCM + PBKDF2-SHA256, aman dari manipulasi'),
                        onTap: _cryptoBusy
                            ? null
                            : () => _exportEncryptedBackup(state),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.restore_outlined),
                        title: const Text('Restore dari File .kbackup'),
                        subtitle: const Text(
                            'Verifikasi integritas GCM & snapshot otomatis sebelum restore'),
                        onTap: _cryptoBusy
                            ? null
                            : () => _restoreEncryptedBackup(state),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.history_outlined),
                        title: const Text('Impor Backup JSON Lama (Legacy)'),
                        subtitle: const Text(
                            'Migrasi data dari versi PWA Termux lama (Khusus Admin)'),
                        onTap: _cryptoBusy
                            ? null
                            : () => _importLegacyJson(state),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.delete_forever_outlined,
                            color: Colors.red),
                        title: const Text('Hapus Semua Data',
                            style: TextStyle(color: Colors.red)),
                        subtitle: const Text(
                            'Reset seluruh data transaksi & produk'),
                        onTap: _cryptoBusy ? null : () => _resetAllData(state),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Tentang Aplikasi & Dukungan'),
              subtitle: const Text('Info developer, WhatsApp bantuan & donasi'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TentangAplikasiScreen(),
                  ),
                );
              },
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
