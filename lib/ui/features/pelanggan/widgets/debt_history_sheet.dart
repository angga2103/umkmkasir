import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../domain/models/customer.dart';
import '../../../../domain/models/debt.dart';
import '../../../../domain/models/transaction.dart';
import '../../../../services/whatsapp_service.dart';
import '../../../core/app_state.dart';
import '../../../core/widgets/empty_state.dart';

class DebtHistorySheet extends StatefulWidget {
  const DebtHistorySheet({
    super.key,
    required this.customer,
    required this.appState,
  });

  final Customer customer;
  final AppState appState;

  @override
  State<DebtHistorySheet> createState() => _DebtHistorySheetState();
}

class _DebtHistorySheetState extends State<DebtHistorySheet> {
  bool _loading = true;
  List<DebtRecord> _debts = const [];
  final Map<String, TransactionRecord> _txMap = {};
  final Map<String, List<DebtPaymentRecord>> _paymentsMap = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final debts =
        await widget.appState.debtRepo.getDebtsByCustomer(widget.customer.id);
    final paymentsMap = <String, List<DebtPaymentRecord>>{};
    for (final d in debts) {
      if (d.transactionId != null && d.transactionId!.isNotEmpty) {
        final tx =
            await widget.appState.transactionRepo.getTransaction(d.transactionId!);
        if (tx != null) _txMap[d.transactionId!] = tx;
      }
      paymentsMap[d.id] = await widget.appState.debtRepo.getDebtPayments(d.id);
    }
    if (!mounted) return;
    setState(() {
      _debts = debts;
      _paymentsMap
        ..clear()
        ..addAll(paymentsMap);
      _loading = false;
    });
  }

  Future<void> _payDebtDialog(DebtRecord debt) async {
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
          title: const Text('Bayar / Cicil Hutang'),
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
                        await widget.appState.debtRepo.payDebt(
                          debtId: debt.id,
                          amount: amt,
                          notes: notesCtrl.text.trim(),
                        );
                        widget.appState.notifyDataChanged();
                        await _load();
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

  Future<void> _sendWhatsApp() async {
    if (widget.customer.phone.trim().isEmpty) return;
    final activeDebts = _debts.where((d) => d.status != DebtStatus.paid).toList();
    final withTx = activeDebts.map((d) {
      final invId = (d.transactionId != null && d.transactionId!.isNotEmpty)
          ? d.transactionId!
          : d.id;
      return DebtWithTransaction(
        debt: d,
        transaction: d.transactionId != null ? _txMap[d.transactionId!] : null,
        invoiceNumber: AppFormatters.generateInvoiceNumber(invId),
      );
    }).toList();

    final total =
        activeDebts.fold<int>(0, (sum, d) => sum + d.remainingAmount);
    final msg = WhatsAppService.buildEnterpriseDebtMessage(
      customerName: widget.customer.name,
      storeName: widget.appState.settings.storeName,
      debtsWithTx: withTx,
      totalDebt: total,
    );

    final ok = await WhatsAppService.openWhatsApp(
      phone: widget.customer.phone,
      message: msg,
    );
    if (!ok && mounted) {
      SnackbarHelper.showError(context, 'Gagal membuka WhatsApp');
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeDebts =
        _debts.where((d) => d.status != DebtStatus.paid && d.remainingAmount > 0).toList();
    final totalActive =
        activeDebts.fold<int>(0, (sum, d) => sum + d.remainingAmount);
    final totalPaid = _debts.fold<int>(0, (sum, d) => sum + d.paidAmount);
    final hasPhone = widget.customer.phone.trim().isNotEmpty;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.customer.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (totalActive > 0) ...[
                          Text(
                            'Sisa Hutang Aktif: ${AppFormatters.rupiah(totalActive)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Colors.orange.shade800,
                            ),
                          ),
                          if (totalPaid > 0)
                            Text(
                              'Total sudah dicicil/dibayar: ${AppFormatters.rupiah(totalPaid)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.blue.shade700,
                              ),
                            ),
                        ] else if (_debts.isNotEmpty) ...[
                          Text(
                            'Semua Hutang Telah Lunas ✓ (Total dibayar: ${AppFormatters.rupiah(totalPaid)})',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ] else ...[
                          Text(
                            'Belum memiliki riwayat hutang',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _debts.isEmpty
                      ? const EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'Belum ada riwayat hutang',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _debts.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final d = _debts[idx];
                            final isPaid = d.status == DebtStatus.paid ||
                                d.remainingAmount <= 0;
                            final isPartial = !isPaid && d.paidAmount > 0;
                            final statusColor = isPaid
                                ? Colors.green.shade700
                                : (d.status == DebtStatus.overdue
                                    ? Colors.red.shade700
                                    : (isPartial
                                        ? Colors.blue.shade700
                                        : Colors.orange.shade800));
                            final statusLabel = isPaid
                                ? 'Lunas ✓'
                                : (d.status == DebtStatus.overdue
                                    ? 'Jatuh Tempo'
                                    : (isPartial ? 'Cicilan' : 'Belum Lunas'));

                            final tx = d.transactionId != null
                                ? _txMap[d.transactionId!]
                                : null;
                            final payments = _paymentsMap[d.id] ?? const [];
                            final invNo = AppFormatters.generateInvoiceNumber(
                              d.transactionId?.isNotEmpty == true
                                  ? d.transactionId!
                                  : d.id,
                            );
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          invNo,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: statusColor.withValues(
                                                alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                          child: Text(
                                            statusLabel,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: statusColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      AppFormatters.dateTimeShortFromIso(
                                          d.createdAt),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                    if (tx != null && tx.items.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .surfaceContainerHighest
                                              .withValues(alpha: 0.4),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Column(
                                          children: tx.items
                                              .map(
                                                (i) => Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        i.productName,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                            fontSize: 12),
                                                      ),
                                                    ),
                                                    Text(
                                                      '${i.quantity} x ${AppFormatters.rupiah(i.price)}',
                                                      style: const TextStyle(
                                                          fontSize: 12),
                                                    ),
                                                  ],
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          isPaid
                                              ? 'Sisa: Rp 0 (Telah Lunas)'
                                              : 'Sisa: ${AppFormatters.rupiah(d.remainingAmount)}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: statusColor,
                                          ),
                                        ),
                                        Text(
                                          'Total: ${AppFormatters.rupiah(d.amount)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                    if (d.paidAmount > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          'Sudah Dibayar: ${AppFormatters.rupiah(d.paidAmount)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.green.shade700,
                                          ),
                                        ),
                                      ),
                                    if (payments.isNotEmpty) ...[
                                      const Divider(height: 14),
                                      const Text(
                                        'Riwayat Cicilan:',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      ...payments.map(
                                        (p) => Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              AppFormatters
                                                  .dateTimeShortFromIso(p.date),
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                            Text(
                                              '+${AppFormatters.rupiah(p.amount)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.green.shade700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    if (!isPaid) ...[
                                      const SizedBox(height: 8),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: FilledButton.tonalIcon(
                                          onPressed: () => _payDebtDialog(d),
                                          icon: const Icon(
                                            Icons.payments_outlined,
                                            size: 16,
                                          ),
                                          label: const Text('Bayar / Cicil'),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
            if (activeDebts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.green.shade600,
                    ),
                    onPressed: hasPhone ? _sendWhatsApp : null,
                    icon: const Icon(Icons.chat_outlined),
                    label: Text(
                      hasPhone
                          ? 'KIRIM TAGIHAN WHATSAPP'
                          : 'Nomor WhatsApp Belum Diisi',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
