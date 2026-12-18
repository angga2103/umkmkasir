import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/customer.dart';
import '../../../domain/models/debt.dart';
import '../../../services/whatsapp_service.dart';
import '../../core/app_state.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import 'widgets/debt_history_sheet.dart';

class PelangganScreen extends StatefulWidget {
  const PelangganScreen({super.key});

  @override
  State<PelangganScreen> createState() => _PelangganScreenState();
}

class _PelangganScreenState extends State<PelangganScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<Customer> _customers = const [];
  Map<String, List<DebtRecord>> _debtsByCustomer = const {};
  bool _loading = true;
  int _lastRevision = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    if (_lastRevision != state.dataRevision) {
      _lastRevision = state.dataRevision;
      _loadData(state);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData(AppState state) async {
    final [custs, debts] = await Future.wait([
      state.customerRepo.getCustomers(),
      state.debtRepo.getDebts(),
    ]);
    final grouped = <String, List<DebtRecord>>{};
    for (final d in (debts as List<DebtRecord>)) {
      grouped.putIfAbsent(d.customerId, () => []).add(d);
    }
    if (!mounted) return;
    setState(() {
      _customers = custs as List<Customer>;
      _debtsByCustomer = grouped;
      _loading = false;
    });
  }

  Future<void> _openForm({Customer? existing}) async {
    final state = context.read<AppState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final limitCtrl = TextEditingController(
      text: '${existing?.debtLimit ?? 500000}',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Tambah Pelanggan' : 'Edit Pelanggan',
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'Nomor WhatsApp'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addrCtrl,
                  decoration: const InputDecoration(labelText: 'Alamat'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: limitCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Limit Hutang (Rp)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Catatan'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) {
                      SnackbarHelper.showError(ctx, 'Nama wajib diisi');
                      return;
                    }
                    await state.customerRepo.saveCustomer(
                      Customer(
                        id: existing?.id ?? '',
                        name: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        address: addrCtrl.text.trim(),
                        notes: notesCtrl.text.trim(),
                        totalDebt: existing?.totalDebt ?? 0,
                        debtLimit: int.tryParse(limitCtrl.text) ?? 500000,
                        createdAt: existing?.createdAt ?? '',
                        updatedAt: '',
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('Simpan Pelanggan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    for (final c in [nameCtrl, phoneCtrl, addrCtrl, limitCtrl, notesCtrl]) {
      c.dispose();
    }

    if (saved == true) {
      state.notifyDataChanged();
      if (mounted) {
        SnackbarHelper.showSuccess(
          context,
          existing == null
              ? 'Pelanggan ditambahkan'
              : 'Pelanggan diperbarui',
        );
      }
    }
  }

  Future<void> _deleteCustomer(Customer customer) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Hapus Pelanggan?',
      message: 'Yakin ingin menghapus "${customer.name}"?',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    final state = context.read<AppState>();
    try {
      await state.customerRepo.deleteCustomer(customer.id);
      state.notifyDataChanged();
      if (mounted) SnackbarHelper.showSuccess(context, 'Pelanggan dihapus');
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(
          context,
          e.toString().replaceFirst('Bad state: ', ''),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final filtered = _customers.where((c) {
      if (_query.isEmpty) return true;
      return c.name.toLowerCase().contains(_query) || c.phone.contains(_query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Pelanggan (${_customers.length})'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 250), () {
                        if (mounted) {
                          setState(() => _query = v.trim().toLowerCase());
                        }
                      });
                    },
                    decoration: const InputDecoration(
                      hintText: 'Cari nama atau nomor WA...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? EmptyState(
                          icon: Icons.people_outline,
                          title: 'Belum ada pelanggan',
                          actionLabel: 'Tambah Pelanggan',
                          onAction: () => _openForm(),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: filtered.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final c = filtered[idx];
                            final custDebts = _debtsByCustomer[c.id] ?? const [];
                            final hasPaidHistory = custDebts.any(
                              (d) =>
                                  d.status == DebtStatus.paid ||
                                  d.remainingAmount <= 0,
                            );
                            final totalPaidByCust = custDebts
                                .where((d) => d.isActive)
                                .fold<int>(0, (s, d) => s + d.paidAmount);
                            final ratio = c.debtLimit > 0
                                ? (c.totalDebt / c.debtLimit).clamp(0.0, 1.0)
                                : 0.0;

                            void openHistory() {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                showDragHandle: true,
                                builder: (_) => DebtHistorySheet(
                                  customer: c,
                                  appState: state,
                                ),
                              );
                            }

                            return Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: openHistory,
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 8,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  c.name,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                                if (c.totalDebt > 0)
                                                  ActionChip(
                                                    label: Text(
                                                      'Sisa ${AppFormatters.rupiah(c.totalDebt)}',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    backgroundColor: Colors
                                                        .orange.shade600,
                                                    side: BorderSide.none,
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    onPressed: openHistory,
                                                  )
                                                else if (hasPaidHistory)
                                                  ActionChip(
                                                    label: const Text(
                                                      'Hutang Lunas ✓',
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    backgroundColor:
                                                        Colors.green.shade600,
                                                    side: BorderSide.none,
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    onPressed: openHistory,
                                                  ),
                                              ],
                                            ),
                                            if (c.totalDebt > 0 &&
                                                totalPaidByCust > 0)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 3),
                                                child: Text(
                                                  'Sudah dicicil: ${AppFormatters.rupiah(totalPaidByCust)}',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        Colors.blue.shade700,
                                                  ),
                                                ),
                                              ),
                                          if (c.phone.isNotEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 4),
                                              child: Row(
                                                children: [
                                                  const Icon(Icons.phone,
                                                      size: 13),
                                                  const SizedBox(width: 4),
                                                  Text(c.phone,
                                                      style: theme.textTheme
                                                          .bodySmall),
                                                ],
                                              ),
                                            ),
                                          if (c.address.isNotEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 2),
                                              child: Row(
                                                children: [
                                                  const Icon(Icons.location_on,
                                                      size: 13),
                                                  const SizedBox(width: 4),
                                                  Expanded(
                                                    child: Text(
                                                      c.address,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme.bodySmall,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          if (c.debtLimit > 0) ...[
                                            const SizedBox(height: 8),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                  'Limit hutang',
                                                  style: theme
                                                      .textTheme.labelSmall,
                                                ),
                                                Text(
                                                  '${AppFormatters.rupiah(c.totalDebt)} / ${AppFormatters.rupiah(c.debtLimit)}',
                                                  style: theme
                                                      .textTheme.labelSmall,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            LinearProgressIndicator(
                                              value: ratio,
                                              minHeight: 6,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              color: ratio >= 0.8
                                                  ? Colors.red
                                                  : theme.colorScheme.primary,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Column(
                                      children: [
                                        if (c.phone.isNotEmpty &&
                                            c.totalDebt > 0)
                                          IconButton(
                                            icon: const Icon(
                                              Icons.chat_outlined,
                                              color: Colors.green,
                                            ),
                                            onPressed: () {
                                              final msg = WhatsAppService
                                                  .buildSimpleDebtMessage(
                                                customerName: c.name,
                                                storeName:
                                                    state.settings.storeName,
                                                totalDebt: c.totalDebt,
                                              );
                                              WhatsAppService.openWhatsApp(
                                                phone: c.phone,
                                                message: msg,
                                              );
                                            },
                                          ),
                                        IconButton(
                                          icon: const Icon(Icons.edit_outlined),
                                          onPressed: () =>
                                              _openForm(existing: c),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            color: Colors.red,
                                          ),
                                          onPressed: () => _deleteCustomer(c),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
