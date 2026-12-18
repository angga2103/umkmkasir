import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/snackbar_helper.dart';
import '../../../../domain/models/cash_entry.dart';
import '../../../core/app_state.dart';

class CashEntryFormSheet extends StatefulWidget {
  const CashEntryFormSheet({
    super.key,
    required this.appState,
    this.initialType = CashEntryType.expense,
    this.existing,
  });

  final AppState appState;
  final CashEntryType initialType;
  final CashEntry? existing;

  @override
  State<CashEntryFormSheet> createState() => _CashEntryFormSheetState();
}

class _CashEntryFormSheetState extends State<CashEntryFormSheet> {
  late CashEntryType _type;
  late String _category;
  late CashPaymentChannel _channel;
  late bool _affectsProfit;
  late final TextEditingController _descCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _refCtrl;
  late final TextEditingController _notesCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _type = ex?.type ?? widget.initialType;
    final options = CashCategories.forType(_type);
    _category = ex?.category ?? options.first.name;
    _channel = ex?.paymentChannel ?? CashPaymentChannel.cash;
    _affectsProfit = ex?.affectsProfit ?? options.first.affectsProfitDefault;
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _amountCtrl = TextEditingController(
      text: ex != null ? '${ex.amount}' : '',
    );
    _refCtrl = TextEditingController(text: ex?.referenceNo ?? '');
    _notesCtrl = TextEditingController(text: ex?.notes ?? '');
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _changeType(CashEntryType nextType) {
    if (_type == nextType) return;
    final options = CashCategories.forType(nextType);
    setState(() {
      _type = nextType;
      _category = options.first.name;
      _affectsProfit = options.first.affectsProfitDefault;
    });
  }

  void _selectCategory(CashCategoryOption opt) {
    setState(() {
      _category = opt.name;
      _affectsProfit = opt.affectsProfitDefault;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final desc = _descCtrl.text.trim();
    final rawAmt = _amountCtrl.text.replaceAll(RegExp(r'\D'), '');
    final amount = int.tryParse(rawAmt) ?? 0;

    if (desc.isEmpty) {
      SnackbarHelper.showError(context, 'Deskripsi kas wajib diisi');
      return;
    }
    if (amount <= 0) {
      SnackbarHelper.showError(context, 'Nominal harus lebih dari 0');
      return;
    }

    setState(() => _saving = true);
    try {
      final ex = widget.existing;
      if (ex == null) {
        await widget.appState.reportRepo.addCashEntry(
          type: _type,
          category: _category,
          description: desc,
          amount: amount,
          paymentChannel: _channel,
          affectsProfit: _affectsProfit,
          referenceNo: _refCtrl.text,
          recordedBy: widget.appState.activeUser.displayName,
          notes: _notesCtrl.text,
        );
      } else {
        await widget.appState.reportRepo.updateCashEntry(
          CashEntry(
            id: ex.id,
            date: ex.date,
            localDate: ex.localDate,
            type: _type,
            category: _category,
            description: desc,
            amount: amount,
            paymentChannel: _channel,
            affectsProfit: _affectsProfit,
            referenceNo: _refCtrl.text,
            recordedBy: ex.recordedBy.isEmpty
                ? widget.appState.activeUser.displayName
                : ex.recordedBy,
            notes: _notesCtrl.text,
            createdAt: ex.createdAt,
            updatedAt: DateTime.now().toIso8601String(),
          ),
        );
      }
      widget.appState.notifyDataChanged();
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        SnackbarHelper.showError(context, 'Gagal menyimpan catatan kas: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = CashCategories.forType(_type);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null
                    ? 'Catat Arus Kas'
                    : 'Edit Catatan Kas',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<CashEntryType>(
                segments: const [
                  ButtonSegment(
                    value: CashEntryType.income,
                    icon: Icon(Icons.arrow_downward_rounded),
                    label: Text('Pemasukan Kas'),
                  ),
                  ButtonSegment(
                    value: CashEntryType.expense,
                    icon: Icon(Icons.arrow_upward_rounded),
                    label: Text('Pengeluaran Kas'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (sel) => _changeType(sel.first),
              ),
              const SizedBox(height: 12),
              Text(
                'Kategori',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: options.map((opt) {
                  final selected = _category == opt.name;
                  return ChoiceChip(
                    label: Text(opt.name, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (_) => _selectCategory(opt),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descCtrl,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Deskripsi / Uraian *',
                  hintText: _type.isIncome
                      ? 'Misal: Modal awal laci pagi / Jasa bungkus kado'
                      : 'Misal: Token listrik / Beli plastik & galon',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
                decoration: const InputDecoration(
                  labelText: 'Nominal (Rp) *',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<CashPaymentChannel>(
                initialValue: _channel,
                decoration: const InputDecoration(labelText: 'Sumber / Kanal Kas'),
                items: CashPaymentChannel.values
                    .map(
                      (c) => DropdownMenuItem(value: c, child: Text(c.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _channel = v);
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _type.isIncome
                      ? 'Masuk perhitungan Laba Usaha'
                      : 'Kurangi Laba Bersih Usaha',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  _affectsProfit
                      ? 'Tercatat di Laporan Arus Kas DAN Laba Rugi.'
                      : 'Hanya mutasi kas/modal/prive (tidak mengubah Laba Rugi).',
                  style: theme.textTheme.bodySmall,
                ),
                value: _affectsProfit,
                onChanged: (v) => setState(() => _affectsProfit = v),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _refCtrl,
                decoration: const InputDecoration(
                  labelText: 'No. Nota / Referensi (Opsional)',
                  hintText: 'Contoh: NOTA-012 / PLN',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Catatan Tambahan (Opsional)',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: Icon(
                  _type.isIncome
                      ? Icons.add_circle_outline
                      : Icons.remove_circle_outline,
                ),
                label: Text(_saving ? 'Menyimpan...' : 'Simpan Catatan Kas'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
