import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/sales/domain/sales_models.dart';

void main() {
  test('web activity date, amount and detail survive parsing', () {
    final row = ActivityItem.fromJson({
      'id': 'a',
      'date': '2026-12-15T08:15:00+07:00',
      'detail': '2 lon',
      'amount': 20000,
    });
    expect(row.occurredAt.toUtc(), DateTime.utc(2026, 12, 15, 1, 15));
    expect(row.description, '2 lon');
    expect(row.amount, 20000);
  });

  test('retail and purchase units use separate database prices', () {
    final p = ProductItem.fromJson({
      'units': [
        {
          'key': 'base',
          'factor': 1,
          'can_sell': true,
          'can_purchase': false,
          'sale_price': 10000,
        },
        {
          'key': 'case',
          'factor': 24,
          'can_sell': false,
          'can_purchase': true,
          'purchase_price': 144000,
        },
      ],
    });
    final retail = p.forOperation(purchase: false).units.single;
    final stock = p.forOperation(purchase: true).units.single;
    expect(retail.salePrice, 10000);
    expect(retail.purchasePrice, isNull);
    expect(stock.factorToBase, 24);
    expect(stock.purchasePrice, 144000);
  });
}
