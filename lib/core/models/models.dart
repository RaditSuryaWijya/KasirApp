import 'dart:convert';
import 'dart:math';

String genId(String prefix) {
  final rand = Random();
  final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final r = rand.nextInt(1 << 20).toRadixString(36).padLeft(4, '0');
  return '${prefix}_${ts}_$r';
}

class PaymentMethodConfig {
  final String id;
  final String name;
  final String type; // cash, qris, edc, transfer, other
  final bool enabled;

  const PaymentMethodConfig({
    required this.id,
    required this.name,
    required this.type,
    this.enabled = true,
  });

  PaymentMethodConfig copyWith({String? name, String? type, bool? enabled}) =>
      PaymentMethodConfig(
        id: id,
        name: name ?? this.name,
        type: type ?? this.type,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'type': type,
        'enabled': enabled,
      };

  factory PaymentMethodConfig.fromMap(Map<String, dynamic> m) =>
      PaymentMethodConfig(
        id: m['id'] as String,
        name: m['name'] as String,
        type: (m['type'] as String?) ?? 'other',
        enabled: m['enabled'] == true || m['enabled'] == 1,
      );
}

const defaultPaymentMethods = <PaymentMethodConfig>[
  PaymentMethodConfig(id: 'cash', name: 'Tunai', type: 'cash', enabled: true),
  PaymentMethodConfig(id: 'qris', name: 'QRIS Statis', type: 'qris', enabled: true),
  PaymentMethodConfig(id: 'edc', name: 'Debit / EDC', type: 'edc', enabled: true),
  PaymentMethodConfig(id: 'transfer', name: 'Transfer Bank', type: 'transfer', enabled: true),
];

class StoreSettings {
  final bool onboardingCompleted;
  final String storeName;
  final String storeAddress;
  final String storePhone;
  final String receiptFooter;
  final String receiptWidth; // '58mm' or '80mm'
  final String? printerMac;
  final String? printerName;
  final String currencySymbol;
  final String taxName;
  final double taxRate;
  final String taxMode; // 'exclusive' or 'inclusive'
  final bool allowNegativeStock;
  final List<PaymentMethodConfig> paymentMethods;
  final int? lastBackupAt;

  const StoreSettings({
    this.onboardingCompleted = false,
    this.storeName = 'Toko Retail KasirLokal',
    this.storeAddress = 'Jl. Merdeka No. 10',
    this.storePhone = '081234567890',
    this.receiptFooter = 'Terima kasih telah berbelanja!',
    this.receiptWidth = '58mm',
    this.printerMac,
    this.printerName,
    this.currencySymbol = 'Rp',
    this.taxName = 'PPN',
    this.taxRate = 11.0,
    this.taxMode = 'exclusive',
    this.allowNegativeStock = false,
    this.paymentMethods = defaultPaymentMethods,
    this.lastBackupAt,
  });

  StoreSettings copyWith({
    bool? onboardingCompleted,
    String? storeName,
    String? storeAddress,
    String? storePhone,
    String? receiptFooter,
    String? receiptWidth,
    String? printerMac,
    String? printerName,
    String? currencySymbol,
    String? taxName,
    double? taxRate,
    String? taxMode,
    bool? allowNegativeStock,
    List<PaymentMethodConfig>? paymentMethods,
    int? lastBackupAt,
  }) =>
      StoreSettings(
        onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
        storeName: storeName ?? this.storeName,
        storeAddress: storeAddress ?? this.storeAddress,
        storePhone: storePhone ?? this.storePhone,
        receiptFooter: receiptFooter ?? this.receiptFooter,
        receiptWidth: receiptWidth ?? this.receiptWidth,
        printerMac: printerMac ?? this.printerMac,
        printerName: printerName ?? this.printerName,
        currencySymbol: currencySymbol ?? this.currencySymbol,
        taxName: taxName ?? this.taxName,
        taxRate: taxRate ?? this.taxRate,
        taxMode: taxMode ?? this.taxMode,
        allowNegativeStock: allowNegativeStock ?? this.allowNegativeStock,
        paymentMethods: paymentMethods ?? this.paymentMethods,
        lastBackupAt: lastBackupAt ?? this.lastBackupAt,
      );

