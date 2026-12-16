import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../domain/models/transaction.dart';
import '../../../../services/whatsapp_service.dart';
import '../../../core/app_state.dart';

class CheckoutSuccessDialog extends StatefulWidget {
  const CheckoutSuccessDialog({
    super.key,
    required this.transaction,
    required this.appState,
  });

  final TransactionRecord transaction;
  final AppState appState;

  @override
  State<CheckoutSuccessDialog> createState() => _CheckoutSuccessDialogState();
}

class _CheckoutSuccessDialogState extends State<CheckoutSuccessDialog> {
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    if (widget.appState.settings.printReceipt) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _printReceipt());
    }
  }

  Future<void> _printReceipt() async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      await widget.appState.printerService.printSaleReceipt(
        widget.transaction,
        widget.appState.settings,
      );
      if (mounted) {
        SnackbarHelper.showSuccess(context, 'Struk berhasil dicetak');
      }
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(
          context,
          e.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _sendWhatsApp() async {
    var phone = widget.transaction.customerPhone ?? '';
    var custName = widget.transaction.customerName ?? 'Pelanggan';

    if (phone.trim().isEmpty) {
      final controller = TextEditingController();
      final entered = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nomor WhatsApp'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Nomor WA Pelanggan',
              hintText: '08xxxxxxxxxx',
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Kirim'),
            ),
          ],
        ),
      );
      if (entered == null || entered.isEmpty) return;
      phone = entered;
    }

    final msg = WhatsAppService.buildReceiptMessage(
      customerName: custName,
      transaction: widget.transaction,
      storeName: widget.appState.settings.storeName,
    );
    final launched =
        await WhatsAppService.openWhatsApp(phone: phone, message: msg);
    if (!launched && mounted) {
      SnackbarHelper.showError(context, 'Gagal membuka WhatsApp');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.transaction;
    final theme = Theme.of(context);

    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_rounded,
                color: Colors.green, size: 36),
          ),
          const SizedBox(height: 14),
          const Text(
            'Transaksi Berhasil!',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            AppFormatters.generateInvoiceNumber(tx.id),
            style: theme.textTheme.labelMedium?.copyWith(
              fontFamily: 'monospace',
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            AppFormatters.rupiah(tx.total),
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: theme.colorScheme.primary,
            ),
          ),
          if (tx.paymentMethod == PaymentMethod.cash)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Kembalian: ${AppFormatters.rupiah(tx.changeAmount ?? 0)}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (tx.paymentMethod == PaymentMethod.debt)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Chip(
                label: const Text('Dicatat sebagai hutang',
                    style: TextStyle(fontSize: 12)),
                backgroundColor: Colors.orange.withValues(alpha: 0.15),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _printing ? null : _printReceipt,
                  icon: _printing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.print_outlined, size: 18),
                  label: Text(_printing ? 'Cetak...' : 'Cetak'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sendWhatsApp,
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: const Text('Kirim WA'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Transaksi Baru'),
            ),
          ),
        ],
      ),
    );
  }
}
