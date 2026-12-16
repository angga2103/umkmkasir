import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/customer.dart';
import '../../../../domain/models/transaction.dart';

class PaymentConfirmationData {
  const PaymentConfirmationData({
    required this.method,
    this.cashReceived,
    this.customer,
    this.customerNameOverride,
    this.dueDate,
    this.allowOverLimit = false,
  });

  final PaymentMethod method;
  final int? cashReceived;
  final Customer? customer;
  final String? customerNameOverride;
  final String? dueDate;
  final bool allowOverLimit;
}

class PaymentSheet extends StatefulWidget {
  const PaymentSheet({
    super.key,
    required this.totalAmount,
    required this.customers,
    required this.onConfirm,
  });

  final int totalAmount;
  final List<Customer> customers;
  final Future<void> Function(PaymentConfirmationData data) onConfirm;

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  PaymentMethod _method = PaymentMethod.cash;
  final TextEditingController _cashController = TextEditingController();
  final TextEditingController _custSearchController = TextEditingController();
  final TextEditingController _walkInNameController = TextEditingController();
  Customer? _selectedCustomer;
  DateTime? _dueDate;
  bool _processing = false;

  @override
  void dispose() {
    _cashController.dispose();
    _custSearchController.dispose();
    _walkInNameController.dispose();
    super.dispose();
  }

  int get _cashNum =>
      int.tryParse(_cashController.text.replaceAll(RegExp(r'\D'), '')) ?? 0;

  List<int> get _quickCashAmounts {
    final t = widget.totalAmount;
    final candidates = <int>{
      t,
      ((t + 4999) ~/ 5000) * 5000,
      ((t + 9999) ~/ 10000) * 10000,
      ((t + 49999) ~/ 50000) * 50000,
    }.where((v) => v >= t && v > 0).toList()
      ..sort();
    return candidates.take(3).toList();
  }

