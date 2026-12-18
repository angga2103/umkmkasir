import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/cash_entry.dart';
import '../../../domain/models/debt.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/transaction.dart';
import '../../../domain/services/report_calculator.dart';
import '../../core/app_state.dart';
import '../../core/widgets/stat_card.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onNavigateTab});

  final ValueChanged<int> onNavigateTab;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loading = true;
  int _todayOmset = 0;
  int _todayTxCount = 0;
  int _monthOmset = 0;
  int _todayCashIn = 0;
  int _todayCashOut = 0;
  int _todayNetCash = 0;
  int _totalDebt = 0;
  int _lowStockCount = 0;
  List<({String label, String dayKey, int total})> _dailySales = const [];
  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  int _lastRevision = -1;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    if (_lastRevision != state.dataRevision) {
      _lastRevision = state.dataRevision;
      _loadStats(state);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadStats(AppState state) async {
    final now = DateTime.now();
    final todayKey = AppFormatters.localDayKey(now);
    final monthPrefix = todayKey.substring(0, 7);
    final days = AppFormatters.lastNDays(7, now: now);
    final startKey = AppFormatters.localDayKey(days.first);

    final [
      todayTxs,
      monthTxs,
      weekTxs,
      totalDebt,
      products,
      todayCash,
      todayDebtPays,
    ] = await Future.wait([
      state.transactionRepo.getTransactions(localDate: todayKey),
      state.transactionRepo.getTransactionsByLocalDatePrefix(monthPrefix),
      state.transactionRepo.getTransactionsByLocalDateRange(startKey, todayKey),
      state.debtRepo.getTotalActiveDebt(),
      state.productRepo.getProducts(),
      state.reportRepo.getCashEntries(localDate: todayKey),
      state.debtRepo.getAllDebtPayments(localDate: todayKey),
    ]);

    final typedTodayTxs = todayTxs as List<TransactionRecord>;
    final typedMonthTxs = monthTxs as List<TransactionRecord>;
    final typedWeekTxs = weekTxs as List<TransactionRecord>;
    final typedProducts = products as List<Product>;
    final typedTodayCash = todayCash as List<CashEntry>;
    final typedTodayPays = todayDebtPays as List<DebtPaymentRecord>;

    final todaySummary = ReportCalculator.summarize(
      transactions: typedTodayTxs,
      products: typedProducts,
      cashEntries: typedTodayCash,
      debtPayments: typedTodayPays,
    );
    final monthSummary = ReportCalculator.summarize(
      transactions: typedMonthTxs,
      products: typedProducts,
    );
    final series = ReportCalculator.dailySeries(typedWeekTxs, days);
    final lowCount = typedProducts.where((p) => p.stock <= p.minStock).length;

    if (!mounted) return;
    setState(() {
      _todayOmset = todaySummary.netOmset;
      _todayTxCount = todaySummary.saleCount;
      _monthOmset = monthSummary.netOmset;
      _todayCashIn = todaySummary.totalCashIn;
      _todayCashOut = todaySummary.totalCashOut;
      _todayNetCash = todaySummary.netCashFlow;
      _totalDebt = totalDebt as int;
      _lowStockCount = lowCount;
      _dailySales = series;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final settings = state.settings;
    final theme = Theme.of(context);
    final printerConnected = state.printerService.isConnected;

    final timeStr =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/images/app_logo.png',
                width: 36,
                height: 36,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.storefront_rounded,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    settings.storeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    AppFormatters.dateLong(_now),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  timeStr,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      printerConnected
                          ? Icons.bluetooth_connected
                          : Icons.bluetooth_disabled,
                      size: 12,
                      color: printerConnected ? Colors.blue : Colors.grey,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      settings.storeType.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _loadStats(state),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.38,
                    children: [
                      StatCard(
                        title: 'Omset Hari Ini',
                        value: AppFormatters.rupiah(_todayOmset),
                        subtitle: '$_todayTxCount transaksi',
                        icon: Icons.trending_up_rounded,
                        backgroundTint: theme.colorScheme.primary
                            .withValues(alpha: 0.07),
                        onTap: () => widget.onNavigateTab(3),
                      ),
                      StatCard(
                        title: 'Omset Bulan Ini',
                        value: AppFormatters.rupiah(_monthOmset),
                        subtitle: AppFormatters.monthYearLong(_now),
                        icon: Icons.shopping_bag_outlined,
                        accentColor: Colors.teal,
                        onTap: () => widget.onNavigateTab(3),
                      ),
                      StatCard(
                        title: 'Total Hutang',
                        value: AppFormatters.rupiah(_totalDebt),
                        subtitle: 'Kelola hutang',
                        icon: Icons.credit_card_outlined,
                        accentColor: Colors.orange.shade700,
                        backgroundTint: _totalDebt > 0
                            ? Colors.orange.withValues(alpha: 0.08)
                            : null,
                        onTap: () => widget.onNavigateTab(5),
                      ),
                      StatCard(
                        title: 'Stok Menipis',
                        value: '$_lowStockCount produk',
                        subtitle: 'Cek stok produk',
                        icon: Icons.warning_amber_rounded,
                        accentColor: Colors.red.shade600,
                        backgroundTint: _lowStockCount > 0
                            ? Colors.red.withValues(alpha: 0.07)
                            : null,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => widget.onNavigateTab(3),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.account_balance_wallet_outlined,
                                      size: 18,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Arus Kas Hari Ini',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                  ],
                                ),
                                Text(
                                  'Buka Laporan →',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _CashMiniCol(
                                    label: 'Masuk',
                                    value: AppFormatters.rupiah(_todayCashIn),
                                    color: Colors.green.shade700,
                                  ),
                                ),
                                Expanded(
                                  child: _CashMiniCol(
                                    label: 'Keluar',
                                    value: AppFormatters.rupiah(_todayCashOut),
                                    color: Colors.red.shade600,
                                  ),
                                ),
                                Expanded(
                                  child: _CashMiniCol(
                                    label: 'Saldo Kas',
                                    value: AppFormatters.rupiah(_todayNetCash),
                                    color: _todayNetCash >= 0
                                        ? theme.colorScheme.primary
                                        : Colors.red,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Penjualan 7 Hari Terakhir',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 170,
                            child: _SalesBarChart(data: _dailySales),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => widget.onNavigateTab(1),
                          icon: const Icon(Icons.point_of_sale_rounded),
                          label: const Text('Mulai Kasir'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 54),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => widget.onNavigateTab(2),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('Kelola Produk'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 54),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Akses Cepat',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.95,
                    children: [
                      _QuickAction(
                        icon: Icons.people_outline,
                        label: 'Pelanggan',
                        color: Colors.blue,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                      _QuickAction(
                        icon: Icons.credit_card,
                        label: 'Hutang',
                        color: Colors.orange,
                        onTap: () => widget.onNavigateTab(5),
                      ),
                      _QuickAction(
                        icon: Icons.handshake_outlined,
                        label: 'Konsinyasi',
                        color: Colors.teal,
                        onTap: () => widget.onNavigateTab(6),
                      ),
                      _QuickAction(
                        icon: Icons.settings_outlined,
                        label: 'Pengaturan',
                        color: Colors.brown,
                        onTap: () => widget.onNavigateTab(7),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: color.withValues(alpha: 0.13),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _SalesBarChart extends StatelessWidget {
  const _SalesBarChart({required this.data});

  final List<({String label, String dayKey, int total})> data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxVal = data.fold<int>(0, (m, d) => d.total > m ? d.total : m);
    final topY = maxVal <= 0 ? 10000.0 : (maxVal * 1.2);

    return BarChart(
      BarChartData(
        maxY: topY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: theme.dividerColor.withValues(alpha: 0.2),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              return BarTooltipItem(
                '${data[group.x].label}\n${AppFormatters.rupiah(rod.toY.round())}',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (val, meta) {
                if (val == 0) {
                  return const Text('0', style: TextStyle(fontSize: 10));
                }
                if (val >= 1000) {
                  return Text(
                    '${(val / 1000).round()}k',
                    style: const TextStyle(fontSize: 10),
                  );
                }
                return Text(val.round().toString(),
                    style: const TextStyle(fontSize: 10));
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, meta) {
                final i = val.toInt();
                if (i < 0 || i >= data.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    data[i].label,
                    style: const TextStyle(fontSize: 11),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < data.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: data[i].total.toDouble(),
                  width: 18,
                  color: theme.colorScheme.primary,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(6),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CashMiniCol extends StatelessWidget {
  const _CashMiniCol({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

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
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: color,
          ),
        ),
      ],
    );
  }
}
