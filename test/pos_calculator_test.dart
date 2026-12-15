import 'package:flutter_test/flutter_test.dart';
import 'package:kasir_retail_flutter/core/engine/pos_calculator.dart';
import 'package:kasir_retail_flutter/core/models/models.dart';

void main() {
  final sampleItems = [
    const CartItem(
      lineId: 'l1',
      productId: 'p1',
      variantId: 'v1',
      name: 'Sneakers Canvas Low',
      variantName: '42 / Hitam',
      sku: 'SHOE-0001-42-HTM',
      unitPrice: 350000,
      costPrice: 185000,
      qty: 2,
    ),
  ];

  test('exclusive PPN with percent discount calculates integer-exact totals', () {
    final res = calculateTotals(
      items: sampleItems, // 700,000
      discountType: 'percent',
      discountValue: 10, // 70,000 -> net 630,000
      taxRate: 11.0, // 69,300
      taxMode: 'exclusive',
    );
    expect(res.subtotal, 700000);
    expect(res.discountAmount, 70000);
    expect(res.taxAmount, 69300);
    expect(res.total, 699300);
    expect(res.totalCost, 370000);
    expect(res.grossProfit, 260000);
  });

  test('inclusive PPN keeps grand total equal to net after discount', () {
    final res = calculateTotals(
      items: sampleItems,
      discountType: 'fixed',
      discountValue: 40000, // net 660,000
      taxRate: 10.0, // 60,000 included
      taxMode: 'inclusive',
    );
    expect(res.total, 660000);
    expect(res.taxAmount, 60000);
  });

  test('split payment calculates remaining and change accurately', () {
    final summary = calculatePaymentSummary(450000, const [
      PaymentSplit(methodId: 'qris', methodName: 'QRIS', methodType: 'qris', amount: 300000),
      PaymentSplit(methodId: 'cash', methodName: 'Tunai', methodType: 'cash', amount: 200000),
    ]);
    expect(summary.paidAmount, 500000);
    expect(summary.changeAmount, 50000);
    expect(summary.isSufficient, isTrue);
  });

  test('auto-SKU and matrix variants generator', () {
    expect(generateSku('shoe', 1, suffix: '42'), 'SHOE-0001-42');
    final variants = buildMatrixVariants(
      productId: 'p1',
      baseSku: 'SHOE-0001',
      basePrice: 349000,
      baseCost: 185000,
      axes: const [
        MapEntry('Ukuran', ['40', '41']),
        MapEntry('Warna', ['Hitam', 'Putih']),
      ],
    );
    expect(variants.length, 4);
    expect(variants.first.sku, 'SHOE-0001-40-HITA');
  });

  test('Rupiah formatting and WhatsApp receipt generation', () {
    expect(formatRupiah(349000), 'Rp349.000');
    expect(normalizeWaPhone('0812-3456-7890'), '6281234567890');
    final tx = TransactionRecord(
      id: 't1',
      invoiceNo: 'INV-261215-1234',
      items: sampleItems,
      subtotal: 700000,
      taxName: 'PPN',
      taxRate: 11,
      taxMode: 'exclusive',
      taxAmount: 77000,
      total: 777000,
      totalCost: 370000,
      payments: const [
        PaymentSplit(methodId: 'cash', methodName: 'Tunai', methodType: 'cash', amount: 800000),
      ],
      paidAmount: 800000,
      changeAmount: 23000,
      createdAt: DateTime(2026, 12, 15, 10, 30).millisecondsSinceEpoch,
    );
    final receipt = formatWhatsAppReceipt(tx, const StoreSettings(storeName: 'Urban Step'));
    expect(receipt, contains('Urban Step'));
    expect(receipt, contains('Rp777.000'));
    expect(receipt, contains('42 / Hitam'));
  });
}