  Map<String, dynamic> toDbMap() => {
        'id': 'default',
        'onboarding_completed': onboardingCompleted ? 1 : 0,
        'store_name': storeName,
        'store_address': storeAddress,
        'store_phone': storePhone,
        'receipt_footer': receiptFooter,
        'receipt_width': receiptWidth,
        'printer_mac': printerMac,
        'printer_name': printerName,
        'currency_symbol': currencySymbol,
        'tax_name': taxName,
        'tax_rate': taxRate,
        'tax_mode': taxMode,
        'allow_negative_stock': allowNegativeStock ? 1 : 0,
        'payment_methods_json': jsonEncode(paymentMethods.map((e) => e.toMap()).toList()),
        'last_backup_at': lastBackupAt,
      };

  factory StoreSettings.fromDbMap(Map<String, dynamic> m) {
    final rawPm = m['payment_methods_json'] as String?;
    final methods = rawPm == null || rawPm.isEmpty
        ? defaultPaymentMethods
        : (jsonDecode(rawPm) as List)
            .map((e) => PaymentMethodConfig.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
    return StoreSettings(
      onboardingCompleted: (m['onboarding_completed'] as int? ?? 0) == 1,
      storeName: (m['store_name'] as String?) ?? 'Toko Retail KasirLokal',
      storeAddress: (m['store_address'] as String?) ?? '',
      storePhone: (m['store_phone'] as String?) ?? '',
      receiptFooter: (m['receipt_footer'] as String?) ?? '',
      receiptWidth: (m['receipt_width'] as String?) ?? '58mm',
      printerMac: m['printer_mac'] as String?,
      printerName: m['printer_name'] as String?,
      currencySymbol: (m['currency_symbol'] as String?) ?? 'Rp',
      taxName: (m['tax_name'] as String?) ?? 'PPN',
      taxRate: (m['tax_rate'] as num?)?.toDouble() ?? 0.0,
      taxMode: (m['tax_mode'] as String?) ?? 'exclusive',
      allowNegativeStock: (m['allow_negative_stock'] as int? ?? 0) == 1,
      paymentMethods: methods,
      lastBackupAt: m['last_backup_at'] as int?,
    );
  }
}

class Category {
  final String id;
  final String name;
  final int sortOrder;

  const Category({required this.id, required this.name, this.sortOrder = 0});

  Map<String, dynamic> toDbMap() => {'id': id, 'name': name, 'sort_order': sortOrder};

  factory Category.fromDbMap(Map<String, dynamic> m) => Category(
        id: m['id'] as String,
        name: m['name'] as String,
        sortOrder: (m['sort_order'] as int?) ?? 0,
      );
}

class Product {
  final String id;
  final String categoryId;
  final String name;
  final String sku;
  final String? barcode;
  final int basePrice;
  final int costPrice;
  final int stockQty;
  final int lowStockThreshold;
  final bool hasVariants;
  final bool isPinned;
  final bool trackStock;
  final bool isActive;
  final int createdAt;
  final int updatedAt;

