import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/cash_entry.dart';
import '../../../domain/models/debt.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/transaction.dart';
import '../../../domain/services/report_calculator.dart';
import '../../../domain/services/report_search.dart';
import '../../core/app_state.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../pelanggan/widgets/debt_history_sheet.dart';
import 'widgets/cash_entry_form_sheet.dart';
import 'widgets/transaction_detail_sheet.dart';

enum _CashPeriodFilter { today, month, all }

enum _CashTypeFilter { all, income, expense }

enum _DebtReportFilter { all, active, paid }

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

  _CashPeriodFilter _cashPeriod = _CashPeriodFilter.month;
  _CashTypeFilter _cashTypeFilter = _CashTypeFilter.all;
  _DebtReportFilter _debtFilter = _DebtReportFilter.all;

  bool _loading = true;
  int _lastRevision = -1;

  List<TransactionRecord> _todayTxs = const [];
  List<TransactionRecord> _monthTxs = const [];
  List<TransactionRecord> _allTxs = const [];
  List<DebtRecord> _allDebts = const [];
  List<DebtPaymentRecord> _todayDebtPays = const [];
  List<DebtPaymentRecord> _monthDebtPays = const [];
  List<DebtPaymentRecord> _allDebtPays = const [];
  List<Product> _products = const [];
  List<CashEntry> _allCashEntries = const [];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 5, vsync: this);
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

    final [
      todayT,
      monthT,
      allT,
      debts,
      prods,
      cashEntries,
      allPays,
    ] = await Future.wait([
      state.transactionRepo.getTransactions(localDate: todayKey),
      state.transactionRepo.getTransactionsByLocalDatePrefix(monthPrefix),
      state.transactionRepo.getTransactions(),
      state.debtRepo.getDebts(),
      state.productRepo.getProducts(),
      state.reportRepo.getCashEntries(),
      state.debtRepo.getAllDebtPayments(),
    ]);

    final typedAllPays = allPays as List<DebtPaymentRecord>;
    String payDayKey(DebtPaymentRecord p) {
      final parsed = DateTime.tryParse(p.date)?.toLocal();
      if (parsed != null) return AppFormatters.localDayKey(parsed);
      return p.date.length >= 10 ? p.date.substring(0, 10) : p.date;
    }

    if (!mounted) return;
    setState(() {
      _todayTxs = todayT as List<TransactionRecord>;
      _monthTxs = monthT as List<TransactionRecord>;
      _allTxs = allT as List<TransactionRecord>;
      _allDebts = debts as List<DebtRecord>;
      _products = prods as List<Product>;
      _allCashEntries = cashEntries as List<CashEntry>;
      _allDebtPays = typedAllPays;
      _todayDebtPays =
          typedAllPays.where((p) => payDayKey(p) == todayKey).toList();
      _monthDebtPays = typedAllPays
          .where((p) => payDayKey(p).startsWith(monthPrefix))
          .toList();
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

  Future<void> _shareCashFlowCsv(
    AppState state,
    List<CashEntry> entries,
  ) async {
    final file =
        await state.backupRepo.exportCashFlowCsv(entries, 'arus-kas-umkm');
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Laporan Pemasukan & Pengeluaran Kas CSV',
      ),
    );
  }

  Future<void> _openCashForm(
    AppState state, {
    CashEntryType initialType = CashEntryType.expense,
    CashEntry? existing,
  }) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CashEntryFormSheet(
        appState: state,
        initialType: initialType,
        existing: existing,
      ),
    );
    if (saved == true && mounted) {
      SnackbarHelper.showSuccess(
        context,
        existing == null
            ? 'Catatan kas berhasil disimpan'
            : 'Catatan kas berhasil diperbarui',
      );
    }
  }

  Future<void> _deleteCashEntry(AppState state, CashEntry entry) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Hapus Catatan Kas?',
      message:
          '${entry.type.label}: "${entry.description}" (${AppFormatters.rupiah(entry.amount)}) akan dihapus dan laporan akan disesuaikan ulang.',
      confirmLabel: 'Hapus',
    );
    if (!ok) return;
    await state.reportRepo.deleteCashEntry(entry.id);
    state.notifyDataChanged();
    if (mounted) {
      SnackbarHelper.showSuccess(context, 'Catatan kas dihapus');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final now = DateTime.now();
    final todayKey = AppFormatters.localDayKey(now);
    final monthPrefix = todayKey.substring(0, 7);

    final todayCashEntries =
        _allCashEntries.where((e) => e.localDate == todayKey).toList();
    final monthCashEntries = _allCashEntries
        .where((e) => e.localDate.startsWith(monthPrefix))
        .toList();

    final filteredTodayTxs =
        ReportSearch.filterTransactions(_todayTxs, _searchQuery);
    final filteredMonthTxs =
        ReportSearch.filterTransactions(_monthTxs, _searchQuery);
    final filteredAllDebts = ReportSearch.filterDebts(_allDebts, _searchQuery);

    final todaySummary = ReportCalculator.summarize(
      transactions: _todayTxs,
      products: _products,
      cashEntries: todayCashEntries,
      debtPayments: _todayDebtPays,
    );
    final monthSummary = ReportCalculator.summarize(
      transactions: _monthTxs,
      products: _products,
      cashEntries: monthCashEntries,
      debtPayments: _monthDebtPays,
    );
    final paymentStats = ReportCalculator.paymentBreakdown(filteredMonthTxs);
    final topProducts = ReportSearch.filterTopProducts(
      ReportCalculator.topProducts(_allTxs, limit: 20),
      _searchQuery,
    );
    final activeDebts = filteredAllDebts.where((d) => d.isActive).toList();
    final paidDebts = filteredAllDebts
        .where((d) => d.status == DebtStatus.paid || d.remainingAmount <= 0)
        .toList();
    final visibleDebts = switch (_debtFilter) {
      _DebtReportFilter.all => filteredAllDebts,
      _DebtReportFilter.active => activeDebts,
      _DebtReportFilter.paid => paidDebts,
    };
    final totalActiveDebt =
        activeDebts.fold<int>(0, (s, d) => s + d.remainingAmount);
    final totalPaidDebt =
        filteredAllDebts.fold<int>(0, (s, d) => s + d.paidAmount);
    final debtByTxId = <String, DebtRecord>{
      for (final d in _allDebts)
        if (d.transactionId != null && d.transactionId!.isNotEmpty)
          d.transactionId!: d,
    };

    // Synchronized Cash Flow tab computations
    final List<TransactionRecord> periodTxs;
    final List<CashEntry> periodCash;
    final List<DebtPaymentRecord> periodDebtPays;
    switch (_cashPeriod) {
      case _CashPeriodFilter.today:
        periodTxs = _todayTxs;
        periodCash = todayCashEntries;
        periodDebtPays = _todayDebtPays;
      case _CashPeriodFilter.month:
        periodTxs = _monthTxs;
        periodCash = monthCashEntries;
        periodDebtPays = _monthDebtPays;
      case _CashPeriodFilter.all:
        periodTxs = _allTxs;
        periodCash = _allCashEntries;
        periodDebtPays = _allDebtPays;
    }

    final cashFlowSummary = ReportCalculator.summarize(
      transactions: periodTxs,
      products: _products,
      cashEntries: periodCash,
      debtPayments: periodDebtPays,
    );

    final typeFilteredCash = switch (_cashTypeFilter) {
      _CashTypeFilter.all => periodCash,
      _CashTypeFilter.income => periodCash.where((e) => e.isIncome).toList(),
      _CashTypeFilter.expense => periodCash.where((e) => e.isExpense).toList(),
    };
    final filteredCashList =
        ReportSearch.filterCashEntries(typeFilteredCash, _searchQuery);

    final searchHint = switch (_tabCtrl.index) {
      0 || 1 => 'Cari invoice, nama pelanggan, atau produk...',
      2 => 'Cari deskripsi, kategori, no nota, atau pencatat kas...',
      3 => 'Cari nama pelanggan, invoice, atau status hutang...',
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
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                tabs: const [
                  Tab(text: 'Harian'),
                  Tab(text: 'Bulanan'),
                  Tab(text: 'Kas'),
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
                          AppFormatters.dateLong(now),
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
                            label: 'Laba Bersih',
                            value:
                                AppFormatters.rupiah(todaySummary.netProfit),
                            sub:
                                'Kotor ${AppFormatters.rupiah(todaySummary.grossProfit)}',
                            color: todaySummary.netProfit >= 0
                                ? Colors.green.shade700
                                : Colors.red,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Sinkron Arus Kas Hari Ini',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                TextButton.icon(
                                  onPressed: () => _openCashForm(state),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Catat Kas'),
                                ),
                              ],
                            ),
                            const Divider(height: 12),
                            _LedgerRow(
                              'Penjualan Tunai & QRIS',
                              AppFormatters.rupiah(todaySummary.cashSalesIn +
                                  todaySummary.qrisSalesIn),
                            ),
                            if (todaySummary.debtPaymentsIn > 0)
                              _LedgerRow(
                                'Pelunasan Hutang Masuk',
                                AppFormatters.rupiah(
                                    todaySummary.debtPaymentsIn),
                                color: Colors.green.shade700,
                              ),
                            _LedgerRow(
                              'Pemasukan Kas Manual',
                              '+${AppFormatters.rupiah(todaySummary.totalManualIncome)}',
                              color: Colors.green.shade700,
                            ),
                            _LedgerRow(
                              'Pengeluaran Kas & Retur',
                              '-${AppFormatters.rupiah(todaySummary.totalCashOut)}',
                              color: Colors.red,
                            ),
                            const Divider(height: 12),
                            _LedgerRow(
                              'Saldo Kas Hari Ini',
                              AppFormatters.rupiah(todaySummary.netCashFlow),
                              bold: true,
                              color: todaySummary.netCashFlow >= 0
                                  ? theme.colorScheme.primary
                                  : Colors.red,
                            ),
                          ],
                        ),
                      ),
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
                        (tx) {
                          final linkedDebt = debtByTxId[tx.id];
                          return _TransactionListCard(
                            tx: tx,
                            linkedDebt: linkedDebt,
                            onTap: () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                showDragHandle: true,
                                builder: (_) => TransactionDetailSheet(
                                  transaction: tx,
                                  appState: state,
                                  linkedDebt: linkedDebt,
                                ),
                              );
                            },
                          );
                        },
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
                          AppFormatters.monthYearLong(now),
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
                            sub: 'Setelah kas ops',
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
                                  onPressed: () => _openCashForm(state),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Catat Kas'),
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
                            if (monthSummary.otherOperatingIncome > 0)
                              _LedgerRow(
                                'Pemasukan Usaha Lain',
                                '+${AppFormatters.rupiah(monthSummary.otherOperatingIncome)}',
                                color: Colors.green.shade700,
                              ),
                            _LedgerRow(
                                'Pengeluaran Operasional',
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
                                  'Ringkasan Arus Kas Bulan Ini',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                TextButton(
                                  onPressed: () => _tabCtrl.animateTo(2),
                                  child: const Text('Detail Kas →'),
                                ),
                              ],
                            ),
                            const Divider(),
                            _LedgerRow(
                              'Penjualan Tunai',
                              AppFormatters.rupiah(monthSummary.cashSalesIn),
                            ),
                            _LedgerRow(
                              'Penjualan QRIS',
                              AppFormatters.rupiah(monthSummary.qrisSalesIn),
                            ),
                            _LedgerRow(
                              'Pelunasan Hutang Masuk',
                              AppFormatters.rupiah(monthSummary.debtPaymentsIn),
                              color: Colors.green.shade700,
                            ),
                            _LedgerRow(
                              'Pemasukan Kas Manual',
                              '+${AppFormatters.rupiah(monthSummary.totalManualIncome)}',
                              color: Colors.green.shade700,
                            ),
                            _LedgerRow(
                              'Pengeluaran Kas & Retur',
                              '-${AppFormatters.rupiah(monthSummary.totalCashOut)}',
                              color: Colors.red,
                            ),
                            const Divider(),
                            _LedgerRow(
                              'Saldo Arus Kas Bersih',
                              AppFormatters.rupiah(monthSummary.netCashFlow),
                              bold: true,
                              color: monthSummary.netCashFlow >= 0
                                  ? theme.colorScheme.primary
                                  : Colors.red,
                            ),
                          ],
                        ),
                      ),
                    ),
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
                        (tx) {
                          final linkedDebt = debtByTxId[tx.id];
                          return _TransactionListCard(
                            tx: tx,
                            linkedDebt: linkedDebt,
                            onTap: () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                showDragHandle: true,
                                builder: (_) => TransactionDetailSheet(
                                  transaction: tx,
                                  appState: state,
                                  linkedDebt: linkedDebt,
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ],
                ),

                // 3. KAS (PEMASUKAN & PENGELUARAN KAS)
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _openCashForm(
                              state,
                              initialType: CashEntryType.income,
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                            ),
                            icon: const Icon(Icons.add_circle_outline, size: 18),
                            label: const Text('+ Pemasukan'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _openCashForm(
                              state,
                              initialType: CashEntryType.expense,
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.red.shade600,
                            ),
                            icon: const Icon(Icons.remove_circle_outline,
                                size: 18),
                            label: const Text('- Pengeluaran'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChoiceChip(
                                  label: const Text('Hari Ini'),
                                  selected:
                                      _cashPeriod == _CashPeriodFilter.today,
                                  onSelected: (_) => setState(() =>
                                      _cashPeriod = _CashPeriodFilter.today),
                                ),
                                const SizedBox(width: 6),
                                ChoiceChip(
                                  label: const Text('Bulan Ini'),
                                  selected:
                                      _cashPeriod == _CashPeriodFilter.month,
                                  onSelected: (_) => setState(() =>
                                      _cashPeriod = _CashPeriodFilter.month),
                                ),
                                const SizedBox(width: 6),
                                ChoiceChip(
                                  label: const Text('Semua'),
                                  selected:
                                      _cashPeriod == _CashPeriodFilter.all,
                                  onSelected: (_) => setState(() =>
                                      _cashPeriod = _CashPeriodFilter.all),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Export Buku Kas CSV',
                          onPressed: () =>
                              _shareCashFlowCsv(state, filteredCashList),
                          icon: const Icon(Icons.share_outlined),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            label: 'Total Kas Masuk',
                            value: AppFormatters.rupiah(
                                cashFlowSummary.totalCashIn),
                            sub:
                                'Manual: ${AppFormatters.rupiah(cashFlowSummary.totalManualIncome)}',
                            color: Colors.green.shade700,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricCard(
                            label: 'Total Kas Keluar',
                            value: AppFormatters.rupiah(
                                cashFlowSummary.totalCashOut),
                            sub:
                                'Manual: ${AppFormatters.rupiah(cashFlowSummary.totalManualExpense)}',
                            color: Colors.red.shade600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _LedgerRow(
                              'Saldo Kas Laci (Tunai)',
                              AppFormatters.rupiah(
                                  cashFlowSummary.netCashDrawerFlow),
                              bold: true,
                            ),
                            _LedgerRow(
                              'Saldo Non-Tunai (QRIS/Bank)',
                              AppFormatters.rupiah(
                                  cashFlowSummary.netNonCashFlow),
                            ),
                            const Divider(height: 12),
                            _LedgerRow(
                              'Total Saldo Arus Kas',
                              AppFormatters.rupiah(cashFlowSummary.netCashFlow),
                              bold: true,
                              color: cashFlowSummary.netCashFlow >= 0
                                  ? theme.colorScheme.primary
                                  : Colors.red,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<_CashTypeFilter>(
                      segments: const [
                        ButtonSegment(
                          value: _CashTypeFilter.all,
                          label: Text('Semua'),
                        ),
                        ButtonSegment(
                          value: _CashTypeFilter.income,
                          label: Text('Pemasukan'),
                        ),
                        ButtonSegment(
                          value: _CashTypeFilter.expense,
                          label: Text('Pengeluaran'),
                        ),
                      ],
                      selected: {_cashTypeFilter},
                      onSelectionChanged: (sel) =>
                          setState(() => _cashTypeFilter = sel.first),
                    ),
                    const SizedBox(height: 10),
                    if (filteredCashList.isEmpty)
                      EmptyState(
                        icon: Icons.account_balance_wallet_outlined,
                        title: _searchQuery.isEmpty
                            ? 'Belum ada catatan kas manual pada periode ini'
                            : 'Catatan kas tidak ditemukan',
                        subtitle:
                            'Catat modal laci, pemasukan lain, belanja stok, atau biaya operasional di sini.',
                      )
                    else
                      ...filteredCashList.map(
                        (entry) => _CashEntryCard(
                          entry: entry,
                          onTap: () =>
                              _openCashForm(state, existing: entry),
                          onDelete: () => _deleteCashEntry(state, entry),
                        ),
                      ),
                  ],
                ),

                // 4. HUTANG
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            label: 'Sisa Belum Lunas',
                            value: AppFormatters.rupiah(totalActiveDebt),
                            sub: '${activeDebts.length} catatan aktif',
                            color: Colors.orange.shade800,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricCard(
                            label: 'Total Sudah Dibayar',
                            value: AppFormatters.rupiah(totalPaidDebt),
                            sub: '${paidDebts.length} catatan lunas',
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SegmentedButton<_DebtReportFilter>(
                            segments: const [
                              ButtonSegment(
                                value: _DebtReportFilter.all,
                                label: Text('Semua'),
                              ),
                              ButtonSegment(
                                value: _DebtReportFilter.active,
                                label: Text('Belum Lunas'),
                              ),
                              ButtonSegment(
                                value: _DebtReportFilter.paid,
                                label: Text('Lunas'),
                              ),
                            ],
                            selected: {_debtFilter},
                            onSelectionChanged: (sel) =>
                                setState(() => _debtFilter = sel.first),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Export CSV Hutang',
                          onPressed: () async {
                            final file = await state.backupRepo
                                .exportDebtsCsv(visibleDebts);
                            await SharePlus.instance.share(
                              ShareParams(
                                files: [XFile(file.path)],
                                text: 'Laporan Hutang CSV',
                              ),
                            );
                          },
                          icon: const Icon(Icons.share_outlined),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (visibleDebts.isEmpty)
                      EmptyState(
                        icon: Icons.credit_card_off_outlined,
                        title: _searchQuery.isEmpty
                            ? 'Tidak ada data hutang'
                            : 'Tidak ada hutang yang cocok',
                      )
                    else
                      ...visibleDebts.map(
                        (d) {
                          final isPaid = d.status == DebtStatus.paid ||
                              d.remainingAmount <= 0;
                          final isPartial = !isPaid && d.paidAmount > 0;
                          final badgeColor = isPaid
                              ? Colors.green.shade700
                              : (d.status == DebtStatus.overdue
                                  ? Colors.red.shade700
                                  : (isPartial
                                      ? Colors.blue.shade700
                                      : Colors.orange.shade800));
                          final badgeText = isPaid
                              ? 'Lunas'
                              : (d.status == DebtStatus.overdue
                                  ? 'Jatuh Tempo'
                                  : (isPartial ? 'Cicilan' : 'Aktif'));
                          final invSuffix = d.transactionId != null
                              ? ' • ${AppFormatters.generateInvoiceNumber(d.transactionId!)}'
                              : '';

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              child: ListTile(
                                onTap: () async {
                                  final cust = await state.customerRepo
                                      .getCustomer(d.customerId);
                                  if (!context.mounted || cust == null) return;
                                  showModalBottomSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    showDragHandle: true,
                                    builder: (_) => DebtHistorySheet(
                                      customer: cust,
                                      appState: state,
                                    ),
                                  );
                                },
                                title: Text(
                                  d.customerName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                subtitle: Text(
                                  isPaid
                                      ? 'Telah Lunas (Total ${AppFormatters.rupiah(d.amount)} • Dibayar ${AppFormatters.rupiah(d.paidAmount)})$invSuffix'
                                      : isPartial
                                          ? 'Sisa: ${AppFormatters.rupiah(d.remainingAmount)} • Sudah Cicil: ${AppFormatters.rupiah(d.paidAmount)} (Total ${AppFormatters.rupiah(d.amount)})$invSuffix'
                                          : 'Sisa: ${AppFormatters.rupiah(d.remainingAmount)} dari ${AppFormatters.rupiah(d.amount)}$invSuffix',
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    badgeText,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: badgeColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),

                // 5. PRODUK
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

class _CashEntryCard extends StatelessWidget {
  const _CashEntryCard({
    required this.entry,
    required this.onTap,
    required this.onDelete,
  });

  final CashEntry entry;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isIn = entry.isIncome;
    final color = isIn ? Colors.green.shade700 : Colors.red.shade600;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(
              isIn ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
              color: color,
              size: 20,
            ),
          ),
          title: Text(
            entry.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Wrap(
                spacing: 6,
                runSpacing: 2,
                children: [
                  Text(
                    entry.category,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Text(
                    '• ${entry.paymentChannel == CashPaymentChannel.cash ? 'Tunai' : 'Transfer'}',
                    style: theme.textTheme.labelSmall,
                  ),
                  Text(
                    entry.affectsProfit ? '• Laba Rugi' : '• Mutasi/Modal',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Text(
                '${AppFormatters.dateTimeShortFromIso(entry.date)}'
                '${entry.recordedBy.isNotEmpty ? ' • ${entry.recordedBy}' : ''}'
                '${entry.referenceNo != null ? ' • Ref: ${entry.referenceNo}' : ''}',
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${isIn ? '+' : '-'}${AppFormatters.rupiah(entry.amount)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline,
                    size: 18, color: Colors.red),
                tooltip: 'Hapus',
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionListCard extends StatelessWidget {
  const _TransactionListCard({
    required this.tx,
    required this.onTap,
    this.linkedDebt,
  });

  final TransactionRecord tx;
  final VoidCallback onTap;
  final DebtRecord? linkedDebt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final debt = linkedDebt;
    final showDebtSync =
        tx.paymentMethod == PaymentMethod.debt && !tx.isReturn && debt != null;
    final debtPaidOff = showDebtSync &&
        (debt.status == DebtStatus.paid || debt.remainingAmount <= 0);
    final debtPartial = showDebtSync && !debtPaidOff && debt.paidAmount > 0;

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
              if (showDebtSync) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: (debtPaidOff
                            ? Colors.green.shade700
                            : (debtPartial
                                ? Colors.blue.shade700
                                : Colors.orange.shade800))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    debtPaidOff
                        ? 'LUNAS'
                        : (debtPartial ? 'CICILAN' : 'BELUM LUNAS'),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: debtPaidOff
                          ? Colors.green.shade700
                          : (debtPartial
                              ? Colors.blue.shade700
                              : Colors.orange.shade800),
                    ),
                  ),
                ),
              ],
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
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                AppFormatters.rupiah(tx.total),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: tx.isReturn
                      ? Colors.red
                      : (debtPaidOff ? Colors.green.shade700 : null),
                ),
              ),
              if (showDebtSync)
                Text(
                  debtPaidOff
                      ? 'Lunas'
                      : 'Sisa ${AppFormatters.rupiah(debt.remainingAmount)}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: debtPaidOff
                        ? Colors.green.shade700
                        : Colors.orange.shade800,
                  ),
                ),
            ],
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
