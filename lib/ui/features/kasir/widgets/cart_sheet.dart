import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/transaction.dart';
import '../../../../domain/services/cart_calculator.dart';

class CartSheet extends StatefulWidget {
  const CartSheet({
    super.key,
    required this.cart,
    required this.taxPercent,
    required this.onUpdateQty,
    required this.onToggleWholesale,
    required this.onSetDiscount,
    required this.onClearCart,
    required this.onProceedToPay,
  });

  final List<CartItem> cart;
  final int taxPercent;
  final void Function(String productId, int qty) onUpdateQty;
  final void Function(String productId, bool useWholesale) onToggleWholesale;
  final void Function(String productId, DiscountType? type, int? value)
      onSetDiscount;
  final VoidCallback onClearCart;
  final VoidCallback onProceedToPay;

  @override
  State<CartSheet> createState() => _CartSheetState();
}

class _CartSheetState extends State<CartSheet> {
  String? _editingDiscountId;
  DiscountType _discType = DiscountType.nominal;
  final TextEditingController _discController = TextEditingController();

  @override
  void dispose() {
    _discController.dispose();
    super.dispose();
  }

  Future<void> _openDirectQtyDialog(CartItem item) async {
    final result = await showDialog<int>(
      context: context,
      builder: (_) => _DirectQtyDialog(item: item),
    );
    if (!mounted) return;
    if (result != null) {
      widget.onUpdateQty(item.productId, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totals = CartCalculator.computeTotals(
      widget.cart,
      taxPercent: widget.taxPercent,
    );

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.84,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
              child: Row(
                children: [
                  Text(
                    'Keranjang (${totals.itemCount} item)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: widget.onClearCart,
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: const Text('Kosongkan',
                        style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: widget.cart.length,
                separatorBuilder: (_, index) => const SizedBox(height: 10),
                itemBuilder: (ctx, index) {
                  final item = widget.cart[index];
                  final isEditingDisc = _editingDiscountId == item.productId;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            item.productName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        if (item.discountAmount > 0) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: theme.colorScheme.primary
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'PROMO',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${AppFormatters.rupiah(item.activeUnitPrice)} / pcs'
                                      '${item.useWholesale ? ' (Grosir)' : ''}'
                                      '  •  Stok: ${item.maxStock}',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    if (item.discountAmount > 0)
                                      Text(
                                        'Diskon: -${AppFormatters.rupiah(item.discountAmount)}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: theme.colorScheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                AppFormatters.rupiah(item.subtotal),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (item.wholesalePrice > 0)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: FilterChip(
                                    label: const Text('Grosir',
                                        style: TextStyle(fontSize: 11)),
                                    selected: item.useWholesale,
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (v) => widget.onToggleWholesale(
                                      item.productId,
                                      v,
                                    ),
                                  ),
                                ),
                              ActionChip(
                                avatar: const Icon(Icons.local_offer_outlined,
                                    size: 14),
                                label: const Text('Diskon',
                                    style: TextStyle(fontSize: 11)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  setState(() {
                                    if (isEditingDisc) {
                                      _editingDiscountId = null;
                                    } else {
                                      _editingDiscountId = item.productId;
                                      _discType = item.discountType ??
                                          DiscountType.nominal;
                                      _discController.text =
                                          item.discountValue > 0
                                              ? item.discountValue.toString()
                                              : '';
                                    }
                                  });
                                },
                              ),
                              const Spacer(),
                              IconButton.outlined(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.remove, size: 18),
                                onPressed: () => widget.onUpdateQty(
                                  item.productId,
                                  item.quantity - 1,
                                ),
                              ),
                              InkWell(
                                key: ValueKey('qty-tap-${item.productId}'),
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _openDirectQtyDialog(item),
                                child: Container(
                                  constraints: const BoxConstraints(minWidth: 44),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary
                                        .withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Text(
                                    '${item.quantity}',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton.outlined(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.add, size: 18),
                                onPressed: item.quantity >= item.maxStock
                                    ? null
                                    : () => widget.onUpdateQty(
                                          item.productId,
                                          item.quantity + 1,
                                        ),
                              ),
                            ],
                          ),
                          if (isEditingDisc) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                SegmentedButton<DiscountType>(
                                  segments: const [
                                    ButtonSegment(
                                      value: DiscountType.nominal,
                                      label: Text('Rp'),
                                    ),
                                    ButtonSegment(
                                      value: DiscountType.percent,
                                      label: Text('%'),
                                    ),
                                  ],
                                  selected: {_discType},
                                  onSelectionChanged: (s) {
                                    setState(() => _discType = s.first);
                                  },
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _discController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText:
                                          _discType == DiscountType.percent
                                              ? '0 - 100%'
                                              : 'Nominal / item',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: () {
                                    final val =
                                        int.tryParse(_discController.text) ?? 0;
                                    widget.onSetDiscount(
                                      item.productId,
                                      val > 0 ? _discType : null,
                                      val > 0 ? val : null,
                                    );
                                    setState(() => _editingDiscountId = null);
                                  },
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(top: BorderSide(color: theme.dividerColor)),
              ),
              child: Column(
                children: [
                  if (totals.totalDiscount > 0)
                    _SummaryRow(
                      label: 'Total Diskon',
                      value: '-${AppFormatters.rupiah(totals.totalDiscount)}',
                      color: theme.colorScheme.primary,
                    ),
                  if (totals.taxAmount > 0)
                    _SummaryRow(
                      label: 'Pajak (${widget.taxPercent}%)',
                      value: AppFormatters.rupiah(totals.taxAmount),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        AppFormatters.rupiah(totals.total),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: widget.onProceedToPay,
                      child: const Text('LANJUT BAYAR'),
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

class _DirectQtyDialog extends StatefulWidget {
  const _DirectQtyDialog({required this.item});

  final CartItem item;

  @override
  State<_DirectQtyDialog> createState() => _DirectQtyDialogState();
}

class _DirectQtyDialogState extends State<_DirectQtyDialog> {
  late final TextEditingController _qtyCtrl;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final initialText = '${widget.item.quantity}';
    _qtyCtrl = TextEditingController(text: initialText)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: initialText.length,
      );
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _qtyCtrl.text.trim();
    final parsed = int.tryParse(raw);
    if (parsed == null) {
      setState(() => _errorMsg = 'Masukkan angka yang valid');
      return;
    }
    if (parsed < 0) {
      setState(() => _errorMsg = 'Kuantitas tidak boleh negatif');
      return;
    }
    if (parsed > widget.item.maxStock) {
      setState(
        () => _errorMsg =
            'Melebihi stok tersedia (maks ${widget.item.maxStock} pcs)',
      );
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.item.productName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Stok tersedia: ${widget.item.maxStock} pcs • Masukkan 0 untuk hapus item',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _qtyCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_errorMsg != null) {
                setState(() => _errorMsg = null);
              }
            },
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              labelText: 'Jumlah Kuantitas',
              errorText: _errorMsg,
            ),
          ),
        ],
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Terapkan'),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