  const Product({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.sku,
    this.barcode,
    required this.basePrice,
    this.costPrice = 0,
    this.stockQty = 0,
    this.lowStockThreshold = 5,
    this.hasVariants = false,
    this.isPinned = false,
    this.trackStock = true,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'category_id': categoryId,
        'name': name,
        'sku': sku,
        'barcode': barcode,
        'base_price': basePrice,
        'cost_price': costPrice,
        'stock_qty': stockQty,
        'low_stock_threshold': lowStockThreshold,
        'has_variants': hasVariants ? 1 : 0,
        'is_pinned': isPinned ? 1 : 0,
        'track_stock': trackStock ? 1 : 0,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory Product.fromDbMap(Map<String, dynamic> m) => Product(
        id: m['id'] as String,
        categoryId: (m['category_id'] as String?) ?? 'uncategorized',
        name: m['name'] as String,
        sku: m['sku'] as String,
        barcode: m['barcode'] as String?,
        basePrice: (m['base_price'] as num).toInt(),
        costPrice: (m['cost_price'] as num? ?? 0).toInt(),
        stockQty: (m['stock_qty'] as num? ?? 0).toInt(),
        lowStockThreshold: (m['low_stock_threshold'] as num? ?? 5).toInt(),
        hasVariants: (m['has_variants'] as int? ?? 0) == 1,
        isPinned: (m['is_pinned'] as int? ?? 0) == 1,
        trackStock: (m['track_stock'] as int? ?? 1) == 1,
        isActive: (m['is_active'] as int? ?? 1) == 1,
        createdAt: (m['created_at'] as num? ?? 0).toInt(),
        updatedAt: (m['updated_at'] as num? ?? 0).toInt(),
      );
}

class ProductVariant {
  final String id;
  final String productId;
  final String name;
  final Map<String, String> attributes;
  final String sku;
  final String? barcode;
  final int costPrice;
  final int sellingPrice;
  final int stockQty;
  final int lowStockThreshold;

  const ProductVariant({
    required this.id,
    required this.productId,
    required this.name,
    required this.attributes,
    required this.sku,
    this.barcode,
    this.costPrice = 0,
    required this.sellingPrice,
    this.stockQty = 0,
    this.lowStockThreshold = 3,
  });

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'product_id': productId,
        'name': name,
        'attributes_json': jsonEncode(attributes),
        'sku': sku,
        'barcode': barcode,
        'cost_price': costPrice,
        'selling_price': sellingPrice,
        'stock_qty': stockQty,
        'low_stock_threshold': lowStockThreshold,
      };

  factory ProductVariant.fromDbMap(Map<String, dynamic> m) {
    final rawAttr = m['attributes_json'] as String? ?? '{}';
    final decoded = Map<String, dynamic>.from(jsonDecode(rawAttr) as Map);
    return ProductVariant(
      id: m['id'] as String,
      productId: m['product_id'] as String,
      name: m['name'] as String,
      attributes: decoded.map((k, v) => MapEntry(k, v.toString())),
      sku: m['sku'] as String,
      barcode: m['barcode'] as String?,
      costPrice: (m['cost_price'] as num? ?? 0).toInt(),
      sellingPrice: (m['selling_price'] as num).toInt(),
      stockQty: (m['stock_qty'] as num? ?? 0).toInt(),
      lowStockThreshold: (m['low_stock_threshold'] as num? ?? 3).toInt(),
    );
  }
}

class CartItem {
  final String lineId;
  final String? productId;
  final String? variantId;
  final String name;
  final String? variantName;
  final String? sku;
  final int unitPrice;
  final int costPrice;
  final int qty;
  final int itemDiscount; // nominal per line
  final bool isCustom;

  const CartItem({
    required this.lineId,
    this.productId,
    this.variantId,
    required this.name,
    this.variantName,
    this.sku,
    required this.unitPrice,
    this.costPrice = 0,
    this.qty = 1,
    this.itemDiscount = 0,
    this.isCustom = false,
  });

  int get lineTotal => max(0, (unitPrice * qty) - itemDiscount);

  CartItem copyWith({int? qty, int? itemDiscount}) => CartItem(
        lineId: lineId,
        productId: productId,
        variantId: variantId,
        name: name,
        variantName: variantName,
        sku: sku,
        unitPrice: unitPrice,
        costPrice: costPrice,
        qty: qty ?? this.qty,
        itemDiscount: itemDiscount ?? this.itemDiscount,
        isCustom: isCustom,
      );

