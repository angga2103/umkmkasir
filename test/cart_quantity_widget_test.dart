import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/core/theme/app_theme.dart';
import 'package:umkm_kasir/domain/models/transaction.dart';
import 'package:umkm_kasir/ui/features/kasir/widgets/cart_sheet.dart';

void main() {
  testWidgets('CartSheet direct quantity tap updates quantity, validates stock, and cancels cleanly',
      (tester) async {
    var cart = [
      const CartItem(
        productId: 'p1',
        productName: 'Air Mineral 600ml',
        sellPrice: 4000,
        wholesalePrice: 3500,
        buyPrice: 2500,
        maxStock: 50,
        quantity: 3,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return CartSheet(
                cart: cart,
                taxPercent: 0,
                onUpdateQty: (id, qty) {
                  setState(() {
                    if (qty <= 0) {
                      cart = [];
                    } else {
                      cart = [cart.first.copyWith(quantity: qty)];
                    }
                  });
                },
                onToggleWholesale: (id, useWholesale) {},
                onSetDiscount: (id, type, val) {},
                onClearCart: () {},
                onProceedToPay: () {},
              );
            },
          ),
        ),
      ),
    );

    // Tap quantity badge "3"
    await tester.tap(find.byKey(const ValueKey('qty-tap-p1')));
    await tester.pumpAndSettle();

    // Try exceeding stock (99 > 50)
    await tester.enterText(find.byType(TextField).last, '99');
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Melebihi stok tersedia'), findsOneWidget);

    // Enter valid quantity 25 and confirm
    await tester.enterText(find.byType(TextField).last, '25');
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();
    expect(cart.single.quantity, 25);
    expect(cart.single.subtotal, 100000);

    // Tap again and cancel -> quantity remains 25
    await tester.tap(find.byKey(const ValueKey('qty-tap-p1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '10');
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(cart.single.quantity, 25);
  });
}
