import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/customer.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/transaction.dart';
import '../../../domain/services/cart_calculator.dart';
import '../../../services/barcode_scanner_page.dart';
import '../../core/app_state.dart';
import '../../core/widgets/empty_state.dart';
import 'widgets/cart_sheet.dart';
import 'widgets/checkout_success_dialog.dart';
import 'widgets/payment_sheet.dart';

class KasirScreen extends StatefulWidget {
  const KasirScreen({super.key});

  @override
  State<KasirScreen> createState() => _KasirScreenState();
}

class _KasirScreenState extends State<KasirScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String _searchQuery = '';
  String _selectedCategory = 'semua';

  List<Product> _products = const [];
  List<Category> _categories = const [];
  List<Customer> _customers = const [];
  List<CartItem> _cart = const [];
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
    final [prods, cats, custs] = await Future.wait([
      state.productRepo.getProducts(),
      state.productRepo.getCategories(),
      state.customerRepo.getCustomers(),
    ]);
    if (!mounted) return;
    setState(() {
      _products = prods as List<Product>;
      _categories = cats as List<Category>;
      _customers = custs as List<Customer>;
      _loading = false;
    });
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _searchQuery = val.trim().toLowerCase());
    });
  }

  Future<void> _scanBarcode() async {
    await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => BarcodeScannerPage(
          title: 'Scan Barcode Kasir',
          continuousMode: true,
          onContinuousScan: (code) {
            final match = _products
                .where((p) => (p.barcode ?? '').trim() == code.trim())
                .firstOrNull;
            if (match == null) {
              return BarcodeScanFeedback(
                accepted: false,
                message: 'Barcode "$code" tidak ditemukan',
              );
            }
            final existing =
                _cart.where((c) => c.productId == match.id).firstOrNull;
            if ((existing?.quantity ?? 0) >= match.stock) {
              return BarcodeScanFeedback(
                accepted: false,
                message: 'Stok ${match.name} habis (${match.stock})',
              );
            }
            setState(() {
              _cart = CartCalculator.addProduct(_cart, match);
            });
            final newQty = (_cart
                        .where((c) => c.productId == match.id)
                        .firstOrNull
                        ?.quantity ??
                    1);
            return BarcodeScanFeedback(
              accepted: true,
              message: '+1 ${match.name} (Keranjang: $newQty)',
            );
          },
        ),
      ),
    );
  }

  void _addProduct(Product product) {
    final existing = _cart.where((c) => c.productId == product.id).firstOrNull;
    final currentQty = existing?.quantity ?? 0;
    if (currentQty >= product.stock) {
      SnackbarHelper.showError(
        context,
        'Stok ${product.name} tidak cukup (tersisa ${product.stock})',
      );
      return;
    }
    setState(() {
      _cart = CartCalculator.addProduct(_cart, product);
    });
  }

  void _openCartSheet() {
    final state = context.read<AppState>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return CartSheet(
            cart: _cart,
            taxPercent: state.settings.taxPercent,
            onUpdateQty: (id, qty) {
              final prod = _products.where((p) => p.id == id).firstOrNull;
              setState(() {
                _cart = CartCalculator.updateQuantity(
                  _cart,
                  id,
                  qty,
                  maxStockOverride: prod?.stock,
                );
              });
              if (_cart.isEmpty) {
                Navigator.pop(ctx);
              } else {
                setSheetState(() {});
              }
            },
            onToggleWholesale: (id, useWholesale) {
              setState(() {
                _cart = CartCalculator.toggleWholesale(_cart, id, useWholesale);
              });
              setSheetState(() {});
            },
            onSetDiscount: (id, type, val) {
              setState(() {
                _cart = CartCalculator.setDiscount(
                  _cart,
                  id,
                  discountType: type,
                  discountValue: val,
                );
              });
              setSheetState(() {});
            },
            onClearCart: () {
              setState(() => _cart = const []);
              Navigator.pop(ctx);
            },
            onProceedToPay: () {
              Navigator.pop(ctx);
              _openPaymentSheet();
            },
          );
        },
      ),
    );
  }

  void _openPaymentSheet() {
    final state = context.read<AppState>();
    final totals = CartCalculator.computeTotals(
      _cart,
      taxPercent: state.settings.taxPercent,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => PaymentSheet(
        totalAmount: totals.total,
        customers: _customers,
        onConfirm: (data) async {
          try {
            final tx = await state.transactionRepo.checkout(
              cart: _cart,
              paymentMethod: data.method,
              taxPercent: state.settings.taxPercent,
              cashReceived: data.cashReceived,
              customer: data.customer,
              customerNameOverride: data.customerNameOverride,
              dueDate: data.dueDate,
              allowOverDebtLimit: data.allowOverLimit,
            );
            state.notifyDataChanged();
            if (ctx.mounted) Navigator.of(ctx).pop();
            if (!mounted) return;
            setState(() => _cart = const []);
            await showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => CheckoutSuccessDialog(
                transaction: tx,
                appState: state,
              ),
            );
          } catch (e) {
            if (mounted) {
              SnackbarHelper.showError(
                context,
                e.toString().replaceFirst('Bad state: ', ''),
              );
            }
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final totals = CartCalculator.computeTotals(
      _cart,
      taxPercent: state.settings.taxPercent,
    );

    final filtered = _products.where((p) {
      if (p.stock <= 0) return false;
      final matchCat =
          _selectedCategory == 'semua' || p.category == _selectedCategory;
      final matchSearch = _searchQuery.isEmpty ||
          p.name.toLowerCase().contains(_searchQuery) ||
          (p.barcode ?? '').toLowerCase().contains(_searchQuery);
      return matchCat && matchSearch;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasir Cepat'),
        actions: [
          IconButton(
            onPressed: _scanBarcode,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            tooltip: 'Scan Barcode',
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
                      hintText: 'Cari produk atau barcode...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_searchController.text.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.qr_code_scanner),
                            onPressed: _scanBarcode,
                          ),
                        ],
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
                          selected: _selectedCategory == 'semua',
                          onSelected: (_) =>
                              setState(() => _selectedCategory = 'semua'),
                        ),
                      ),
                      ..._categories.map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(cat.name),
                            selected: _selectedCategory == cat.name,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = cat.name),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const EmptyState(
                          icon: Icons.shopping_cart_outlined,
                          title: 'Produk tidak ditemukan',
                          subtitle: 'Coba kata kunci atau kategori lain',
                        )
                      : GridView.builder(
                          padding: EdgeInsets.fromLTRB(
                            12,
                            8,
                            12,
                            _cart.isEmpty ? 16 : 92,
                          ),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 1.24,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (_, idx) {
                            final p = filtered[idx];
                            final inCart = _cart
                                .where((c) => c.productId == p.id)
                                .firstOrNull;
                            return Card(
                              color: inCart != null
                                  ? theme.colorScheme.primary
                                      .withValues(alpha: 0.08)
                                  : null,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: inCart != null
                                      ? theme.colorScheme.primary
                                      : theme.dividerColor
                                          .withValues(alpha: 0.2),
                                  width: inCart != null ? 1.5 : 1,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _addProduct(p),
                                child: Stack(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.category,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Expanded(
                                            child: Text(
                                              p.name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            AppFormatters.rupiah(p.sellPrice),
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Stok: ${p.stock}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: p.isLowStock
                                                  ? Colors.red
                                                  : theme.colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (inCart != null)
                                      Positioned(
                                        top: 8,
                                        right: 8,
                                        child: CircleAvatar(
                                          radius: 13,
                                          backgroundColor:
                                              theme.colorScheme.primary,
                                          child: Text(
                                            '${inCart.quantity}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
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
      bottomSheet: _cart.isEmpty
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: theme.cardColor,
                border: Border(top: BorderSide(color: theme.dividerColor)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _openCartSheet,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.shopping_cart_outlined,
                              color: theme.colorScheme.primary),
                          const SizedBox(width: 8),
                          Text('${totals.itemCount} item',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          const Spacer(),
                          Text(
                            AppFormatters.rupiah(totals.total),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _openPaymentSheet,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(96, 50),
                    ),
                    child: const Text('BAYAR'),
                  ),
                ],
              ),
            ),
    );
  }
}
