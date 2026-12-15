import 'dart:math';
import '../models/models.dart';

String formatRupiah(int amount, {String symbol = 'Rp'}) {
  final neg = amount < 0;
  final digits = amount.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    if (i > 0 && posFromRight % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return '${neg ? '-' : ''}$symbol$buf';
}

String generateSku(String prefix, int seq, {String? suffix}) {
  final cleanPrefix = prefix
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final head = cleanPrefix.isEmpty
      ? 'PRD'
      : cleanPrefix.substring(0, min(4, cleanPrefix.length));
  final numPart = seq.toString().padLeft(4, '0');
  if (suffix == null || suffix.trim().isEmpty) return '$head-$numPart';
  final cleanSuffix = suffix
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  final trimmed = cleanSuffix.substring(0, min(12, cleanSuffix.length));
  return '$head-$numPart-$trimmed';
}

String generateInvoiceNo([DateTime? now]) {
  final d = now ?? DateTime.now();
  final y = (d.year % 100).toString().padLeft(2, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  final rand = 1000 + Random().nextInt(9000);
  return 'INV-$y$m$day-$rand';
}

List<ProductVariant> buildMatrixVariants({
  required String productId,
  required String baseSku,
  required int basePrice,
  int baseCost = 0,
  required List<MapEntry<String, List<String>>> axes,
}) {
  final cleanAxes = axes
      .map((a) => MapEntry(
            a.key.trim(),
            a.value.map((v) => v.trim()).where((v) => v.isNotEmpty).toList(),
          ))
      .where((a) => a.key.isNotEmpty && a.value.isNotEmpty)
      .toList();

  if (cleanAxes.isEmpty) return [];

  var combos = <Map<String, String>>[{}];
  for (final axis in cleanAxes) {
    combos = [
      for (final prev in combos)
        for (final val in axis.value) {...prev, axis.key: val},
    ];
  }

  return List.generate(combos.length, (idx) {
    final attrs = combos[idx];
    final values = attrs.values.toList();
    final code = values
        .map((v) {
          final c = v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
          return c.substring(0, min(4, c.length));
        })
        .where((s) => s.isNotEmpty)
        .join('-');
    return ProductVariant(
      id: genId('var'),
      productId: productId,
      name: values.join(' / '),
      attributes: attrs,
      sku: '$baseSku-${code.isEmpty ? idx + 1 : code}',
      costPrice: baseCost,
      sellingPrice: basePrice,
      stockQty: 0,
      lowStockThreshold: 3,
    );
  });
}

class PosTotals {
  final int subtotal;
  final int discountAmount;
  final int netAfterDiscount;
  final int taxAmount;
  final int total;
  final int totalCost;
  final int grossProfit;

  const PosTotals({
    required this.subtotal,
    required this.discountAmount,
    required this.netAfterDiscount,
    required this.taxAmount,
    required this.total,
    required this.totalCost,
    required this.grossProfit,
  });
}

PosTotals calculateTotals({
  required List<CartItem> items,
  required String discountType, // 'fixed' | 'percent'
  required int discountValue,
  required double taxRate,
  required String taxMode, // 'exclusive' | 'inclusive'
}) {
  final subtotal = items.fold<int>(0, (sum, i) => sum + i.lineTotal);
  final totalCost = items.fold<int>(0, (sum, i) => sum + (i.costPrice * i.qty));

  final rawDiscount = discountType == 'percent'
      ? (subtotal * discountValue.clamp(0, 100) / 100).round()
      : max(0, discountValue);
  final discountAmount = min(subtotal, rawDiscount);
  final netAfterDiscount = max(0, subtotal - discountAmount);

  final safeTaxRate = max(0.0, taxRate);
  int taxAmount = 0;
  int total = netAfterDiscount;

  if (taxMode == 'exclusive') {
    taxAmount = (netAfterDiscount * safeTaxRate / 100).round();
    total = netAfterDiscount + taxAmount;
  } else {
    final baseExcl = safeTaxRate > 0
        ? netAfterDiscount / (1 + safeTaxRate / 100)
        : netAfterDiscount.toDouble();
    taxAmount = netAfterDiscount - baseExcl.round();
    total = netAfterDiscount;
  }

  final revenueExclTax = taxMode == 'exclusive'
      ? netAfterDiscount
      : netAfterDiscount - taxAmount;
  final grossProfit = revenueExclTax - totalCost;

  return PosTotals(
    subtotal: subtotal,
    discountAmount: discountAmount,
    netAfterDiscount: netAfterDiscount,
    taxAmount: taxAmount,
    total: total,
    totalCost: totalCost,
    grossProfit: grossProfit,
  );
}

class PaymentSummary {
  final int paidAmount;
  final int remaining;
  final int changeAmount;
  final bool isSufficient;

  const PaymentSummary({
    required this.paidAmount,
    required this.remaining,
    required this.changeAmount,
    required this.isSufficient,
  });
}

PaymentSummary calculatePaymentSummary(int total, List<PaymentSplit> splits) {
  final paid = splits.fold<int>(0, (s, p) => s + max(0, p.amount));
  return PaymentSummary(
    paidAmount: paid,
    remaining: max(0, total - paid),
    changeAmount: max(0, paid - total),
    isSufficient: paid >= total && total >= 0,
  );
}

String normalizeWaPhone(String? phone) {
  if (phone == null) return '';
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('0')) return '62${digits.substring(1)}';
  return digits;
}

String formatWhatsAppReceipt(TransactionRecord tx, StoreSettings settings) {
  final sym = settings.currencySymbol;
  final dt = DateTime.fromMillisecondsSinceEpoch(tx.createdAt);
  final dateStr =
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  final lines = <String>[
    '*${settings.storeName}*',
    if (settings.storeAddress.isNotEmpty) settings.storeAddress,
    if (settings.storePhone.isNotEmpty) 'Telp: ${settings.storePhone}',
    '--------------------------------',
    'No: ${tx.invoiceNo}',
    'Tgl: $dateStr',
    if (tx.customerName != null && tx.customerName!.isNotEmpty)
      'Pelanggan: ${tx.customerName}',
    '--------------------------------',
  ];

  for (final item in tx.items) {
    final title = item.variantName != null && item.variantName!.isNotEmpty
        ? '${item.name} (${item.variantName})'
        : item.name;
    lines.add('${item.qty}x $title — ${formatRupiah(item.lineTotal, symbol: sym)}');
  }

  lines.add('--------------------------------');
  lines.add('Subtotal: ${formatRupiah(tx.subtotal, symbol: sym)}');
  if (tx.discountAmount > 0) {
    lines.add('Diskon: -${formatRupiah(tx.discountAmount, symbol: sym)}');
  }
  if (tx.taxAmount > 0) {
    final modeTag = tx.taxMode == 'inclusive' ? ' incl.' : '';
    lines.add(
        '${tx.taxName} (${tx.taxRate.toStringAsFixed(tx.taxRate % 1 == 0 ? 0 : 1)}%$modeTag): ${formatRupiah(tx.taxAmount, symbol: sym)}');
  }
  lines.add('*TOTAL: ${formatRupiah(tx.total, symbol: sym)}*');
  for (final p in tx.payments) {
    lines.add('Bayar (${p.methodName}): ${formatRupiah(p.amount, symbol: sym)}');
  }
  if (tx.changeAmount > 0) {
    lines.add('Kembalian: ${formatRupiah(tx.changeAmount, symbol: sym)}');
  }
  if (settings.receiptFooter.isNotEmpty) {
    lines.add('--------------------------------');
    lines.add(settings.receiptFooter);
  }
  return lines.join('\n');
}

Uri buildWhatsAppUri(String text, {String? phone}) {
  final norm = normalizeWaPhone(phone);
  final encoded = Uri.encodeComponent(text);
  return Uri.parse(
    norm.isEmpty ? 'https://wa.me/?text=$encoded' : 'https://wa.me/$norm?text=$encoded',
  );
}

String _csvEsc(Object? val) {
  final s = (val ?? '').toString();
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

String buildSalesCsv(List<TransactionRecord> txs) {
  final buf = StringBuffer('\uFEFF');
  buf.writeln(
      'No Invoice,Tanggal,Status,Pelanggan,Item,Subtotal,Diskon,Pajak,Total,HPP,Laba Kotor,Metode Bayar');
  for (final t in txs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(t.createdAt).toIso8601String();
    final itemsStr = t.items
        .map((i) => '${i.qty}x ${i.name}${i.variantName != null ? ' (${i.variantName})' : ''}')
        .join('; ');
    final payStr = t.payments.map((p) => '${p.methodName}:${p.amount}').join(' + ');
    buf.writeln([
      t.invoiceNo,
      dt,
      t.status,
      t.customerName ?? '',
      itemsStr,
      t.subtotal,
      t.discountAmount,
      t.taxAmount,
      t.total,
      t.totalCost,
      t.grossProfit,
      payStr,
    ].map(_csvEsc).join(','));
  }
  return buf.toString();
}
