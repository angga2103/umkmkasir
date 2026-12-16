import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/customer.dart';
import '../../../domain/models/debt.dart';
import '../../../services/whatsapp_service.dart';
import '../../core/app_state.dart';
import '../../core/widgets/empty_state.dart';

class HutangScreen extends StatefulWidget {
  const HutangScreen({super.key});

  @override
  State<HutangScreen> createState() => _HutangScreenState();
}

class _HutangScreenState extends State<HutangScreen> {
  String _filter = 'active'; // active | all | paid
  String _search = '';
  List<DebtRecord> _debts = const [];
  List<Customer> _customers = const [];
  final Map<String, List<DebtPaymentRecord>> _payments = {};
  final Set<String> _expanded = {};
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

  Future<void> _loadData(AppState state) async {
    await state.debtRepo.checkOverdueDebts();
    final [debts, custs] = await Future.wait([
      state.debtRepo.getDebts(),
      state.customerRepo.getCustomers(),
    ]);
    if (!mounted) return;
    setState(() {
      _debts = debts as List<DebtRecord>;
      _customers = custs as List<Customer>;
      _payments.clear();
      _loading = false;
    });
  }

  Future<void> _toggleExpand(DebtRecord debt) async {
    if (_expanded.contains(debt.id)) {
      setState(() => _expanded.remove(debt.id));
      return;
    }
    final state = context.read<AppState>();
    final history = await state.debtRepo.getDebtPayments(debt.id);
    if (!mounted) return;
    setState(() {
      _payments[debt.id] = history;
      _expanded.add(debt.id);
    });
  }

