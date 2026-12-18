import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/debt.dart';
import '../../../../domain/models/transaction.dart';
import '../../../../domain/services/return_calculator.dart';
import '../../../core/app_state.dart';

class TransactionDetailSheet extends StatefulWidget {
  const TransactionDetailSheet({
    super.key,
    required this.transaction,
    required this.appState,
    this.linkedDebt,
  });

  final TransactionRecord transaction;
  final AppState appState;
  final DebtRecord? linkedDebt;

  @override
  State<TransactionDetailSheet> createState() => _TransactionDetailSheetState();
}

class _TransactionDetailSheetState extends State<TransactionDetailSheet> {
  bool _showReturnForm = false;
  bool _loadingReturnables = false;
  bool _processing = false;
  DebtRecord? _debt;
  List<DebtPaymentRecord> _debtPayments = const [];
  List<ReturnableItemInfo> _returnables = const [];
  final Map<String, int> _returnQty = {};
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _debt = widget.linkedDebt;
    if (widget.transaction.paymentMethod == PaymentMethod.debt &&
        !widget.transaction.isReturn) {
      _loadDebtInfo();
    }
  }

  Future<void> _loadDebtInfo() async {
    try {
      final debt = _debt ??
          await widget.appState.debtRepo
              .getDebtByTransactionId(widget.transaction.id);
      if (debt == null) return;
      final freshCustDebts =
          await widget.appState.debtRepo.getDebtsByCustomer(debt.customerId);
      final latestDebt = freshCustDebts.firstWhere(
        (d) => d.id == debt.id,
        orElse: () => debt,
      );
      final payments =
          await widget.appState.debtRepo.getDebtPayments(latestDebt.id);
      if (!mounted) return;
      setState(() {
        _debt = latestDebt;
        _debtPayments = payments;
      });
    } catch (_) {
      // Keep provided linkedDebt snapshot if database is not initialized (e.g. unit tests)
    }
  }

  Future<void> _openReturnForm() async {
    setState(() => _loadingReturnables = true);
    final priorReturns = await widget.appState.transactionRepo
        .getReturnsForOriginal(widget.transaction.id);
    final list = ReturnCalculator.computeReturnableItems(
      widget.transaction,
      priorReturns,
    );
    if (!mounted) return;
    setState(() {
      _returnables = list;
      _loadingReturnables = false;
      _showReturnForm = true;
      _selectedIds.clear();
      _returnQty.clear();
    });
  }

  Future<void> _submitReturn() async {
    if (_processing) return;
    final reqs = <ReturnRequestItem>[];
    for (final info in _returnables) {
      if (!_selectedIds.contains(info.item.productId)) continue;
      final qty = _returnQty[info.item.productId] ?? 0;
      if (qty > 0) {
        reqs.add(
          ReturnRequestItem(
            productId: info.item.productId,
            productName: info.item.productName,
            quantity: qty,
          ),
        );
      }
    }
    if (reqs.isEmpty) {
      SnackbarHelper.showError(context, 'Pilih minimal 1 item untuk diretur');
      return;
    }

    setState(() => _processing = true);
    try {
      await widget.appState.transactionRepo.processReturn(
        originalTxId: widget.transaction.id,
        itemsToReturn: reqs,
      );
      widget.appState.notifyDataChanged();
      if (mounted) {
        Navigator.of(context).pop();
        SnackbarHelper.showSuccess(context, 'Retur barang berhasil diproses');
      }
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(
          context,
          e.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.transaction;
    final theme = Theme.of(context);
    final invNo = AppFormatters.generateInvoiceNumber(tx.id);
    final totalRetur = _returnables
        .where((r) => _selectedIds.contains(r.item.productId))
        .fold<int>(
          0,
          (sum, r) =>
              sum + r.unitRefundPrice * (_returnQty[r.item.productId] ?? 0),
        );

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invNo,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          AppFormatters.dateTimeShortFromIso(tx.date),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (!tx.isReturn)
                    IconButton(
                      tooltip: 'Cetak Ulang Struk',
                      icon: const Icon(Icons.print_outlined),
                      onPressed: () async {
                        try {
                          await widget.appState.printerService
                              .printSaleReceipt(tx, widget.appState.settings);
                          if (context.mounted) {
                            SnackbarHelper.showSuccess(
                                context, 'Struk berhasil dicetak');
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
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loadingReturnables
                  ? const Center(child: CircularProgressIndicator())
                  : !_showReturnForm
                      ? ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            _InfoRow('No Transaksi', invNo),
                            _InfoRow('Tanggal',
                                AppFormatters.dateTimeShortFromIso(tx.date)),
                            _InfoRow('Metode Bayar', tx.paymentMethod.label),
                            if (tx.customerName != null)
                              _InfoRow('Pelanggan', tx.customerName!),
                            if (tx.isReturn) _InfoRow('Tipe', 'RETUR BARANG'),
                            const Divider(height: 24),
                            const Text(
                              'Daftar Item',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 8),
                            ...tx.items.map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.productName,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600),
                                          ),
                                          Text(
                                            '${item.quantity} pcs x ${AppFormatters.rupiah(item.price)}',
                                            style: theme.textTheme.bodySmall,
                                          ),
                                          if (item.discountAmount > 0)
                                            Text(
                                              'Diskon: -${AppFormatters.rupiah(item.discountAmount)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      AppFormatters.rupiah(item.subtotal),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(height: 24),
                            _InfoRow(
                                'Subtotal', AppFormatters.rupiah(tx.subtotal)),
                            if (tx.totalDiscount > 0)
                              _InfoRow('Total Diskon',
                                  '-${AppFormatters.rupiah(tx.totalDiscount)}'),
                            if (tx.taxAmount > 0)
                              _InfoRow(
                                  'Pajak', AppFormatters.rupiah(tx.taxAmount)),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'TOTAL',
                                  style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  AppFormatters.rupiah(tx.total),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            if (tx.paymentMethod == PaymentMethod.cash &&
                                !tx.isReturn) ...[
                              const SizedBox(height: 8),
                              _InfoRow(
                                'Tunai',
                                AppFormatters.rupiah(tx.cashReceived ?? 0),
                              ),
                              _InfoRow(
                                'Kembalian',
                                AppFormatters.rupiah(tx.changeAmount ?? 0),
                              ),
                            ],
                            if (tx.paymentMethod == PaymentMethod.debt &&
                                !tx.isReturn &&
                                _debt != null) ...[
                              const Divider(height: 24),
                              _DebtSyncStatusBox(
                                debt: _debt!,
                                payments: _debtPayments,
                              ),
                            ],
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Pilih Item Retur',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                OutlinedButton(
                                  onPressed: () {
                                    setState(() {
                                      for (final r in _returnables) {
                                        if (r.remainingQty > 0) {
                                          _selectedIds.add(r.item.productId);
                                          _returnQty[r.item.productId] =
                                              r.remainingQty;
                                        }
                                      }
                                    });
                                  },
                                  child: const Text('Retur Semua Sisa'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ..._returnables.map((info) {
                              final id = info.item.productId;
                              final selected = _selectedIds.contains(id);
                              final disabled = info.remainingQty <= 0;
                              final qty = _returnQty[id] ?? 0;

                              return Card(
                                child: CheckboxListTile(
                                  value: selected,
                                  onChanged: disabled
                                      ? null
                                      : (checked) {
                                          setState(() {
                                            if (checked == true) {
                                              _selectedIds.add(id);
                                              _returnQty[id] =
                                                  info.remainingQty;
                                            } else {
                                              _selectedIds.remove(id);
                                              _returnQty[id] = 0;
                                            }
                                          });
                                        },
                                  title: Text(info.item.productName),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        disabled
                                            ? 'Sudah diretur semua'
                                            : 'Bisa diretur: ${info.remainingQty} pcs @ ${AppFormatters.rupiah(info.unitRefundPrice)}',
                                      ),
                                      if (selected && !disabled)
                                        Row(
                                          children: [
                                            IconButton(
                                              icon: const Icon(Icons.remove,
                                                  size: 18),
                                              onPressed: qty > 1
                                                  ? () => setState(() =>
                                                      _returnQty[id] = qty - 1)
                                                  : null,
                                            ),
                                            Text('$qty',
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700)),
                                            IconButton(
                                              icon: const Icon(Icons.add,
                                                  size: 18),
                                              onPressed: qty < info.remainingQty
                                                  ? () => setState(() =>
                                                      _returnQty[id] = qty + 1)
                                                  : null,
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
            ),
            if (!tx.isReturn && tx.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: !_showReturnForm
                    ? SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                          ),
                          onPressed: _openReturnForm,
                          icon: const Icon(Icons.replay_rounded),
                          label: const Text('Retur Barang'),
                        ),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  setState(() => _showReturnForm = false),
                              child: const Text('Batal'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red.shade600,
                              ),
                              onPressed:
                                  (_processing || totalRetur <= 0)
                                      ? null
                                      : _submitReturn,
                              child: Text(
                                _processing
                                    ? 'Proses...'
                                    : 'Retur (${AppFormatters.rupiah(totalRetur)})',
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _DebtSyncStatusBox extends StatelessWidget {
  const _DebtSyncStatusBox({
    required this.debt,
    required this.payments,
  });

  final DebtRecord debt;
  final List<DebtPaymentRecord> payments;

  @override
  Widget build(BuildContext context) {
    final isPaid = debt.status == DebtStatus.paid || debt.remainingAmount <= 0;
    final hasPartial = !isPaid && debt.paidAmount > 0;
    final statusColor = isPaid
        ? Colors.green.shade700
        : (debt.status == DebtStatus.overdue
            ? Colors.red.shade700
            : (hasPartial ? Colors.blue.shade700 : Colors.orange.shade800));
    final statusLabel = isPaid
        ? 'TELAH LUNAS'
        : (debt.status == DebtStatus.overdue
            ? 'JATUH TEMPO'
            : (hasPartial ? 'SEDANG DICICIL' : 'BELUM LUNAS'));

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Status Hutang Pelanggan',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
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
          const SizedBox(height: 8),
          _InfoRow('Total Hutang Awal', AppFormatters.rupiah(debt.amount)),
          _InfoRow('Sudah Dibayar / Cicil',
              AppFormatters.rupiah(debt.paidAmount)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Sisa Hutang',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: statusColor,
                ),
              ),
              Text(
                isPaid
                    ? 'Rp 0 (Lunas)'
                    : AppFormatters.rupiah(debt.remainingAmount),
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: statusColor,
                ),
              ),
            ],
          ),
          if (payments.isNotEmpty) ...[
            const Divider(height: 16),
            const Text(
              'Riwayat Cicilan:',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
            const SizedBox(height: 4),
            ...payments.map(
              (p) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppFormatters.dateTimeShortFromIso(p.date),
                      style: const TextStyle(fontSize: 12),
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
            ),
          ],
        ],
      ),
    );
  }
}
