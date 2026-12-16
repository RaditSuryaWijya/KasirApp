import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/models.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'kasir_retail_pos.db');
    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: _onCreate,
    );
    return _db!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE store_settings (
        id TEXT PRIMARY KEY,
        onboarding_completed INTEGER NOT NULL DEFAULT 0,
        store_name TEXT NOT NULL,
        store_address TEXT NOT NULL DEFAULT '',
        store_phone TEXT NOT NULL DEFAULT '',
        receipt_footer TEXT NOT NULL DEFAULT '',
        receipt_width TEXT NOT NULL DEFAULT '58mm',
        printer_mac TEXT,
        printer_name TEXT,
        currency_symbol TEXT NOT NULL DEFAULT 'Rp',
        tax_name TEXT NOT NULL DEFAULT 'PPN',
        tax_rate REAL NOT NULL DEFAULT 11.0,
        tax_mode TEXT NOT NULL DEFAULT 'exclusive',
        allow_negative_stock INTEGER NOT NULL DEFAULT 0,
        payment_methods_json TEXT NOT NULL,
        last_backup_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        category_id TEXT NOT NULL,
        name TEXT NOT NULL,
        sku TEXT NOT NULL,
        barcode TEXT,
        base_price INTEGER NOT NULL,
        cost_price INTEGER NOT NULL DEFAULT 0,
        stock_qty INTEGER NOT NULL DEFAULT 0,
        low_stock_threshold INTEGER NOT NULL DEFAULT 5,
        has_variants INTEGER NOT NULL DEFAULT 0,
        is_pinned INTEGER NOT NULL DEFAULT 0,
        track_stock INTEGER NOT NULL DEFAULT 1,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_products_sku ON products(sku)');
    await db.execute('CREATE INDEX idx_products_barcode ON products(barcode)');
    await db.execute('CREATE INDEX idx_products_name ON products(name)');

    await db.execute('''
      CREATE TABLE product_variants (
        id TEXT PRIMARY KEY,
        product_id TEXT NOT NULL,
        name TEXT NOT NULL,
        attributes_json TEXT NOT NULL,
        sku TEXT NOT NULL,
        barcode TEXT,
        cost_price INTEGER NOT NULL DEFAULT 0,
        selling_price INTEGER NOT NULL,
        stock_qty INTEGER NOT NULL DEFAULT 0,
        low_stock_threshold INTEGER NOT NULL DEFAULT 3
      )
    ''');
    await db.execute('CREATE INDEX idx_variants_product ON product_variants(product_id)');
    await db.execute('CREATE INDEX idx_variants_sku ON product_variants(sku)');
    await db.execute('CREATE INDEX idx_variants_barcode ON product_variants(barcode)');

    await db.execute('''
      CREATE TABLE stock_movements (
        id TEXT PRIMARY KEY,
        product_id TEXT NOT NULL,
        variant_id TEXT,
        product_name TEXT NOT NULL,
        variant_name TEXT,
        type TEXT NOT NULL,
        qty_delta INTEGER NOT NULL,
        stock_after INTEGER NOT NULL,
        note TEXT,
        ref_id TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_movements_created ON stock_movements(created_at DESC)');

    await db.execute('''
      CREATE TABLE held_carts (
        id TEXT PRIMARY KEY,
        label TEXT NOT NULL,
        customer_name TEXT,
        items_json TEXT NOT NULL,
        discount_type TEXT NOT NULL DEFAULT 'fixed',
        discount_value INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        invoice_no TEXT NOT NULL UNIQUE,
        shift_id TEXT,
        subtotal INTEGER NOT NULL,
        discount_type TEXT NOT NULL DEFAULT 'fixed',
        discount_value INTEGER NOT NULL DEFAULT 0,
        discount_amount INTEGER NOT NULL DEFAULT 0,
        tax_name TEXT NOT NULL,
        tax_rate REAL NOT NULL,
        tax_mode TEXT NOT NULL,
        tax_amount INTEGER NOT NULL,
        total INTEGER NOT NULL,
        total_cost INTEGER NOT NULL,
        paid_amount INTEGER NOT NULL,
        change_amount INTEGER NOT NULL,
        customer_name TEXT,
        customer_phone TEXT,
        note TEXT,
        status TEXT NOT NULL DEFAULT 'completed',
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_tx_created ON transactions(created_at DESC)');

    await db.execute('''
      CREATE TABLE transaction_items (
        id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        product_id TEXT,
        variant_id TEXT,
        name TEXT NOT NULL,
        variant_name TEXT,
        sku TEXT,
        unit_price INTEGER NOT NULL,
        cost_price INTEGER NOT NULL DEFAULT 0,
        qty INTEGER NOT NULL,
        item_discount INTEGER NOT NULL DEFAULT 0,
        is_custom INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE transaction_payments (
        id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        method_id TEXT NOT NULL,
        method_name TEXT NOT NULL,
        method_type TEXT NOT NULL,
        amount INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE shifts (
        id TEXT PRIMARY KEY,
        cashier_name TEXT NOT NULL,
        opened_at INTEGER NOT NULL,
        closed_at INTEGER,
        opening_cash INTEGER NOT NULL,
        expected_cash INTEGER,
        actual_cash INTEGER,
        variance INTEGER,
        status TEXT NOT NULL DEFAULT 'open',
        note TEXT
      )
    ''');

    await db.insert('store_settings', const StoreSettings().toDbMap());
  }

  // --- Settings ---
  Future<StoreSettings> getSettings() async {
    final db = await database;
    final rows = await db.query('store_settings', where: 'id = ?', whereArgs: ['default']);
    if (rows.isEmpty) {
      const def = StoreSettings();
      await db.insert('store_settings', def.toDbMap());
      return def;
    }
    return StoreSettings.fromDbMap(rows.first);
  }

  Future<void> saveSettings(StoreSettings settings) async {
    final db = await database;
    await db.insert(
      'store_settings',
      settings.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Categories ---
  Future<List<Category>> getCategories() async {
    final db = await database;
    final rows = await db.query('categories', orderBy: 'sort_order ASC, name ASC');
    return rows.map(Category.fromDbMap).toList();
  }

  Future<void> upsertCategory(Category c) async {
    final db = await database;
    await db.insert('categories', c.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteCategory(String id) async {
    final db = await database;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  // --- Products & Variants ---
  Future<List<Product>> getProducts() async {
    final db = await database;
    final rows = await db.query('products', where: 'is_active = 1', orderBy: 'updated_at DESC');
    return rows.map(Product.fromDbMap).toList();
  }

  Future<List<ProductVariant>> getAllVariants() async {
    final db = await database;
    final rows = await db.query('product_variants');
    return rows.map(ProductVariant.fromDbMap).toList();
  }

  Future<void> saveProductWithVariants(Product product, List<ProductVariant> variants) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert('products', product.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('product_variants', where: 'product_id = ?', whereArgs: [product.id]);
      for (final v in variants) {
        await txn.insert('product_variants', v.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> togglePinProduct(String productId, bool pinned) async {
    final db = await database;
    await db.update('products', {'is_pinned': pinned ? 1 : 0}, where: 'id = ?', whereArgs: [productId]);
  }

  Future<void> deleteProduct(String productId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('products', where: 'id = ?', whereArgs: [productId]);
      await txn.delete('product_variants', where: 'product_id = ?', whereArgs: [productId]);
    });
  }

  // --- Inventory & Stock Movements ---
  Future<void> adjustStock({
    required String productId,
    String? variantId,
    required String productName,
    String? variantName,
    required String type, // 'restock' | 'opname'
    required int newStockQty,
    String? note,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      int currentQty = 0;
      if (variantId != null) {
        final rows = await txn.query('product_variants', where: 'id = ?', whereArgs: [variantId]);
        if (rows.isEmpty) return;
        currentQty = (rows.first['stock_qty'] as num).toInt();
        await txn.update('product_variants', {'stock_qty': newStockQty}, where: 'id = ?', whereArgs: [variantId]);
        final allVars = await txn.query('product_variants', where: 'product_id = ?', whereArgs: [productId]);
        final totalStock = allVars.fold<int>(0, (s, r) => s + (r['stock_qty'] as num).toInt());
        await txn.update('products', {'stock_qty': totalStock, 'updated_at': now}, where: 'id = ?', whereArgs: [productId]);
      } else {
        final rows = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
        if (rows.isEmpty) return;
        currentQty = (rows.first['stock_qty'] as num).toInt();
        await txn.update('products', {'stock_qty': newStockQty, 'updated_at': now}, where: 'id = ?', whereArgs: [productId]);
      }

      final movement = StockMovement(
        id: genId('stk'),
        productId: productId,
        variantId: variantId,
        productName: productName,
        variantName: variantName,
        type: type,
        qtyDelta: newStockQty - currentQty,
        stockAfter: newStockQty,
        note: note,
        createdAt: now,
      );
      await txn.insert('stock_movements', movement.toDbMap());
    });
  }

  Future<List<StockMovement>> getStockMovements({int limit = 100}) async {
    final db = await database;
    final rows = await db.query('stock_movements', orderBy: 'created_at DESC', limit: limit);
    return rows.map(StockMovement.fromDbMap).toList();
  }

  // --- Held Carts (Parkir Keranjang) ---
  Future<List<HeldCart>> getHeldCarts() async {
    final db = await database;
    final rows = await db.query('held_carts', orderBy: 'created_at DESC');
    return rows.map(HeldCart.fromDbMap).toList();
  }

  Future<void> saveHeldCart(HeldCart cart) async {
    final db = await database;
    await db.insert('held_carts', cart.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteHeldCart(String id) async {
    final db = await database;
    await db.delete('held_carts', where: 'id = ?', whereArgs: [id]);
  }

  // --- Checkout (ACID Transaction + Stock Deduction + Stock Movement Log) ---
  Future<void> completeTransaction(TransactionRecord tx, {String? heldCartId}) async {
    final db = await database;
    final now = tx.createdAt;
    await db.transaction((txn) async {
      await txn.insert('transactions', tx.toDbMap());

      for (final item in tx.items) {
        await txn.insert('transaction_items', {
          'id': genId('txi'),
          'transaction_id': tx.id,
          'product_id': item.productId,
          'variant_id': item.variantId,
          'name': item.name,
          'variant_name': item.variantName,
          'sku': item.sku,
          'unit_price': item.unitPrice,
          'cost_price': item.costPrice,
          'qty': item.qty,
          'item_discount': item.itemDiscount,
          'is_custom': item.isCustom ? 1 : 0,
        });

        if (item.productId != null) {
          final pRows = await txn.query('products', where: 'id = ?', whereArgs: [item.productId]);
          if (pRows.isNotEmpty && (pRows.first['track_stock'] as int? ?? 1) == 1) {
            int afterStock = 0;
            if (item.variantId != null) {
              final vRows = await txn.query('product_variants', where: 'id = ?', whereArgs: [item.variantId]);
              if (vRows.isNotEmpty) {
                final cur = (vRows.first['stock_qty'] as num).toInt();
                afterStock = cur - item.qty;
                await txn.update('product_variants', {'stock_qty': afterStock}, where: 'id = ?', whereArgs: [item.variantId]);
                final allVars = await txn.query('product_variants', where: 'product_id = ?', whereArgs: [item.productId]);
                final sumStock = allVars.fold<int>(0, (s, r) => s + (r['stock_qty'] as num).toInt());
                await txn.update('products', {'stock_qty': sumStock, 'updated_at': now}, where: 'id = ?', whereArgs: [item.productId]);
              }
            } else {
              final cur = (pRows.first['stock_qty'] as num).toInt();
              afterStock = cur - item.qty;
              await txn.update('products', {'stock_qty': afterStock, 'updated_at': now}, where: 'id = ?', whereArgs: [item.productId]);
            }

            await txn.insert(
              'stock_movements',
              StockMovement(
                id: genId('stk'),
                productId: item.productId!,
                variantId: item.variantId,
                productName: item.name,
                variantName: item.variantName,
                type: 'sale',
                qtyDelta: -item.qty,
                stockAfter: afterStock,
                refId: tx.invoiceNo,
                createdAt: now,
              ).toDbMap(),
            );
          }
        }
      }

      for (final pSplit in tx.payments) {
        await txn.insert('transaction_payments', {
          'id': genId('txp'),
          'transaction_id': tx.id,
          'method_id': pSplit.methodId,
          'method_name': pSplit.methodName,
          'method_type': pSplit.methodType,
          'amount': pSplit.amount,
        });
      }

      if (heldCartId != null) {
        await txn.delete('held_carts', where: 'id = ?', whereArgs: [heldCartId]);
      }
    });
  }

  Future<List<TransactionRecord>> getTransactions({int limit = 200}) async {
    final db = await database;
    final txRows = await db.query('transactions', orderBy: 'created_at DESC', limit: limit);
    if (txRows.isEmpty) return [];

    final ids = txRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    final itemRows = await db.rawQuery(
      'SELECT * FROM transaction_items WHERE transaction_id IN ($placeholders)',
      ids,
    );
    final payRows = await db.rawQuery(
      'SELECT * FROM transaction_payments WHERE transaction_id IN ($placeholders)',
      ids,
    );

    final itemsByTx = <String, List<CartItem>>{};
    for (final r in itemRows) {
      final tid = r['transaction_id'] as String;
      itemsByTx.putIfAbsent(tid, () => []).add(CartItem.fromMap(r));
    }
    final paysByTx = <String, List<PaymentSplit>>{};
    for (final r in payRows) {
      final tid = r['transaction_id'] as String;
      paysByTx.putIfAbsent(tid, () => []).add(PaymentSplit.fromMap(r));
    }

    return txRows.map((r) {
      final tid = r['id'] as String;
      return TransactionRecord(
        id: tid,
        invoiceNo: r['invoice_no'] as String,
        shiftId: r['shift_id'] as String?,
        items: itemsByTx[tid] ?? const [],
        subtotal: (r['subtotal'] as num).toInt(),
        discountType: (r['discount_type'] as String?) ?? 'fixed',
        discountValue: (r['discount_value'] as num? ?? 0).toInt(),
        discountAmount: (r['discount_amount'] as num? ?? 0).toInt(),
        taxName: (r['tax_name'] as String?) ?? 'PPN',
        taxRate: (r['tax_rate'] as num? ?? 0).toDouble(),
        taxMode: (r['tax_mode'] as String?) ?? 'exclusive',
        taxAmount: (r['tax_amount'] as num? ?? 0).toInt(),
        total: (r['total'] as num).toInt(),
        totalCost: (r['total_cost'] as num? ?? 0).toInt(),
        payments: paysByTx[tid] ?? const [],
        paidAmount: (r['paid_amount'] as num).toInt(),
        changeAmount: (r['change_amount'] as num).toInt(),
        customerName: r['customer_name'] as String?,
        customerPhone: r['customer_phone'] as String?,
        note: r['note'] as String?,
        status: (r['status'] as String?) ?? 'completed',
        createdAt: (r['created_at'] as num).toInt(),
      );
    }).toList();
  }

  Future<void> voidTransaction(TransactionRecord tx, {bool restoreStock = true}) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.update('transactions', {'status': 'void'}, where: 'id = ?', whereArgs: [tx.id]);
      if (!restoreStock) return;

      for (final item in tx.items) {
        if (item.productId == null) continue;
        final pRows = await txn.query('products', where: 'id = ?', whereArgs: [item.productId]);
        if (pRows.isEmpty || (pRows.first['track_stock'] as int? ?? 1) != 1) continue;

        int afterStock = 0;
        if (item.variantId != null) {
          final vRows = await txn.query('product_variants', where: 'id = ?', whereArgs: [item.variantId]);
          if (vRows.isNotEmpty) {
            afterStock = (vRows.first['stock_qty'] as num).toInt() + item.qty;
            await txn.update('product_variants', {'stock_qty': afterStock}, where: 'id = ?', whereArgs: [item.variantId]);
            final allVars = await txn.query('product_variants', where: 'product_id = ?', whereArgs: [item.productId]);
            final sumStock = allVars.fold<int>(0, (s, r) => s + (r['stock_qty'] as num).toInt());
            await txn.update('products', {'stock_qty': sumStock, 'updated_at': now}, where: 'id = ?', whereArgs: [item.productId]);
          }
        } else {
          afterStock = (pRows.first['stock_qty'] as num).toInt() + item.qty;
          await txn.update('products', {'stock_qty': afterStock, 'updated_at': now}, where: 'id = ?', whereArgs: [item.productId]);
        }

        await txn.insert(
          'stock_movements',
          StockMovement(
            id: genId('stk'),
            productId: item.productId!,
            variantId: item.variantId,
            productName: item.name,
            variantName: item.variantName,
            type: 'return_void',
            qtyDelta: item.qty,
            stockAfter: afterStock,
            note: 'Batal ${tx.invoiceNo}',
            refId: tx.invoiceNo,
            createdAt: now,
          ).toDbMap(),
        );
      }
    });
  }

  // --- Shifts ---
  Future<List<ShiftRecord>> getShifts() async {
    final db = await database;
    final rows = await db.query('shifts', orderBy: 'opened_at DESC', limit: 30);
    return rows.map(ShiftRecord.fromDbMap).toList();
  }

  Future<ShiftRecord?> getOpenShift() async {
    final db = await database;
    final rows = await db.query('shifts', where: 'status = ?', whereArgs: ['open'], limit: 1);
    return rows.isEmpty ? null : ShiftRecord.fromDbMap(rows.first);
  }

  Future<void> openShift(ShiftRecord shift) async {
    final db = await database;
    await db.insert('shifts', shift.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> closeShift({
    required String shiftId,
    required int expectedCash,
    required int actualCash,
    String? note,
  }) async {
    final db = await database;
    await db.update(
      'shifts',
      {
        'closed_at': DateTime.now().millisecondsSinceEpoch,
        'expected_cash': expectedCash,
        'actual_cash': actualCash,
        'variance': actualCash - expectedCash,
        'status': 'closed',
        'note': note,
      },
      where: 'id = ?',
      whereArgs: [shiftId],
    );
  }

  // --- JSON Snapshot Export & Restore ---
  Future<String> exportJsonSnapshot() async {
    final db = await database;
    const tables = [
      'store_settings',
      'categories',
      'products',
      'product_variants',
      'stock_movements',
      'held_carts',
      'transactions',
      'transaction_items',
      'transaction_payments',
      'shifts',
    ];
    final data = <String, dynamic>{};
    for (final t in tables) {
      data[t] = await db.query(t);
    }
    return jsonEncode({
      'app': 'kasir-retail-flutter',
      'version': 1,
      'exported_at': DateTime.now().millisecondsSinceEpoch,
      'data': data,
    });
  }

  Future<void> restoreJsonSnapshot(String rawJson) async {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    if (decoded['app'] != 'kasir-retail-flutter' || decoded['data'] == null) {
      throw const FormatException('Format file backup tidak valid untuk KasirRetail Flutter.');
    }
    final data = Map<String, dynamic>.from(decoded['data'] as Map);
    final db = await database;
    await db.transaction((txn) async {
      for (final entry in data.entries) {
        await txn.delete(entry.key);
        final rows = (entry.value as List).cast<Map>();
        for (final row in rows) {
          await txn.insert(entry.key, Map<String, dynamic>.from(row));
        }
      }
    });
  }

  // --- Realistic Retail Demo Data Seeder ---
  Future<void> seedRetailDemo() async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = await getSettings();

    await db.transaction((txn) async {
      for (final t in [
        'categories',
        'products',
        'product_variants',
        'stock_movements',
        'held_carts',
        'transactions',
        'transaction_items',
        'transaction_payments',
      ]) {
        await txn.delete(t);
      }

      await txn.insert(
        'store_settings',
        existing
            .copyWith(
              onboardingCompleted: true,
              storeName: 'Urban Step Apparel & Shoes',
              storeAddress: 'Jl. Sudirman No. 45, Jakarta',
              storePhone: '081388887766',
              taxName: 'PPN',
              taxRate: 11.0,
              taxMode: 'exclusive',
            )
            .toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      for (final c in const [
        Category(id: 'cat_shoes', name: 'Sepatu', sortOrder: 1),
        Category(id: 'cat_apparel', name: 'Kaos & Jaket', sortOrder: 2),
        Category(id: 'cat_acc', name: 'Aksesoris (Non-Barcode)', sortOrder: 3),
      ]) {
        await txn.insert('categories', c.toDbMap());
      }

      for (final prod in [
        Product(
          id: 'p_sneaker',
          categoryId: 'cat_shoes',
          name: 'Sneakers Canvas Low',
          sku: 'SHOE-0001',
          basePrice: 349000,
          costPrice: 185000,
          stockQty: 26,
          lowStockThreshold: 5,
          hasVariants: true,
          isPinned: true,
          createdAt: now,
          updatedAt: now,
        ),
        Product(
          id: 'p_tee',
          categoryId: 'cat_apparel',
          name: 'Heavyweight Cotton Tee',
          sku: 'APP-0002',
          basePrice: 139000,
          costPrice: 65000,
          stockQty: 32,
          lowStockThreshold: 5,
          hasVariants: true,
          createdAt: now,
          updatedAt: now,
        ),
        Product(
          id: 'p_socks',
          categoryId: 'cat_acc',
          name: 'Kaos Kaki Crew Polos',
          sku: 'ACC-0003',
          barcode: '8991002003004',
          basePrice: 29000,
          costPrice: 11000,
          stockQty: 45,
          lowStockThreshold: 10,
          isPinned: true,
          createdAt: now,
          updatedAt: now,
        ),
        Product(
          id: 'p_bag',
          categoryId: 'cat_acc',
          name: 'Totebag Kanvas Toko',
          sku: 'ACC-0004',
          basePrice: 15000,
          costPrice: 6000,
          stockQty: 3, // low stock demo
          lowStockThreshold: 10,
          isPinned: true,
          createdAt: now,
          updatedAt: now,
        ),
      ]) {
        await txn.insert('products', prod.toDbMap());
      }

      for (final v in const [
        ProductVariant(
          id: 'v_s_40_blk',
          productId: 'p_sneaker',
          name: '40 / Hitam',
          attributes: {'Ukuran': '40', 'Warna': 'Hitam'},
          sku: 'SHOE-0001-40-HTM',
          barcode: '8991234560011',
          costPrice: 185000,
          sellingPrice: 349000,
          stockQty: 8,
          lowStockThreshold: 3,
        ),
        ProductVariant(
          id: 'v_s_41_blk',
          productId: 'p_sneaker',
          name: '41 / Hitam',
          attributes: {'Ukuran': '41', 'Warna': 'Hitam'},
          sku: 'SHOE-0001-41-HTM',
          barcode: '8991234560028',
          costPrice: 185000,
          sellingPrice: 349000,
          stockQty: 2, // low stock demo
          lowStockThreshold: 3,
        ),
        ProductVariant(
          id: 'v_s_42_blk',
          productId: 'p_sneaker',
          name: '42 / Hitam',
          attributes: {'Ukuran': '42', 'Warna': 'Hitam'},
          sku: 'SHOE-0001-42-HTM',
          barcode: '8991234560035',
          costPrice: 185000,
          sellingPrice: 349000,
          stockQty: 6,
          lowStockThreshold: 3,
        ),
        ProductVariant(
          id: 'v_s_42_wht',
          productId: 'p_sneaker',
          name: '42 / Putih',
          attributes: {'Ukuran': '42', 'Warna': 'Putih'},
          sku: 'SHOE-0001-42-PTH',
          costPrice: 185000,
          sellingPrice: 359000,
          stockQty: 10,
          lowStockThreshold: 3,
        ),
        ProductVariant(
          id: 'v_t_m_blk',
          productId: 'p_tee',
          name: 'M / Hitam',
          attributes: {'Ukuran': 'M', 'Warna': 'Hitam'},
          sku: 'APP-0002-M-HTM',
          barcode: '8995551110010',
          costPrice: 65000,
          sellingPrice: 139000,
          stockQty: 16,
          lowStockThreshold: 5,
        ),
        ProductVariant(
          id: 'v_t_l_wht',
          productId: 'p_tee',
          name: 'L / Putih',
          attributes: {'Ukuran': 'L', 'Warna': 'Putih'},
          sku: 'APP-0002-L-PTH',
          costPrice: 65000,
          sellingPrice: 149000,
          stockQty: 16,
          lowStockThreshold: 5,
        ),
      ]) {
        await txn.insert('product_variants', v.toDbMap());
      }
    });
  }
}