  Map<String, dynamic> toMap() => {
        'line_id': lineId,
        'product_id': productId,
        'variant_id': variantId,
        'name': name,
        'variant_name': variantName,
        'sku': sku,
        'unit_price': unitPrice,
        'cost_price': costPrice,
        'qty': qty,
        'item_discount': itemDiscount,
        'is_custom': isCustom ? 1 : 0,
      };

  factory CartItem.fromMap(Map<String, dynamic> m) => CartItem(
        lineId: (m['line_id'] as String?) ?? genId('ln'),
        productId: m['product_id'] as String?,
        variantId: m['variant_id'] as String?,
        name: m['name'] as String,
        variantName: m['variant_name'] as String?,
        sku: m['sku'] as String?,
        unitPrice: (m['unit_price'] as num).toInt(),
        costPrice: (m['cost_price'] as num? ?? 0).toInt(),
        qty: (m['qty'] as num? ?? 1).toInt(),
        itemDiscount: (m['item_discount'] as num? ?? 0).toInt(),
        isCustom: m['is_custom'] == 1 || m['is_custom'] == true,
      );
}

class HeldCart {
  final String id;
  final String label;
  final String? customerName;
  final List<CartItem> items;
  final String discountType; // 'fixed' or 'percent'
  final int discountValue;
  final int createdAt;

  const HeldCart({
    required this.id,
    required this.label,
    this.customerName,
    required this.items,
    this.discountType = 'fixed',
    this.discountValue = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'label': label,
        'customer_name': customerName,
        'items_json': jsonEncode(items.map((e) => e.toMap()).toList()),
        'discount_type': discountType,
        'discount_value': discountValue,
        'created_at': createdAt,
      };

  factory HeldCart.fromDbMap(Map<String, dynamic> m) => HeldCart(
        id: m['id'] as String,
        label: m['label'] as String,
        customerName: m['customer_name'] as String?,
        items: (jsonDecode(m['items_json'] as String) as List)
            .map((e) => CartItem.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        discountType: (m['discount_type'] as String?) ?? 'fixed',
        discountValue: (m['discount_value'] as num? ?? 0).toInt(),
        createdAt: (m['created_at'] as num).toInt(),
      );
}

class PaymentSplit {
  final String methodId;
  final String methodName;
  final String methodType; // cash, qris, edc, transfer, other
  final int amount;

  const PaymentSplit({
    required this.methodId,
    required this.methodName,
    required this.methodType,
    required this.amount,
  });

  PaymentSplit copyWith({
    String? methodId,
    String? methodName,
    String? methodType,
    int? amount,
  }) =>
      PaymentSplit(
        methodId: methodId ?? this.methodId,
        methodName: methodName ?? this.methodName,
        methodType: methodType ?? this.methodType,
        amount: amount ?? this.amount,
      );

  Map<String, dynamic> toMap() => {
        'method_id': methodId,
        'method_name': methodName,
        'method_type': methodType,
        'amount': amount,
      };

  factory PaymentSplit.fromMap(Map<String, dynamic> m) => PaymentSplit(
        methodId: m['method_id'] as String,
        methodName: m['method_name'] as String,
        methodType: (m['method_type'] as String?) ?? 'other',
        amount: (m['amount'] as num).toInt(),
      );
}

class TransactionRecord {
  final String id;
  final String invoiceNo;
  final String? shiftId;
  final List<CartItem> items;
  final int subtotal;
  final String discountType;
  final int discountValue;
  final int discountAmount;
  final String taxName;
  final double taxRate;
  final String taxMode;
  final int taxAmount;
  final int total;
  final int totalCost;
  final List<PaymentSplit> payments;
  final int paidAmount;
  final int changeAmount;
  final String? customerName;
  final String? customerPhone;
  final String? note;
  final String status; // 'completed' or 'void'
  final int createdAt;

  const TransactionRecord({
    required this.id,
    required this.invoiceNo,
    this.shiftId,
    required this.items,
    required this.subtotal,
    this.discountType = 'fixed',
    this.discountValue = 0,
    this.discountAmount = 0,
    required this.taxName,
    required this.taxRate,
    required this.taxMode,
    required this.taxAmount,
    required this.total,
    required this.totalCost,
    required this.payments,
    required this.paidAmount,
    required this.changeAmount,
    this.customerName,
    this.customerPhone,
    this.note,
    this.status = 'completed',
    required this.createdAt,
  });

  int get grossProfit => total - taxAmount - totalCost;

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'invoice_no': invoiceNo,
        'shift_id': shiftId,
        'subtotal': subtotal,
        'discount_type': discountType,
        'discount_value': discountValue,
        'discount_amount': discountAmount,
        'tax_name': taxName,
        'tax_rate': taxRate,
        'tax_mode': taxMode,
        'tax_amount': taxAmount,
        'total': total,
        'total_cost': totalCost,
        'paid_amount': paidAmount,
        'change_amount': changeAmount,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        'note': note,
        'status': status,
        'created_at': createdAt,
      };
}

class StockMovement {
  final String id;
  final String productId;
  final String? variantId;
  final String productName;
  final String? variantName;
  final String type; // sale, restock, opname, return_void
  final int qtyDelta;
  final int stockAfter;
  final String? note;
  final String? refId;
  final int createdAt;

