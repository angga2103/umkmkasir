import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/debt.dart';
import '../../../domain/models/operational_cost.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/transaction.dart';
import '../../../domain/services/report_calculator.dart';
import '../../../domain/services/report_search.dart';
import '../../core/app_state.dart';
import '../../core/widgets/empty_state.dart';
import 'widgets/transaction_detail_sheet.dart';

class LaporanScreen extends StatefulWidget {
  const LaporanScreen({super.key});

  @override
  State<LaporanScreen> createState() => _LaporanScreenState();
}

class _LaporanScreenState extends State<LaporanScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  String _searchQuery = '';

  bool _loading = true;
  int _lastRevision = -1;

  List<TransactionRecord> _todayTxs = const [];
  List<TransactionRecord> _monthTxs = const [];
  List<TransactionRecord> _allTxs = const [];
  List<DebtRecord> _allDebts = const [];
  List<Product> _products = const [];
  List<OperationalCost> _monthCosts = const [];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _tabCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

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
    _searchCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData(AppState state) async {
    final now = DateTime.now();
    final todayKey = AppFormatters.localDayKey(now);
    final monthPrefix = todayKey.substring(0, 7);

    final todayFuture =
        state.transactionRepo.getTransactions(localDate: todayKey);
    final monthFuture =
        state.transactionRepo.getTransactionsByLocalDatePrefix(monthPrefix);
    final allFuture = state.transactionRepo.getTransactions();
    final debtsFuture = state.debtRepo.getDebts();
    final prodsFuture = state.productRepo.getProducts();
    final costsFuture =
        state.reportRepo.getCosts(localDatePrefix: monthPrefix);

    final List<TransactionRecord> todayT = await todayFuture;
    final List<TransactionRecord> monthT = await monthFuture;
    final List<TransactionRecord> allT = await allFuture;
    final List<DebtRecord> debts = await debtsFuture;
    final List<Product> prods = await prodsFuture;
    final List<OperationalCost> costs = await costsFuture;

    if (!mounted) return;
    setState(() {
      _todayTxs = todayT;
      _monthTxs = monthT;
      _allTxs = allT;
      _allDebts = debts;
      _products = prods;
      _monthCosts = costs;
      _loading = false;
    });
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _searchQuery = value.trim());
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() => _searchQuery = '');
  }

  Future<void> _shareTransactionsCsv(
    AppState state,
    List<TransactionRecord> txs,
    String prefix,
  ) async {
    final file = await state.backupRepo.exportTransactionsCsv(txs, prefix);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Laporan Transaksi CSV',
      ),
    );
  }

  Future<void> _addCostDialog(AppState state) async {
    final descCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Biaya Operasional'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(
                  labelText: 'Deskripsi (Listrik, Sewa, dll)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Jumlah (Rp)'),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              final amt = int.tryParse(amtCtrl.text) ?? 0;
              if (descCtrl.text.trim().isEmpty || amt <= 0) {
                SnackbarHelper.showError(ctx, 'Lengkapi deskripsi & jumlah');
                return;
              }
              await state.reportRepo.addCost(
                description: descCtrl.text,
                amount: amt,
              );
              state.notifyDataChanged();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    descCtrl.dispose();
    amtCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);

    final filteredTodayTxs =
        ReportSearch.filterTransactions(_todayTxs, _searchQuery);
    final filteredMonthTxs =
        ReportSearch.filterTransactions(_monthTxs, _searchQuery);
    final filteredAllDebts = ReportSearch.filterDebts(_allDebts, _searchQuery);

    final todaySummary = ReportCalculator.summarize(
      transactions: _todayTxs,
      products: _products,
      costs: const [],
    );
    final monthSummary = ReportCalculator.summarize(
      transactions: _monthTxs,
      products: _products,
      costs: _monthCosts,
    );
    final paymentStats = ReportCalculator.paymentBreakdown(filteredMonthTxs);
    final topProducts = ReportSearch.filterTopProducts(
      ReportCalculator.topProducts(_allTxs, limit: 20),
      _searchQuery,
    );
    final activeDebts = filteredAllDebts.where((d) => d.isActive).toList();
    final totalActiveDebt =
        activeDebts.fold<int>(0, (s, d) => s + d.remainingAmount);

    final searchHint = switch (_tabCtrl.index) {
      0 || 1 => 'Cari invoice, nama pelanggan, atau produk...',
      2 => 'Cari nama pelanggan, invoice, atau status hutang...',
      _ => 'Cari nama produk terlaris...',
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(106),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: searchHint,
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Hapus pencarian',
                            onPressed: _clearSearch,
                          )
                        : null,
                  ),
                ),
              ),
              TabBar(
                controller: _tabCtrl,
                tabs: const [
                  Tab(text: 'Harian'),
                  Tab(text: 'Bulanan'),
                  Tab(text: 'Hutang'),
                  Tab(text: 'Produk'),
                ],
              ),
            ],
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                // 1. HARIAN
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          AppFormatters.dateLong(DateTime.now()),
                          style: theme.textTheme.bodySmall,
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _shareTransactionsCsv(
                            state,
                            filteredTodayTxs,
                            'transaksi-harian',
                          ),
                          icon: const Icon(Icons.share_outlined, size: 16),
                          label: const Text('Export CSV'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            label: 'Omset Bersih',
                            value: AppFormatters.rupiah(todaySummary.netOmset),
                            sub: '${todaySummary.saleCount} transaksi',
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricCard(
                            label: 'Laba Kotor',
                            value:
                                AppFormatters.rupiah(todaySummary.grossProfit),
                            sub: 'HPP ${AppFormatters.rupiah(todaySummary.cogs)}',
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                    if (_searchQuery.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Hasil pencarian "$_searchQuery": ${filteredTodayTxs.length} transaksi',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (filteredTodayTxs.isEmpty)
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: _searchQuery.isEmpty
                            ? 'Belum ada transaksi hari ini'
                            : 'Tidak ada transaksi yang cocok',
                      )
                    else
                      ...filteredTodayTxs.map(
                        (tx) => _TransactionListCard(
                          tx: tx,
                          onTap: () {
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              showDragHandle: true,
                              builder: (_) => TransactionDetailSheet(
                                transaction: tx,
                                appState: state,
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),

                // 2. BULANAN
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          AppFormatters.monthYearLong(DateTime.now()),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _shareTransactionsCsv(
                            state,
                            filteredMonthTxs,
                            'transaksi-bulanan',
                          ),
                          icon: const Icon(Icons.share_outlined, size: 16),
                          label: const Text('Export CSV'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            label: 'Omset Bersih',
                            value: AppFormatters.rupiah(monthSummary.netOmset),
                            sub: '${monthSummary.saleCount} penjualan',
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricCard(
                            label: 'Laba Bersih',
                            value: AppFormatters.rupiah(monthSummary.netProfit),
                            sub: 'Setelah biaya ops',
                            color: monthSummary.netProfit >= 0
                                ? Colors.green.shade700
                                : Colors.red,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Rincian Laba Rugi Bulan Ini',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                TextButton.icon(
                                  onPressed: () => _addCostDialog(state),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Biaya'),
                                ),
                              ],
                            ),
                            const Divider(),
                            _LedgerRow('Penjualan Kotor',
                                AppFormatters.rupiah(monthSummary.grossSales)),
                            _LedgerRow(
                                'Total Retur',
                                '-${AppFormatters.rupiah(monthSummary.totalReturns)}',
                                color: Colors.red),
                            _LedgerRow(
                                'Diskon Diberikan',
                                AppFormatters.rupiah(
                                    monthSummary.totalDiscount),
                                color: Colors.orange),
                            _LedgerRow('HPP (Modal Barang)',
                                '-${AppFormatters.rupiah(monthSummary.cogs)}'),
                            _LedgerRow(
                                'Laba Kotor',
                                AppFormatters.rupiah(monthSummary.grossProfit),
                                bold: true),
                            _LedgerRow(
                                'Biaya Operasional',
                                '-${AppFormatters.rupiah(monthSummary.operationalExpenses)}',
                                color: Colors.red),
                            const Divider(),
                            _LedgerRow(
                              'Laba Bersih',
                              AppFormatters.rupiah(monthSummary.netProfit),
                              bold: true,
                              color: monthSummary.netProfit >= 0
                                  ? Colors.green.shade700
                                  : Colors.red,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_monthCosts.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Daftar Biaya Operasional',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      ..._monthCosts.map(
                        (c) => Card(
                          child: ListTile(
                            dense: true,
                            title: Text(c.description),
                            subtitle:
                                Text(AppFormatters.dateShortFromIso(c.date)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  AppFormatters.rupiah(c.amount),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      size: 18, color: Colors.red),
                                  onPressed: () async {
                                    await state.reportRepo.deleteCost(c.id);
                                    state.notifyDataChanged();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Breakdown Metode Bayar',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const Divider(),
                            ...paymentStats.map(
                              (ps) => _LedgerRow(
                                '${ps.method.label} (${ps.count} tx)',
                                AppFormatters.rupiah(ps.netTotal),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Transaksi Bulan Ini Cocok (${filteredMonthTxs.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...filteredMonthTxs.map(
                        (tx) => _TransactionListCard(
                          tx: tx,
                          onTap: () {
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              showDragHandle: true,
                              builder: (_) => TransactionDetailSheet(
                                transaction: tx,
                                appState: state,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),

                // 3. HUTANG
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Aktif: ${AppFormatters.rupiah(totalActiveDebt)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, color: Colors.orange),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final file = await state.backupRepo
                                .exportDebtsCsv(filteredAllDebts);
                            await SharePlus.instance.share(
                              ShareParams(
                                files: [XFile(file.path)],
                                text: 'Laporan Hutang CSV',
                              ),
                            );
                          },
                          icon: const Icon(Icons.share_outlined, size: 16),
                          label: const Text('Export CSV'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (activeDebts.isEmpty)
                      EmptyState(
                        icon: Icons.credit_card_off_outlined,
                        title: _searchQuery.isEmpty
                            ? 'Tidak ada hutang aktif'
                            : 'Tidak ada hutang yang cocok',
                      )
                    else
                      ...activeDebts.map(
                        (d) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            child: ListTile(
                              title: Text(d.customerName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                'Sisa: ${AppFormatters.rupiah(d.remainingAmount)} '
                                'dari ${AppFormatters.rupiah(d.amount)}'
                                '${d.transactionId != null ? ' • ${AppFormatters.generateInvoiceNumber(d.transactionId!)}' : ''}',
                              ),
                              trailing: Chip(
                                label: Text(d.status.label,
                                    style: const TextStyle(fontSize: 11)),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),

                // 4. PRODUK
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    const Text(
                      'Produk Terlaris (Netto)',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    if (topProducts.isEmpty)
                      EmptyState(
                        icon: Icons.bar_chart,
                        title: _searchQuery.isEmpty
                            ? 'Belum ada data penjualan'
                            : 'Produk tidak ditemukan',
                      )
                    else
                      ...topProducts.asMap().entries.map(
                            (e) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    child: Text('${e.key + 1}'),
                                  ),
                                  title: Text(e.value.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  subtitle:
                                      Text('${e.value.quantity} terjual'),
                                  trailing: Text(
                                    AppFormatters.rupiah(e.value.revenue),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _TransactionListCard extends StatelessWidget {
  const _TransactionListCard({required this.tx, required this.onTap});

  final TransactionRecord tx;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: onTap,
          title: Row(
            children: [
              Text(
                AppFormatters.generateInvoiceNumber(tx.id),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                tx.paymentMethod.label,
                style: theme.textTheme.labelSmall,
              ),
              if (tx.customerName != null && tx.customerName!.isNotEmpty) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      tx.customerName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
              if (tx.isReturn) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Text(
                    'RETUR',
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(
            '${AppFormatters.dateTimeShortFromIso(tx.date)} • '
            '${tx.items.map((i) => '${i.productName}(${i.quantity})').join(', ')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(
            AppFormatters.rupiah(tx.total),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: tx.isReturn ? Colors.red : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            Text(sub, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow(
    this.label,
    this.value, {
    this.bold = false,
    this.color,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
