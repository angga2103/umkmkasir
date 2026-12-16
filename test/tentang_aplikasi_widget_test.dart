import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/core/theme/app_theme.dart';
import 'package:umkm_kasir/services/barcode_scanner_page.dart';
import 'package:umkm_kasir/ui/features/tentang/tentang_aplikasi_screen.dart';

void main() {
  testWidgets(
      'TentangAplikasiScreen displays developer info, WhatsApp, and copies wallet numbers on phone',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? copiedClipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedClipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const TentangAplikasiScreen(),
      ),
    );

    expect(find.text('Tentang Aplikasi'), findsOneWidget);
    expect(find.text('Mas Angga / Mas Ansor'), findsOneWidget);

    await tester.ensureVisible(find.text('DANA'));
    await tester.pumpAndSettle();
    expect(find.text('DANA'), findsOneWidget);
    expect(find.text('GoPay'), findsOneWidget);
    expect(find.text('ShopeePay'), findsOneWidget);
    expect(find.text('081775700114'), findsNWidgets(3));

    final firstCopyBtn = find.text('Salin Nomor').first;
    await tester.ensureVisible(firstCopyBtn);
    await tester.pumpAndSettle();
    await tester.tap(firstCopyBtn);
    await tester.pump();

    expect(copiedClipboard, '081775700114');
    expect(find.textContaining('disalin'), findsOneWidget);
  });

  testWidgets('TentangAplikasiScreen renders cleanly on tablet layout',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 1366);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const TentangAplikasiScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DANA'), findsOneWidget);
    expect(find.text('GoPay'), findsOneWidget);
    expect(find.text('ShopeePay'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('BarcodeScanValidation rejects empty and control-char barcodes', () {
    expect(BarcodeScanValidation.isValidCode('8999999900001'), isTrue);
    expect(BarcodeScanValidation.isValidCode('   '), isFalse);
    expect(BarcodeScanValidation.isValidCode(null), isFalse);
    expect(BarcodeScanValidation.isValidCode('abc\x00123'), isFalse);
  });
}