  Future<void> _openPayDialog(DebtRecord debt) async {
    final state = context.read<AppState>();
    final amtCtrl = TextEditingController(text: '${debt.remainingAmount}');
    final notesCtrl = TextEditingController();
    var busy = false;

    final chips = <int>{
      debt.remainingAmount,
      debt.remainingAmount ~/ 2,
      50000,
    }.where((v) => v > 0 && v <= debt.remainingAmount).toList()
      ..sort((a, b) => b.compareTo(a));

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Bayar Hutang'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${debt.customerName}\nSisa: ${AppFormatters.rupiah(debt.remainingAmount)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Jumlah Bayar'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: chips
                      .map(
                        (v) => ActionChip(
                          label: Text(AppFormatters.rupiah(v),
                              style: const TextStyle(fontSize: 12)),
                          onPressed: () => amtCtrl.text = '$v',
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Catatan (Opsional)'),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final amt = int.tryParse(amtCtrl.text) ?? 0;
                      if (amt <= 0 || amt > debt.remainingAmount) {
                        SnackbarHelper.showError(
                          ctx,
                          'Nominal harus antara 1 dan ${AppFormatters.rupiah(debt.remainingAmount)}',
                        );
                        return;
                      }
                      setDialogState(() => busy = true);
                      try {
                        await state.debtRepo.payDebt(
                          debtId: debt.id,
                          amount: amt,
                          notes: notesCtrl.text.trim(),
                        );
                        state.notifyDataChanged();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          SnackbarHelper.showSuccess(
                            context,
                            'Pembayaran ${AppFormatters.rupiah(amt)} dicatat',
                          );
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          SnackbarHelper.showError(ctx, e.toString());
                        }
                      } finally {
                        if (ctx.mounted) setDialogState(() => busy = false);
                      }
                    },
              child: Text(busy ? 'Memproses...' : 'Konfirmasi'),
            ),
          ],
        ),
      ),
    );
    amtCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _openAddDebtDialog() async {
    final state = context.read<AppState>();
    String? selectedCustId =
        _customers.isNotEmpty ? _customers.first.id : null;
    final amtCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime? dueDate;
    var busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Tambah Hutang Manual'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedCustId,
                  decoration: const InputDecoration(labelText: 'Pelanggan *'),
                  items: _customers
                      .map((c) =>
                          DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => selectedCustId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Jumlah Hutang (Rp) *'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.now().add(const Duration(days: 7)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setDialogState(() => dueDate = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    dueDate == null
                        ? 'Jatuh Tempo (Opsional)'
                        : AppFormatters.dateShort(dueDate!),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Catatan'),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final amt = int.tryParse(amtCtrl.text) ?? 0;
                      if (selectedCustId == null || amt <= 0) {
                        SnackbarHelper.showError(
                          ctx,
                          'Pilih pelanggan & masukkan nominal valid',
                        );
                        return;
                      }
                      setDialogState(() => busy = true);
                      try {
                        await state.debtRepo.createManualDebt(
                          customerId: selectedCustId!,
                          amount: amt,
                          dueDate: dueDate != null
                              ? AppFormatters.localDayKey(dueDate!)
                              : null,
                          notes: notesCtrl.text.trim(),
                        );
                        state.notifyDataChanged();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          SnackbarHelper.showSuccess(
                            context,
                            'Hutang berhasil dicatat',
                          );
                        }
                      } finally {
                        if (ctx.mounted) setDialogState(() => busy = false);
                      }
                    },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    amtCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final totalActive = _debts
        .where((d) => d.isActive)
        .fold<int>(0, (s, d) => s + d.remainingAmount);
    final overdueCount =
        _debts.where((d) => d.status == DebtStatus.overdue).length;

    final filtered = _debts.where((d) {
      final matchSearch = _search.isEmpty ||
          d.customerName.toLowerCase().contains(_search.toLowerCase());
      final matchFilter = _filter == 'all' ||
          (_filter == 'active' && d.isActive) ||
          (_filter == 'paid' && d.status == DebtStatus.paid);
      return matchSearch && matchFilter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hutang & Cicilan'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: _openAddDebtDialog,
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
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.orange.withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total Hutang Aktif',
                                  style: TextStyle(fontSize: 12)),
                              Text(
                                AppFormatters.rupiah(totalActive),
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.orange.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (overdueCount > 0) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: Colors.red.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Jatuh Tempo',
                                    style: TextStyle(fontSize: 12)),
                                Text(
                                  '$overdueCount',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.red,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Cari nama pelanggan...',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => _search = v.trim()),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      for (final entry in [
                        ('active', 'Aktif'),
                        ('all', 'Semua'),
                        ('paid', 'Lunas'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(entry.$2),
                            selected: _filter == entry.$1,
                            onSelected: (_) =>
                                setState(() => _filter = entry.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const EmptyState(
                          icon: Icons.credit_card_off_outlined,
                          title: 'Tidak ada data hutang',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: filtered.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final d = filtered[idx];
                            final isExpanded = _expanded.contains(d.id);
                            final history = _payments[d.id] ?? const [];
                            final cust = _customers
                                .where((c) => c.id == d.customerId)
                                .firstOrNull;
                            final statusColor = d.status == DebtStatus.paid
                                ? Colors.green
                                : d.status == DebtStatus.overdue
                                    ? Colors.red
                                    : Colors.orange;

                            return Card(
                              child: Column(
                                children: [
                                  Padding(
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
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      d.customerName,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 7,
                                                        vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: statusColor
                                                          .withValues(
                                                              alpha: 0.14),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      d.status.label,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: statusColor,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Total: ${AppFormatters.rupiah(d.amount)} • '
                                                'Dibayar: ${AppFormatters.rupiah(d.paidAmount)}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                              Text(
                                                'Sisa: ${AppFormatters.rupiah(d.remainingAmount)}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.orange.shade800,
                                                ),
                                              ),
                                              if (d.dueDate != null &&
                                                  d.dueDate!.isNotEmpty)
                                                Text(
                                                  'Jatuh tempo: ${AppFormatters.dateShortFromIso(d.dueDate!)}',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: d.status ==
                                                            DebtStatus.overdue
                                                        ? Colors.red
                                                        : null,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (d.status != DebtStatus.paid)
                                          Column(
                                            children: [
                                              FilledButton(
                                                onPressed: () =>
                                                    _openPayDialog(d),
                                                style: FilledButton.styleFrom(
                                                  minimumSize:
                                                      const Size(72, 36),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 12),
                                                ),
                                                child: const Text('Bayar'),
                                              ),
                                              if (cust != null &&
                                                  cust.phone.isNotEmpty)
                                                IconButton(
                                                  icon: const Icon(
                                                    Icons.chat_outlined,
                                                    color: Colors.green,
                                                  ),
                                                  onPressed: () {
                                                    final msg = WhatsAppService
                                                        .buildSimpleDebtMessage(
                                                      customerName: cust.name,
                                                      storeName: state
                                                          .settings.storeName,
                                                      totalDebt:
                                                          d.remainingAmount,
                                                    );
                                                    WhatsAppService
                                                        .openWhatsApp(
                                                      phone: cust.phone,
                                                      message: msg,
                                                    );
                                                  },
                                                ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _toggleExpand(d),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        border: Border(
                                          top: BorderSide(
                                              color: Theme.of(context)
                                                  .dividerColor
                                                  .withValues(alpha: 0.3)),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Riwayat Pembayaran',
                                              style: TextStyle(fontSize: 12)),
                                          Icon(
                                            isExpanded
                                                ? Icons.expand_less
                                                : Icons.expand_more,
                                            size: 18,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (isExpanded)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          12, 0, 12, 12),
                                      child: history.isEmpty
                                          ? const Align(
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                'Belum ada pembayaran',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                            )
                                          : Column(
                                              children: history
                                                  .map(
                                                    (p) => Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .spaceBetween,
                                                      children: [
                                                        Text(
                                                          AppFormatters
                                                              .dateTimeShortFromIso(
                                                                  p.date),
                                                          style:
                                                              const TextStyle(
                                                                  fontSize: 12),
                                                        ),
                                                        Text(
                                                          '+${AppFormatters.rupiah(p.amount)}',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: Colors.green,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                    ),
                                ],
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