  Future<void> _submit() async {
    if (_processing) return;
    if (_method == PaymentMethod.cash && _cashNum < widget.totalAmount) {
      return;
    }
    if (_method == PaymentMethod.debt && _selectedCustomer == null) {
      return;
    }

    var allowOverLimit = false;
    if (_method == PaymentMethod.debt &&
        _selectedCustomer != null &&
        _selectedCustomer!.willExceedLimit(widget.totalAmount)) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Melebihi Limit Hutang'),
          content: Text(
            'Hutang ${_selectedCustomer!.name} akan menjadi '
            '${AppFormatters.rupiah(_selectedCustomer!.totalDebt + widget.totalAmount)}, '
            'melebihi batas ${AppFormatters.rupiah(_selectedCustomer!.debtLimit)}. Tetap lanjutkan?',
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tetap Catat'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
      allowOverLimit = true;
    }

    final walkInName = _walkInNameController.text.trim();
    // Check if walk-in name matches a selected registered customer
    final matchedCustomer = _method == PaymentMethod.debt
        ? _selectedCustomer
        : (_selectedCustomer != null &&
                _selectedCustomer!.name.toLowerCase() ==
                    walkInName.toLowerCase()
            ? _selectedCustomer
            : null);

    setState(() => _processing = true);
    try {
      await widget.onConfirm(
        PaymentConfirmationData(
          method: _method,
          cashReceived: _method == PaymentMethod.cash ? _cashNum : null,
          customer: matchedCustomer,
          customerNameOverride:
              matchedCustomer == null && walkInName.isNotEmpty
                  ? walkInName
                  : null,
          dueDate: _dueDate != null ? AppFormatters.localDayKey(_dueDate!) : null,
          allowOverLimit: allowOverLimit,
        ),
      );
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final change = _cashNum - widget.totalAmount;
    final query = _custSearchController.text.toLowerCase();
    final filteredCusts = widget.customers.where((c) {
      if (query.isEmpty) return true;
      return c.name.toLowerCase().contains(query) || c.phone.contains(query);
    }).toList();

    final canConfirm = !_processing &&
        ((_method == PaymentMethod.cash && _cashNum >= widget.totalAmount) ||
            _method == PaymentMethod.qris ||
            (_method == PaymentMethod.debt && _selectedCustomer != null));

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pembayaran',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text('Total Belanja', style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(
                      AppFormatters.rupiah(widget.totalAmount),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SegmentedButton<PaymentMethod>(
                segments: const [
                  ButtonSegment(
                    value: PaymentMethod.cash,
                    icon: Icon(Icons.payments_outlined),
                    label: Text('Tunai'),
                  ),
                  ButtonSegment(
                    value: PaymentMethod.qris,
                    icon: Icon(Icons.qr_code_2),
                    label: Text('QRIS'),
                  ),
                  ButtonSegment(
                    value: PaymentMethod.debt,
                    icon: Icon(Icons.credit_card),
                    label: Text('Hutang'),
                  ),
                ],
                selected: {_method},
                onSelectionChanged: (s) => setState(() => _method = s.first),
              ),
              const SizedBox(height: 14),
              if (_method != PaymentMethod.debt) ...[
                TextField(
                  controller: _walkInNameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Nama Pelanggan (Opsional)',
                    hintText: 'Kosongkan untuk pelanggan umum',
                    prefixIcon: const Icon(Icons.person_outline),
                    suffixIcon: _walkInNameController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _walkInNameController.clear();
                              _selectedCustomer = null;
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (widget.customers.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.customers.take(8).length,
                      separatorBuilder: (_, idx) => const SizedBox(width: 6),
                      itemBuilder: (_, idx) {
                        final c = widget.customers[idx];
                        final selected = _selectedCustomer?.id == c.id &&
                            _walkInNameController.text == c.name;
                        return ActionChip(
                          label: Text(
                            c.name,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          onPressed: () {
                            _selectedCustomer = c;
                            _walkInNameController.text = c.name;
                            setState(() {});
                          },
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
              if (_method == PaymentMethod.cash) ...[
                TextField(
                  controller: _cashController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Uang Diterima (Rp)',
                    prefixText: 'Rp ',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _quickCashAmounts.map((amt) {
                    return ActionChip(
                      label: Text(AppFormatters.rupiah(amt)),
                      onPressed: () {
                        _cashController.text = amt.toString();
                        setState(() {});
                      },
                    );
                  }).toList(),
                ),
                if (_cashNum > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (change >= 0 ? Colors.green : Colors.red)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      change >= 0
                          ? 'Kembalian: ${AppFormatters.rupiah(change)}'
                          : 'Kurang: ${AppFormatters.rupiah(-change)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: change >= 0
                            ? Colors.green.shade700
                            : Colors.red.shade700,
                      ),
                    ),
                  ),
                ],
              ],
              if (_method == PaymentMethod.qris)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Pastikan pembayaran QRIS sudah masuk sebelum konfirmasi.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_method == PaymentMethod.debt) ...[
                TextField(
                  controller: _custSearchController,
                  decoration: const InputDecoration(
                    labelText: 'Cari Pelanggan (Wajib untuk Hutang)',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredCusts.length,
                    itemBuilder: (_, idx) {
                      final c = filteredCusts[idx];
                      final selected = _selectedCustomer?.id == c.id;
                      return ListTile(
                        dense: true,
                        selected: selected,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        title: Text(c.name,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${c.phone} • Hutang: ${AppFormatters.rupiah(c.totalDebt)} / ${AppFormatters.rupiah(c.debtLimit)}',
                        ),
                        trailing: selected
                            ? Icon(Icons.check_circle,
                                color: theme.colorScheme.primary)
                            : null,
                        onTap: () => setState(() => _selectedCustomer = c),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.now().add(const Duration(days: 7)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setState(() => _dueDate = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    _dueDate == null
                        ? 'Atur Jatuh Tempo (Opsional)'
                        : 'Jatuh tempo: ${AppFormatters.dateShort(_dueDate!)}',
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: canConfirm ? _submit : null,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                child: Text(
                  _processing ? 'MEMPROSES...' : 'KONFIRMASI BAYAR',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
