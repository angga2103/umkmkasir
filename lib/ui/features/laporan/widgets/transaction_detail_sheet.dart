import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/transaction.dart';
import '../../../../domain/services/return_calculator.dart';
import '../../../core/app_state.dart';

class TransactionDetailSheet extends StatefulWidget {
  const TransactionDetailSheet({
    super.key,
    required this.transaction,
    required this.appState,
  });

  final TransactionRecord transaction;
  final AppState appState;

  @override
  State<TransactionDetailSheet> createState() => _TransactionDetailSheetState();
}

class _TransactionDetailSheetState extends State<TransactionDetailSheet> {
  bool _showReturnForm = false;
  bool _loadingReturnables = false;
  bool _processing = false;
  List<ReturnableItemInfo> _returnables = const [];
  final Map<String, int> _returnQty = {};
  final Set<String> _selectedIds = {};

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