  const StockMovement({
    required this.id,
    required this.productId,
    this.variantId,
    required this.productName,
    this.variantName,
    required this.type,
    required this.qtyDelta,
    required this.stockAfter,
    this.note,
    this.refId,
    required this.createdAt,
  });

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'product_id': productId,
        'variant_id': variantId,
        'product_name': productName,
        'variant_name': variantName,
        'type': type,
        'qty_delta': qtyDelta,
        'stock_after': stockAfter,
        'note': note,
        'ref_id': refId,
        'created_at': createdAt,
      };

  factory StockMovement.fromDbMap(Map<String, dynamic> m) => StockMovement(
        id: m['id'] as String,
        productId: m['product_id'] as String,
        variantId: m['variant_id'] as String?,
        productName: (m['product_name'] as String?) ?? '',
        variantName: m['variant_name'] as String?,
        type: m['type'] as String,
        qtyDelta: (m['qty_delta'] as num).toInt(),
        stockAfter: (m['stock_after'] as num).toInt(),
        note: m['note'] as String?,
        refId: m['ref_id'] as String?,
        createdAt: (m['created_at'] as num).toInt(),
      );
}

class ShiftRecord {
  final String id;
  final String cashierName;
  final int openedAt;
  final int? closedAt;
  final int openingCash;
  final int? expectedCash;
  final int? actualCash;
  final int? variance;
  final String status; // 'open' or 'closed'
  final String? note;

  const ShiftRecord({
    required this.id,
    required this.cashierName,
    required this.openedAt,
    this.closedAt,
    required this.openingCash,
    this.expectedCash,
    this.actualCash,
    this.variance,
    this.status = 'open',
    this.note,
  });

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'cashier_name': cashierName,
        'opened_at': openedAt,
        'closed_at': closedAt,
        'opening_cash': openingCash,
        'expected_cash': expectedCash,
        'actual_cash': actualCash,
        'variance': variance,
        'status': status,
        'note': note,
      };

  factory ShiftRecord.fromDbMap(Map<String, dynamic> m) => ShiftRecord(
        id: m['id'] as String,
        cashierName: m['cashier_name'] as String,
        openedAt: (m['opened_at'] as num).toInt(),
        closedAt: (m['closed_at'] as num?)?.toInt(),
        openingCash: (m['opening_cash'] as num).toInt(),
        expectedCash: (m['expected_cash'] as num?)?.toInt(),
        actualCash: (m['actual_cash'] as num?)?.toInt(),
        variance: (m['variance'] as num?)?.toInt(),
        status: (m['status'] as String?) ?? 'open',
        note: m['note'] as String?,
      );
}
