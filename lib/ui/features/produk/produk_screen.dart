import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/product.dart';
import '../../../services/barcode_scanner_page.dart';
import '../../core/app_state.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';

class ProdukScreen extends StatefulWidget {
  const ProdukScreen({super.key});

  @override
  State<ProdukScreen> createState() => _ProdukScreenState();
}

class _ProdukScreenState extends State<ProdukScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String _searchQuery = '';
  String _filterCategory = 'semua';

  List<Product> _products = const [];
  List<Category> _categories = const [];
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
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData(AppState state) async {
    final [prods, cats] = await Future.wait([
      state.productRepo.getProducts(),
      state.productRepo.getCategories(),
    ]);
    if (!mounted) return;
    setState(() {
      _products = prods as List<Product>;
      _categories = cats as List<Category>;
      _loading = false;
    });
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _searchQuery = val.trim().toLowerCase());
    });
  }

  Future<void> _openProductForm({Product? existing}) async {
    final state = context.read<AppState>();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ProductFormSheet(
        existing: existing,
        categories: _categories,
        onSave: (product) => state.productRepo.saveProduct(product),
      ),
    );
    if (saved == true) {
      state.notifyDataChanged();
      if (mounted) {
        SnackbarHelper.showSuccess(
          context,
          existing == null ? 'Produk ditambahkan' : 'Produk diperbarui',
        );
      }
    }
  }

  Future<void> _openCategoryManager() async {
    final state = context.read<AppState>();
    final ctrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kelola Kategori',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: ctrl,
                          decoration: const InputDecoration(
                            labelText: 'Nama Kategori Baru',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          try {
                            await state.productRepo.saveCategory(ctrl.text);
                            ctrl.clear();
                            state.notifyDataChanged();
                            final latest =
                                await state.productRepo.getCategories();
                            setState(() => _categories = latest);
                            setSheetState(() {});
                          } catch (e) {
                            if (ctx.mounted) {
                              SnackbarHelper.showError(
                                ctx,
                                e.toString().replaceFirst('Bad state: ', ''),
                              );
                            }
                          }
                        },
                        child: const Text('Tambah'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _categories.length,
                      itemBuilder: (_, idx) {
                        final cat = _categories[idx];
                        return ListTile(
                          dense: true,
                          title: Text(cat.name),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.red),
                            onPressed: () async {
                              await state.productRepo.deleteCategory(cat.id);
                              state.notifyDataChanged();
                              final latest =
                                  await state.productRepo.getCategories();
                              setState(() => _categories = latest);
                              setSheetState(() {});
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    ctrl.dispose();
  }

  Future<void> _deleteProduct(Product product) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Hapus Produk?',
      message: 'Yakin ingin menghapus "${product.name}"?',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    final state = context.read<AppState>();
    await state.productRepo.deleteProduct(product.id);
    state.notifyDataChanged();
    if (mounted) SnackbarHelper.showSuccess(context, 'Produk dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outOfStock = _products.where((p) => p.isOutOfStock).length;
    final lowStock = _products.where((p) => p.isLowStock).length;

    final filtered = _products.where((p) {
      final matchCat =
          _filterCategory == 'semua' || p.category == _filterCategory;
      final matchSearch = _searchQuery.isEmpty ||
          p.name.toLowerCase().contains(_searchQuery) ||
          (p.barcode ?? '').toLowerCase().contains(_searchQuery);
      return matchCat && matchSearch;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Produk (${_products.length})'),
        actions: [
          TextButton(
            onPressed: _openCategoryManager,
            child: const Text('Kategori'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: () => _openProductForm(),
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
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Cari nama atau barcode produk...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: () async {
                          final code = await Navigator.of(context).push<String>(
                            MaterialPageRoute(
                              builder: (_) => const BarcodeScannerPage(),
                            ),
                          );
                          if (code != null && mounted) {
                            _searchController.text = code;
                            setState(() => _searchQuery = code.toLowerCase());
                          }
                        },
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: const Text('Semua'),
                          selected: _filterCategory == 'semua',
                          onSelected: (_) =>
                              setState(() => _filterCategory = 'semua'),
                        ),
                      ),
                      ..._categories.map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(c.name),
                            selected: _filterCategory == c.name,
                            onSelected: (_) =>
                                setState(() => _filterCategory = c.name),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (outOfStock > 0 || lowStock > 0)
                  Container(
                    margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: Colors.red.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: Colors.red, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            [
                              if (outOfStock > 0) '$outOfStock produk habis',
                              if (lowStock > 0) '$lowStock produk hampir habis',
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.red,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: filtered.isEmpty
                      ? EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'Belum ada produk',
                          actionLabel: 'Tambah Produk',
                          onAction: () => _openProductForm(),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: filtered.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final p = filtered[idx];
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                p.name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                ),
                                              ),
                                              if (p.isOutOfStock)
                                                _Badge('Habis', Colors.red),
                                              if (p.isLowStock)
                                                _Badge('Menipis', Colors.orange),
                                              if (p.isConsignment)
                                                _Badge('Titipan', Colors.teal),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            p.category +
                                                (p.barcode != null
                                                    ? ' • ${p.barcode}'
                                                    : ''),
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 16,
                                            runSpacing: 4,
                                            children: [
                                              _PriceCol(
                                                label: 'Jual',
                                                value: AppFormatters.rupiah(
                                                    p.sellPrice),
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                              _PriceCol(
                                                label: 'Beli',
                                                value: AppFormatters.rupiah(
                                                    p.buyPrice),
                                              ),
                                              _PriceCol(
                                                label: 'Stok',
                                                value:
                                                    '${p.stock} / min ${p.minStock}',
                                                color: p.isOutOfStock
                                                    ? Colors.red
                                                    : p.isLowStock
                                                        ? Colors.orange.shade700
                                                        : null,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.edit_outlined),
                                          onPressed: () =>
                                              _openProductForm(existing: p),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            color: Colors.red,
                                          ),
                                          onPressed: () => _deleteProduct(p),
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
              ],
            ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _PriceCol extends StatelessWidget {
  const _PriceCol({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _ProductFormSheet extends StatefulWidget {
  const _ProductFormSheet({
    this.existing,
    required this.categories,
    required this.onSave,
  });

  final Product? existing;
  final List<Category> categories;
  final Future<Product> Function(Product product) onSave;

  @override
  State<_ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<_ProductFormSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _sellCtrl;
  late final TextEditingController _buyCtrl;
  late final TextEditingController _wholesaleCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _minStockCtrl;
  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _supplierNameCtrl;
  late final TextEditingController _supplierPhoneCtrl;
  late final TextEditingController _marginPctCtrl;
  late final TextEditingController _marginNomCtrl;
  late final TextEditingController _notesCtrl;

  String _category = '';
  bool _isConsignment = false;
  ConsignmentSystem _consSystem = ConsignmentSystem.bagiHasil;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _sellCtrl = TextEditingController(
        text: p != null && p.sellPrice > 0 ? '${p.sellPrice}' : '');
    _buyCtrl = TextEditingController(
        text: p != null && p.buyPrice > 0 ? '${p.buyPrice}' : '');
    _wholesaleCtrl = TextEditingController(
        text: p != null && p.wholesalePrice > 0 ? '${p.wholesalePrice}' : '');
    _stockCtrl = TextEditingController(text: p != null ? '${p.stock}' : '');
    _minStockCtrl =
        TextEditingController(text: p != null ? '${p.minStock}' : '5');
    _barcodeCtrl = TextEditingController(text: p?.barcode ?? '');
    _supplierNameCtrl = TextEditingController(text: p?.supplierName ?? '');
    _supplierPhoneCtrl = TextEditingController(text: p?.supplierPhone ?? '');
    _marginPctCtrl = TextEditingController(
        text: p != null && p.marginPercent > 0 ? '${p.marginPercent}' : '');
    _marginNomCtrl = TextEditingController(
        text: p != null && p.marginNominal > 0 ? '${p.marginNominal}' : '');
    _notesCtrl = TextEditingController(text: p?.notes ?? '');

    _category = p?.category ??
        (widget.categories.isNotEmpty ? widget.categories.first.name : '');
    _isConsignment = p?.isConsignment ?? false;
    _consSystem = p?.consignmentSystem ?? ConsignmentSystem.bagiHasil;
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _sellCtrl,
      _buyCtrl,
      _wholesaleCtrl,
      _stockCtrl,
      _minStockCtrl,
      _barcodeCtrl,
      _supplierNameCtrl,
      _supplierPhoneCtrl,
      _marginPctCtrl,
      _marginNomCtrl,
      _notesCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_nameCtrl.text.trim().isEmpty || _category.trim().isEmpty) {
      SnackbarHelper.showError(context, 'Nama produk & kategori wajib diisi');
      return;
    }

    setState(() => _saving = true);
    try {
      final product = Product(
        id: widget.existing?.id ?? '',
        name: _nameCtrl.text.trim(),
        category: _category.trim(),
        buyPrice: int.tryParse(_buyCtrl.text) ?? 0,
        sellPrice: int.tryParse(_sellCtrl.text) ?? 0,
        wholesalePrice: int.tryParse(_wholesaleCtrl.text) ?? 0,
        stock: int.tryParse(_stockCtrl.text) ?? 0,
        minStock: int.tryParse(_minStockCtrl.text) ?? 5,
        barcode: _barcodeCtrl.text.trim().isEmpty
            ? null
            : _barcodeCtrl.text.trim(),
        isConsignment: _isConsignment,
        supplierName: _isConsignment ? _supplierNameCtrl.text.trim() : null,
        supplierPhone: _isConsignment ? _supplierPhoneCtrl.text.trim() : null,
        consignmentSystem: _consSystem,
        marginPercent: int.tryParse(_marginPctCtrl.text) ?? 0,
        marginNominal: int.tryParse(_marginNomCtrl.text) ?? 0,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        createdAt: widget.existing?.createdAt ?? '',
        updatedAt: '',
      );
      await widget.onSave(product);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) SnackbarHelper.showError(context, 'Gagal menyimpan produk');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catNames = {
      ...widget.categories.map((c) => c.name),
      if (_category.isNotEmpty) _category,
    }.toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'Tambah Produk' : 'Edit Produk',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Produk *'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: catNames.contains(_category) ? _category : null,
                decoration: const InputDecoration(labelText: 'Kategori *'),
                items: catNames
                    .map((n) => DropdownMenuItem(value: n, child: Text(n)))
                    .toList(),
                onChanged: (v) => setState(() => _category = v ?? ''),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _sellCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Harga Jual'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _buyCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Harga Beli'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wholesaleCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Harga Grosir'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _barcodeCtrl,
                      decoration: InputDecoration(
                        labelText: 'Barcode',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.qr_code_scanner),
                          onPressed: () async {
                            final code = await Navigator.of(context).push<String>(
                              MaterialPageRoute(
                                builder: (_) => const BarcodeScannerPage(),
                              ),
                            );
                            if (code != null && mounted) {
                              _barcodeCtrl.text = code;
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _stockCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Stok'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _minStockCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Stok Minimum'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Barang Titipan / Konsinyasi'),
                value: _isConsignment,
                onChanged: (v) => setState(() => _isConsignment = v),
              ),
              if (_isConsignment) ...[
                TextField(
                  controller: _supplierNameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Supplier'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _supplierPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'No HP Supplier'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<ConsignmentSystem>(
                  initialValue: _consSystem,
                  decoration:
                      const InputDecoration(labelText: 'Sistem Konsinyasi'),
                  items: ConsignmentSystem.values
                      .map((s) =>
                          DropdownMenuItem(value: s, child: Text(s.label)))
                      .toList(),
                  onChanged: (v) => setState(
                    () => _consSystem = v ?? ConsignmentSystem.bagiHasil,
                  ),
                ),
                const SizedBox(height: 10),
                if (_consSystem == ConsignmentSystem.bagiHasil)
                  TextField(
                    controller: _marginPctCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Margin Warung (%)'),
                  )
                else
                  TextField(
                    controller: _marginNomCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Margin per Item (Rp)'),
                  ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration:
                    const InputDecoration(labelText: 'Catatan (Opsional)'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? 'Menyimpan...' : 'Simpan Produk'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
