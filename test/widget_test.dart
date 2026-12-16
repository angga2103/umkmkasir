import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/core/theme/app_theme.dart';
import 'package:umkm_kasir/ui/core/widgets/stat_card.dart';

void main() {
  testWidgets('StatCard renders title, value, and subtitle', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: StatCard(
            title: 'Omset Hari Ini',
            value: 'Rp 150.000',
            subtitle: '5 transaksi',
            icon: Icons.trending_up,
          ),
        ),
      ),
    );

    expect(find.text('Omset Hari Ini'), findsOneWidget);
    expect(find.text('Rp 150.000'), findsOneWidget);
    expect(find.text('5 transaksi'), findsOneWidget);
  });
}
