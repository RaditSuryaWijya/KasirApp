import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/db/app_database.dart';
import '../../core/engine/pos_calculator.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/barcode_lookup_service.dart';
import '../../core/services/printer_service.dart';
import 'barcode_scanner_widget.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _searchCtrl = TextEditingController();
  String _selectedCat = 'all';
  bool _dockedScanner = false;
  bool _quickAddOpen = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showSnack(String msg, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: color ?? const Color(0xFF0F172A),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _handleBarcodeInput(
    String rawCode,
    List<Product> products,
    List<ProductVariant> variants,
    List<Category> categories,
    StoreSettings settings,
  ) {
    final code = rawCode.trim().toLowerCase();
    if (code.isEmpty) return;

    // 1. Match variant barcode or SKU
    for (final v in variants) {
      if ((v.barcode ?? '').toLowerCase() == code || v.sku.toLowerCase() == code) {
        final parent = products.where((p) => p.id == v.productId).firstOrNull;
        if (parent != null) {
          if (parent.trackStock && !settings.allowNegativeStock && v.stockQty <= 0) {
            _showSnack('Stok ${parent.name} (${v.name}) habis!', color: Colors.orange.shade800);
            return;
          }
          ref.read(cartProvider.notifier).addItem(
                CartItem(
                  lineId: genId('ln'),
                  productId: parent.id,
                  variantId: v.id,
                  name: parent.name,
                  variantName: v.name,
                  sku: v.sku,
                  unitPrice: v.sellingPrice,
                  costPrice: v.costPrice > 0 ? v.costPrice : parent.costPrice,
                ),
              );
          _showSnack('+1 ${parent.name} (${v.name})', color: const Color(0xFF059669));
          return;
        }
      }
    }

    // 2. Match single product barcode or SKU
    for (final p in products) {
      if ((p.barcode ?? '').toLowerCase() == code || p.sku.toLowerCase() == code) {
        _onProductTap(p, variants, settings);
        return;
      }
    }

    // 3. Not found — open quick add sheet so cashier can register & sell immediately
    _showQuickAddProductSheet(rawCode.trim(), categories, products.length + 1);
  }

  Future<void> _showQuickAddProductSheet(
    String barcode,
    List<Category> categories,
    int nextSeq,
  ) async {
    if (_quickAddOpen || !mounted) return;
    setState(() => _quickAddOpen = true);

    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final stockCtrl = TextEditingController(text: '10');
    var catId = categories.isNotEmpty ? categories.first.id : 'uncategorized';
    var lookingUp = true;
    var autoFilled = false;
    var lookupStarted = false;
    String? errorText;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          if (!lookupStarted) {
            lookupStarted = true;
            BarcodeLookupService.lookup(barcode).then((found) {
              if (!ctx.mounted) return;
              setModal(() {
                lookingUp = false;
                if (found != null && found.isNotEmpty && nameCtrl.text.trim().isEmpty) {
                  nameCtrl.text = found;
                  autoFilled = true;
                }
              });
            });
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.add_box_outlined, color: Color(0xFF059669)),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Produk Belum Terdaftar',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            barcode,
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (lookingUp)
                      const Row(
                        children: [
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Mencari info produk...',
                            style: TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ],
                      )
                    else if (autoFilled)
                      const Row(
                        children: [
                          Icon(Icons.check_circle, size: 14, color: Color(0xFF059669)),
                          SizedBox(width: 6),
                          Text(
                            'Nama produk diisi otomatis',
                            style: TextStyle(fontSize: 12, color: Color(0xFF047857)),
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Nama Produk *'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: priceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Harga Jual (Rp) *'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: stockCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Stok Awal'),
                          ),
                        ),
                      ],
                    ),
                    if (categories.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: categories.any((c) => c.id == catId) ? catId : categories.first.id,
                        decoration: const InputDecoration(labelText: 'Kategori'),
                        items: categories
                            .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                            .toList(),
                        onChanged: (v) => setModal(() => catId = v ?? catId),
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: const Color(0xFF059669),
                      ),
                      onPressed: () async {
                        final name = nameCtrl.text.trim();
                        final price = int.tryParse(priceCtrl.text.trim()) ?? 0;
                        final stock = (int.tryParse(stockCtrl.text.trim()) ?? 10).clamp(0, 1 << 20);
                        if (name.isEmpty || price <= 0) {
                          setModal(() => errorText = 'Isi nama produk dan harga jual terlebih dahulu.');
                          return;
                        }

                        final now = DateTime.now().millisecondsSinceEpoch;
                        final prod = Product(
                          id: genId('prd'),
                          categoryId: catId,
                          name: name,
                          sku: generateSku('PRD', nextSeq),
                          barcode: barcode,
                          basePrice: price,
                          stockQty: stock,
                          createdAt: now,
                          updatedAt: now,
                        );

                        await AppDatabase.instance.saveProductWithVariants(prod, const []);
                        ref.read(cartProvider.notifier).addItem(
                              CartItem(
                                lineId: genId('ln'),
                                productId: prod.id,
                                name: prod.name,
                                sku: prod.sku,
                                unitPrice: prod.basePrice,
                                costPrice: prod.costPrice,
                              ),
                            );
                        invalidateDb(ref);
                        if (ctx.mounted) Navigator.pop(ctx);
                        _showSnack('+1 ${prod.name} (tersimpan ke katalog)',
                            color: const Color(0xFF059669));
                      },
                      icon: const Icon(Icons.add_shopping_cart),
                      label: const Text('Simpan & Masuk Keranjang'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    nameCtrl.dispose();
    priceCtrl.dispose();
    stockCtrl.dispose();
    if (mounted) setState(() => _quickAddOpen = false);
  }

  void _onProductTap(
    Product product,
    List<ProductVariant> allVariants,
    StoreSettings settings,
  ) {
    final pVars = allVariants.where((v) => v.productId == product.id).toList();
    if (product.hasVariants && pVars.isNotEmpty) {
      _showVariantPicker(product, pVars, settings);
      return;
    }

    if (product.trackStock && !settings.allowNegativeStock && product.stockQty <= 0) {
      _showSnack('Stok "${product.name}" habis!', color: Colors.orange.shade800);
      return;
    }

    ref.read(cartProvider.notifier).addItem(
          CartItem(
            lineId: genId('ln'),
            productId: product.id,
            name: product.name,
            sku: product.sku,
            unitPrice: product.basePrice,
            costPrice: product.costPrice,
          ),
        );
  }

  void _showVariantPicker(
    Product product,
    List<ProductVariant> pVars,
    StoreSettings settings,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(product.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('Pilih varian:', style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: pVars.map((v) {
                  final out = product.trackStock && !settings.allowNegativeStock && v.stockQty <= 0;
                  return InkWell(
                    onTap: out
                        ? null
                        : () {
                            ref.read(cartProvider.notifier).addItem(
                                  CartItem(
                                    lineId: genId('ln'),
                                    productId: product.id,
                                    variantId: v.id,
                                    name: product.name,
                                    variantName: v.name,
                                    sku: v.sku,
                                    unitPrice: v.sellingPrice,
                                    costPrice: v.costPrice > 0 ? v.costPrice : product.costPrice,
                                  ),
                                );
                            Navigator.of(ctx).pop();
                          },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 155,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: out ? Colors.grey.shade200 : Colors.white,
                        border: Border.all(
                          color: out ? Colors.grey.shade300 : const Color(0xFF059669),
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: out ? Colors.grey : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatRupiah(v.sellingPrice, symbol: settings.currencySymbol),
                            style: const TextStyle(
                              color: Color(0xFF047857),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Stok: ${v.stockQty}',
                            style: TextStyle(
                              fontSize: 11,
                              color: v.stockQty <= v.lowStockThreshold ? Colors.red : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  void _showCustomItemDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Barang Manual'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Nama Item'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Harga (Rp)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final price = int.tryParse(priceCtrl.text.trim()) ?? 0;
              if (name.isEmpty || price <= 0) return;
              ref.read(cartProvider.notifier).addItem(
                    CartItem(
                      lineId: genId('ln'),
                      name: name,
                      unitPrice: price,
                      isCustom: true,
                    ),
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
  }

  Future<void> _holdCurrentCart() async {
    final cart = ref.read(cartProvider);
    if (cart.items.isEmpty) return;
    final label = cart.customerName.trim().isNotEmpty
        ? cart.customerName.trim()
        : 'Parkir ${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}';

    await AppDatabase.instance.saveHeldCart(
      HeldCart(
        id: cart.heldCartId ?? genId('hold'),
        label: label,
        customerName: cart.customerName.trim().isEmpty ? null : cart.customerName.trim(),
        items: cart.items,
        discountType: cart.discountType,
        discountValue: cart.discountValue,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    ref.read(cartProvider.notifier).clear();
    invalidateDb(ref);
    _showSnack('Keranjang "$label" diparkir.', color: const Color(0xFF059669));
  }

  void _showHeldCartsSheet(List<HeldCart> heldList, StoreSettings settings) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Keranjang Diparkir (${heldList.length})',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (heldList.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text('Belum ada keranjang diparkir.')),
                )
              else
                ...heldList.map((h) {
                  final total = calculateTotals(
                    items: h.items,
                    discountType: h.discountType,
                    discountValue: h.discountValue,
                    taxRate: settings.taxRate,
                    taxMode: settings.taxMode,
                  ).total;
                  return ListTile(
                    title: Text(h.label, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${h.items.fold<int>(0, (s, i) => s + i.qty)} item • ${formatRupiah(total, symbol: settings.currencySymbol)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton.tonal(
                          onPressed: () {
                            ref.read(cartProvider.notifier).loadHeldCart(h);
                            Navigator.pop(ctx);
                          },
                          child: const Text('Buka'),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () async {
                            await AppDatabase.instance.deleteHeldCart(h.id);
                            invalidateDb(ref);
                            Navigator.pop(ctx);
                          },
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  void _openPaymentSheet(StoreSettings settings, ShiftRecord? activeShift) {
    final cart = ref.read(cartProvider);
    if (cart.items.isEmpty) return;
    final totals = ref.read(cartProvider.notifier).computeTotals(settings);
    final enabledMethods = settings.paymentMethods.where((m) => m.enabled).toList();
    final first = enabledMethods.isNotEmpty ? enabledMethods.first : defaultPaymentMethods.first;

    var splits = <PaymentSplit>[
      PaymentSplit(
        methodId: first.id,
        methodName: first.name,
        methodType: first.type,
        amount: totals.total,
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final summary = calculatePaymentSummary(totals.total, splits);
          final sym = settings.currencySymbol;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total Tagihan', style: TextStyle(color: Colors.white60, fontSize: 12)),
                              Text(
                                formatRupiah(totals.total, symbol: sym),
                                style: const TextStyle(
                                  color: Color(0xFF34D399),
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                summary.remaining > 0 ? 'Kurang' : 'Kembalian',
                                style: const TextStyle(color: Colors.white60, fontSize: 12),
                              ),
                              Text(
                                formatRupiah(
                                  summary.remaining > 0 ? summary.remaining : summary.changeAmount,
                                  symbol: sym,
                                ),
                                style: TextStyle(
                                  color: summary.remaining > 0 ? Colors.amber : Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(splits.length, (idx) {
                      final sp = splits[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Metode Bayar ${splits.length > 1 ? '#${idx + 1}' : ''}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                  if (splits.length > 1)
                                    TextButton(
                                      onPressed: () => setModalState(() => splits.removeAt(idx)),
                                      child: const Text('Hapus', style: TextStyle(color: Colors.red)),
                                    ),
                                ],
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: enabledMethods.map((m) {
                                  final selected = sp.methodId == m.id;
                                  return ChoiceChip(
                                    label: Text(m.name),
                                    selected: selected,
                                    onSelected: (_) => setModalState(() {
                                      splits[idx] = sp.copyWith(
                                        methodId: m.id,
                                        methodName: m.name,
                                        methodType: m.type,
                                      );
                                    }),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                key: ValueKey('split_${idx}_${sp.amount}'),
                                initialValue: sp.amount.toString(),
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Nominal Bayar'),
                                onChanged: (val) {
                                  final numVal = int.tryParse(val) ?? 0;
                                  setModalState(() => splits[idx] = sp.copyWith(amount: numVal));
                                },
                              ),
                              if (sp.methodType == 'cash') ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    ActionChip(
                                      label: const Text('Uang Pas'),
                                      onPressed: () {
                                        final others = splits
                                            .asMap()
                                            .entries
                                            .where((e) => e.key != idx)
                                            .fold<int>(0, (s, e) => s + e.value.amount);
                                        final exact = (totals.total - others).clamp(0, 1 << 30);
                                        setModalState(() => splits[idx] = sp.copyWith(amount: exact));
                                      },
                                    ),
                                    for (final denom in const [10000, 20000, 50000, 100000])
                                      ActionChip(
                                        label: Text(formatRupiah(denom, symbol: sym)),
                                        onPressed: () => setModalState(
                                            () => splits[idx] = sp.copyWith(amount: denom)),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                    if (enabledMethods.length > 1 && splits.length < 3)
                      OutlinedButton.icon(
                        onPressed: () {
                          final next = enabledMethods.firstWhere(
                            (m) => !splits.any((s) => s.methodId == m.id),
                            orElse: () => enabledMethods.first,
                          );
                          setModalState(() {
                            splits.add(PaymentSplit(
                              methodId: next.id,
                              methodName: next.name,
                              methodType: next.type,
                              amount: summary.remaining,
                            ));
                          });
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Gabung Metode Bayar'),
                      ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: const Color(0xFF059669),
                      ),
                      onPressed: !summary.isSufficient
                          ? null
                          : () async {
                              final tx = TransactionRecord(
                                id: genId('tx'),
                                invoiceNo: generateInvoiceNo(),
                                shiftId: activeShift?.id,
                                items: cart.items,
                                subtotal: totals.subtotal,
                                discountType: cart.discountType,
                                discountValue: cart.discountValue,
                                discountAmount: totals.discountAmount,
                                taxName: settings.taxName,
                                taxRate: settings.taxRate,
                                taxMode: settings.taxMode,
                                taxAmount: totals.taxAmount,
                                total: totals.total,
                                totalCost: totals.totalCost,
                                payments: splits.where((s) => s.amount > 0).toList(),
                                paidAmount: summary.paidAmount,
                                changeAmount: summary.changeAmount,
                                customerName:
                                    cart.customerName.trim().isEmpty ? null : cart.customerName.trim(),
                                customerPhone: cart.customerPhone.trim().isEmpty
                                    ? null
                                    : cart.customerPhone.trim(),
                                createdAt: DateTime.now().millisecondsSinceEpoch,
                              );
                              await AppDatabase.instance
                                  .completeTransaction(tx, heldCartId: cart.heldCartId);
                              ref.read(cartProvider.notifier).clear();
                              invalidateDb(ref);
                              Navigator.pop(ctx);
                              if (mounted) _showReceiptSheet(tx, settings);
                            },
                      icon: const Icon(Icons.check_circle),
                      label: const Text('Selesaikan & Cetak Struk', style: TextStyle(fontSize: 16)),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showReceiptSheet(TransactionRecord tx, StoreSettings settings) {
    final phoneCtrl = TextEditingController(text: tx.customerPhone ?? '');
    final receiptText = formatWhatsAppReceipt(tx, settings);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check_circle, color: Color(0xFF059669)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Transaksi Sukses • ${tx.invoiceNo}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: SelectableText(
                    receiptText.replaceAll('*', ''),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'No. WhatsApp Pembeli (opsional)',
                    hintText: '0812xxxxxxxx',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        onPressed: () async {
                          try {
                            await PrinterService.printThermalReceipt(tx, settings);
                            _showSnack('Struk terkirim ke printer Bluetooth!', color: const Color(0xFF059669));
                          } catch (e) {
                            _showSnack(e.toString().replaceFirst('Exception: ', ''), color: Colors.red.shade700);
                          }
                        },
                        icon: const Icon(Icons.print),
                        label: const Text('Cetak Struk'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          backgroundColor: const Color(0xFF059669),
                        ),
                        onPressed: () async {
                          final uri = buildWhatsAppUri(receiptText, phone: phoneCtrl.text);
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        },
                        icon: const Icon(Icons.chat),
                        label: const Text('Kirim WA'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCartPanel(StoreSettings settings, ShiftRecord? activeShift) {
    final cart = ref.watch(cartProvider);
    final totals = ref.read(cartProvider.notifier).computeTotals(settings);
    final sym = settings.currencySymbol;

    return Column(
      children: [
        Row(
          children: [
            const Icon(Icons.shopping_cart, color: Color(0xFF059669)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Keranjang (${cart.totalQty})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            TextButton.icon(
              onPressed: _showCustomItemDialog,
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('Manual'),
            ),
            if (cart.items.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.delete_sweep, color: Colors.red),
                onPressed: () => ref.read(cartProvider.notifier).clear(),
                tooltip: 'Kosongkan',
              ),
          ],
        ),
        const Divider(height: 12),
        Expanded(
          child: cart.items.isEmpty
              ? const Center(
                  child: Text(
                    'Keranjang kosong.\nKetuk produk atau scan barcode.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black45),
                  ),
                )
              : ListView.separated(
                  itemCount: cart.items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final item = cart.items[idx];
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.variantName != null
                                      ? '${item.name} (${item.variantName})'
                                      : item.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                                Text(
                                  formatRupiah(item.unitPrice, symbol: sym),
                                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () => ref.read(cartProvider.notifier).decrement(item.lineId),
                          ),
                          Text('${item.qty}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () => ref.read(cartProvider.notifier).increment(item.lineId),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        const Divider(height: 12),
        Row(
          children: [
            const Text('Diskon:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'fixed', label: Text(sym)),
                const ButtonSegment(value: 'percent', label: Text('%')),
              ],
              selected: {cart.discountType},
              onSelectionChanged: (s) =>
                  ref.read(cartProvider.notifier).setDiscount(type: s.first),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: '0',
                ),
                onChanged: (v) => ref
                    .read(cartProvider.notifier)
                    .setDiscount(value: int.tryParse(v) ?? 0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _SummaryRow('Subtotal', formatRupiah(totals.subtotal, symbol: sym)),
        if (totals.discountAmount > 0)
          _SummaryRow('Diskon', '-${formatRupiah(totals.discountAmount, symbol: sym)}',
              color: Colors.red),
        if (totals.taxAmount > 0)
          _SummaryRow('${settings.taxName} (${settings.taxRate.toStringAsFixed(0)}%)',
              formatRupiah(totals.taxAmount, symbol: sym)),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('TOTAL', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              formatRupiah(totals.total, symbol: sym),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Color(0xFF059669),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(52, 48)),
              onPressed: cart.items.isEmpty ? null : _holdCurrentCart,
              child: const Icon(Icons.bookmark_add_outlined),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: const Color(0xFF059669),
                ),
                onPressed: cart.items.isEmpty ? null : () => _openPaymentSheet(settings, activeShift),
                icon: const Icon(Icons.payments),
                label: const Text('BAYAR', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const StoreSettings();
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final products = ref.watch(productsProvider).valueOrNull ?? const [];
    final variants = ref.watch(variantsProvider).valueOrNull ?? const [];
    final heldCarts = ref.watch(heldCartsProvider).valueOrNull ?? const [];
    final activeShift = ref.watch(openShiftProvider).valueOrNull;
    final cart = ref.watch(cartProvider);
    final totals = ref.read(cartProvider.notifier).computeTotals(settings);

    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = products.where((p) {
      if (_selectedCat == 'pinned' && !p.isPinned) return false;
      if (_selectedCat != 'all' && _selectedCat != 'pinned' && p.categoryId != _selectedCat) {
        return false;
      }
      if (query.isEmpty) return true;
      final pVars = variants.where((v) => v.productId == p.id);
      return p.name.toLowerCase().contains(query) ||
          p.sku.toLowerCase().contains(query) ||
          (p.barcode ?? '').toLowerCase().contains(query) ||
          p.basePrice.toString().contains(query) ||
          pVars.any((v) =>
              v.sku.toLowerCase().contains(query) ||
              (v.barcode ?? '').toLowerCase().contains(query));
    }).toList();

    final isTablet = MediaQuery.of(context).size.width >= 840;

    final catalogColumn = Column(
      children: [
        if (_dockedScanner) ...[
          BarcodeScannerPanel(
            docked: true,
            paused: _quickAddOpen,
            onClose: () => setState(() => _dockedScanner = false),
            onCodeDetected: (code) =>
                _handleBarcodeInput(code, products, variants, categories, settings),
          ),
          const SizedBox(height: 8),
        ],
        // Real-time search + HID Barcode Scanner (Enter) + Camera Scan buttons
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Cari nama produk atau barcode...',
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (val) {
                  _handleBarcodeInput(val, products, variants, categories, settings);
                  _searchCtrl.clear();
                  setState(() {});
                },
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: Icon(_dockedScanner ? Icons.videocam_off : Icons.qr_code_scanner),
              tooltip: 'Scan Barcode',
              onPressed: () => setState(() => _dockedScanner = !_dockedScanner),
            ),
            const SizedBox(width: 4),
            Badge(
              isLabelVisible: heldCarts.isNotEmpty,
              label: Text('${heldCarts.length}'),
              child: IconButton.outlined(
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: const Icon(Icons.bookmarks_outlined),
                tooltip: 'Keranjang Diparkir',
                onPressed: () => _showHeldCartsSheet(heldCarts, settings),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Category & Pinned Tabs
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('Semua (${products.length})'),
                  selected: _selectedCat == 'all',
                  onSelected: (_) => setState(() => _selectedCat = 'all'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  avatar: const Icon(Icons.star, size: 16, color: Colors.amber),
                  label: const Text('Favorit'),
                  selected: _selectedCat == 'pinned',
                  onSelected: (_) => setState(() => _selectedCat = 'pinned'),
                ),
              ),
              ...categories.map((c) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(c.name),
                      selected: _selectedCat == c.id,
                      onSelected: (_) => setState(() => _selectedCat = c.id),
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text('Belum ada produk. Tambah di Katalog atau muat Data Contoh di Setelan.'),
                )
              : GridView.builder(
                  padding: EdgeInsets.only(bottom: isTablet ? 12 : 88),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: isTablet ? 3 : 2,
                    childAspectRatio: 1.32,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final p = filtered[idx];
                    final low = p.trackStock && p.stockQty <= p.lowStockThreshold;
                    final out = p.trackStock && !settings.allowNegativeStock && p.stockQty <= 0;
                    return InkWell(
                      onTap: out ? null : () => _onProductTap(p, variants, settings),
                      borderRadius: BorderRadius.circular(14),
                      child: Ink(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: out ? Colors.grey.shade200 : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: low ? Colors.amber.shade400 : Colors.grey.shade200,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        p.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    if (p.isPinned)
                                      const Icon(Icons.star, size: 15, color: Colors.amber),
                                  ],
                                ),
                                Text(
                                  p.barcode ?? p.sku,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    color: Colors.black45,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  formatRupiah(p.basePrice, symbol: settings.currencySymbol),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF047857),
                                    fontSize: 13,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: out
                                        ? Colors.red.shade100
                                        : low
                                            ? Colors.amber.shade100
                                            : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    p.hasVariants ? 'Varian • ${p.stockQty}' : 'Stok ${p.stockQty}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: out
                                          ? Colors.red.shade800
                                          : low
                                              ? Colors.amber.shade900
                                              : Colors.black54,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );

    if (isTablet) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(flex: 7, child: catalogColumn),
            const SizedBox(width: 12),
            Expanded(
              flex: 4,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildCartPanel(settings, activeShift),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        Padding(padding: const EdgeInsets.all(12), child: catalogColumn),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: InkWell(
            onTap: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => FractionallySizedBox(
                  heightFactor: 0.85,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _buildCartPanel(settings, activeShift),
                  ),
                ),
              );
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 58,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: const Color(0xFF10B981),
                        child: Text(
                          '${cart.totalQty}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Keranjang Belanja',
                              style: TextStyle(color: Colors.white70, fontSize: 11)),
                          Text(
                            formatRupiah(totals.total, symbol: settings.currencySymbol),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Row(
                    children: [
                      Text('Bayar',
                          style: TextStyle(
                              color: Color(0xFF6EE7B7), fontWeight: FontWeight.bold)),
                      Icon(Icons.keyboard_arrow_up, color: Color(0xFF6EE7B7)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _SummaryRow(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: color ?? Colors.black54)),
          Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}
