import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../domain/models/consignment.dart';
import '../../core/app_state.dart';
import '../../core/widgets/empty_state.dart';

class KonsinyasiScreen extends StatefulWidget {
  const KonsinyasiScreen({super.key});

  @override
  State<KonsinyasiScreen> createState() => _KonsinyasiScreenState();
}

class _KonsinyasiScreenState extends State<KonsinyasiScreen> {
  List<SupplierReport> _reports = const [];
  List<ConsignmentSettlement> _settlements = const [];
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

  Future<void> _loadData(AppState state) async {
    final [r, s] = await Future.wait([
      state.consignmentRepo.getUnsettledSupplierReports(),
      state.consignmentRepo.getSettlements(),
    ]);
    if (!mounted) return;
    setState(() {
      _reports = r as List<SupplierReport>;
      _settlements = s as List<ConsignmentSettlement>;
      _loading = false;
    });
  }

  Future<void> _paySupplier(SupplierReport report) async {
    final state = context.read<AppState>();
    final period = AppFormatters.localDayKey(DateTime.now()).substring(0, 7);
    await state.consignmentRepo.createSettlement(report, period);
    state.notifyDataChanged();
    if (mounted) {
      SnackbarHelper.showSuccess(
        context,
        'Settlement untuk ${report.supplierName} dicatat',
      );
    }
  }

  Future<void> _markPaid(String id) async {
    final state = context.read<AppState>();
    await state.consignmentRepo.markSettlementPaid(id);
    state.notifyDataChanged();
    if (mounted) {
      SnackbarHelper.showSuccess(context, 'Settlement ditandai lunas');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Konsinyasi'),
            Text(
              'Barang titipan belum diselesaikan',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_reports.isEmpty && _settlements.isEmpty)
              ? const EmptyState(
                  icon: Icons.handshake_outlined,
                  title: 'Belum ada penjualan konsinyasi',
                  subtitle:
                      'Tandai produk sebagai barang titipan di halaman Produk',
                )
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    if (_reports.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_outline,
                                  color: Colors.green),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Semua penjualan konsinyasi saat ini sudah di-settlement.',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ..._reports.map(
                      (report) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            report.supplierName,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          if (report.supplierPhone.isNotEmpty)
                                            Text(
                                              report.supplierPhone,
                                              style: theme.textTheme.bodySmall,
                                            ),
                                        ],
                                      ),
                                    ),
                                    FilledButton(
                                      onPressed: () => _paySupplier(report),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                      ),
                                      child: const Text('Bayar Supplier'),
                                    ),
                                  ],
                                ),
                                const Divider(height: 20),
                                ...report.products.map(
                                  (p) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            '${p.productName} (${p.qtySold}x)',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            'Sup: ${AppFormatters.rupiah(p.supplierShare)}',
                                            textAlign: TextAlign.right,
                                            style:
                                                const TextStyle(fontSize: 12),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            'Toko: ${AppFormatters.rupiah(p.storeShare)}',
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: theme.colorScheme.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const Divider(height: 16),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Total Bayar Supplier (${report.totalSold} pcs)',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                    Text(
                                      AppFormatters.rupiah(
                                          report.totalSupplierShare),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_settlements.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Riwayat Settlement',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._settlements.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              s.supplierName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Chip(
                                              label: Text(
                                                s.isPaid
                                                    ? 'Lunas'
                                                    : 'Belum Bayar',
                                                style: const TextStyle(
                                                    fontSize: 11),
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ],
                                        ),
                                        Text(
                                          'Periode: ${s.period} • Supplier: ${AppFormatters.rupiah(s.supplierShare)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!s.isPaid)
                                    OutlinedButton(
                                      onPressed: () => _markPaid(s.id),
                                      child: const Text('Tandai Lunas'),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
    );
  }
}
