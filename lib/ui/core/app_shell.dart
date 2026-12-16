import 'package:flutter/material.dart';

import '../features/dashboard/dashboard_screen.dart';
import '../features/hutang/hutang_screen.dart';
import '../features/kasir/kasir_screen.dart';
import '../features/konsinyasi/konsinyasi_screen.dart';
import '../features/laporan/laporan_screen.dart';
import '../features/pelanggan/pelanggan_screen.dart';
import '../features/pengaturan/pengaturan_screen.dart';
import '../features/produk/produk_screen.dart';
import '../features/tentang/tentang_aplikasi_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  // Primary 4 tabs: 0=Beranda, 1=Kasir, 2=Produk, 3=Laporan
  // Secondary screens reachable from Beranda / Lainnya sheet:
  // 4=Pelanggan, 5=Hutang, 6=Konsinyasi, 7=Pengaturan, 8=Tentang Aplikasi
  int _activePage = 0;

  int get _navIndex => _activePage < 4 ? _activePage : 4;

  void _navigateTo(int pageIndex) {
    setState(() => _activePage = pageIndex);
  }

  void _openMoreSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Menu Lainnya',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                _MoreTile(
                  icon: Icons.people_alt_outlined,
                  color: Colors.blue,
                  title: 'Pelanggan',
                  subtitle: 'Database pelanggan, limit hutang & tagihan WA',
                  selected: _activePage == 4,
                  onTap: () {
                    Navigator.pop(ctx);
                    _navigateTo(4);
                  },
                ),
                _MoreTile(
                  icon: Icons.credit_card_outlined,
                  color: Colors.orange,
                  title: 'Hutang & Cicilan',
                  subtitle: 'Kelola piutang, jatuh tempo & pembayaran',
                  selected: _activePage == 5,
                  onTap: () {
                    Navigator.pop(ctx);
                    _navigateTo(5);
                  },
                ),
                _MoreTile(
                  icon: Icons.handshake_outlined,
                  color: Colors.teal,
                  title: 'Konsinyasi (Titipan)',
                  subtitle: 'Bagi hasil supplier & riwayat settlement',
                  selected: _activePage == 6,
                  onTap: () {
                    Navigator.pop(ctx);
                    _navigateTo(6);
                  },
                ),
                _MoreTile(
                  icon: Icons.settings_outlined,
                  color: Colors.brown,
                  title: 'Pengaturan',
                  subtitle: 'Info toko, printer Bluetooth, backup terenkripsi & RBAC',
                  selected: _activePage == 7,
                  onTap: () {
                    Navigator.pop(ctx);
                    _navigateTo(7);
                  },
                ),
                _MoreTile(
                  icon: Icons.info_outline_rounded,
                  color: Colors.redAccent,
                  title: 'Tentang Aplikasi',
                  subtitle: 'Info developer, bantuan WhatsApp & dukungan donasi',
                  selected: _activePage == 8,
                  onTap: () {
                    Navigator.pop(ctx);
                    _navigateTo(8);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardScreen(onNavigateTab: _navigateTo),
      const KasirScreen(),
      const ProdukScreen(),
      const LaporanScreen(),
      const PelangganScreen(),
      const HutangScreen(),
      const KonsinyasiScreen(),
      const PengaturanScreen(),
      const TentangAplikasiScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _activePage,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        onDestinationSelected: (index) {
          if (index == 4) {
            _openMoreSheet();
          } else {
            _navigateTo(index);
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale_rounded),
            label: 'Kasir',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2_rounded),
            label: 'Produk',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'Laporan',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'Lainnya',
          ),
        ],
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: selected,
      selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.08),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.14),
        child: Icon(icon, color: color),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
