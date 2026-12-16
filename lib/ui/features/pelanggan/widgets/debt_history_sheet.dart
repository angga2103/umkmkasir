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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final debts =
        await widget.appState.debtRepo.getDebtsByCustomer(widget.customer.id);
    for (final d in debts) {
      if (d.transactionId != null && d.transactionId!.isNotEmpty) {
        final tx =
            await widget.appState.transactionRepo.getTransaction(d.transactionId!);
        if (tx != null) _txMap[d.transactionId!] = tx;
      }
    }
    if (!mounted) return;
    setState(() {
      _debts = debts;
      _loading = false;
    });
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
        _debts.where((d) => d.status != DebtStatus.paid).toList();
    final totalActive =
        activeDebts.fold<int>(0, (sum, d) => sum + d.remainingAmount);
    final hasPhone = widget.customer.phone.trim().isNotEmpty;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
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
                        Text(
                          'Total Hutang Aktif: ${AppFormatters.rupiah(totalActive)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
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
                            final tx = d.transactionId != null
                                ? _txMap[d.transactionId!]
                                : null;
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
                                        Chip(
                                          label: Text(
                                            d.status.label,
                                            style: const TextStyle(fontSize: 11),
                                          ),
                                          visualDensity: VisualDensity.compact,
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
                                          'Sisa: ${AppFormatters.rupiah(d.remainingAmount)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        if (d.paidAmount > 0)
                                          Text(
                                            'Dibayar: ${AppFormatters.rupiah(d.paidAmount)}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                      ],
                                    ),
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
