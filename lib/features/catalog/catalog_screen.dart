import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/db/app_database.dart';
import '../../core/engine/pos_calculator.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/barcode_lookup_service.dart';
import '../../core/services/printer_service.dart';
import '../pos/barcode_scanner_widget.dart';
import 'rapid_scan_screen.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  String _search = '';

  void _openLabelModal({
    required String name,
    String? variantName,
    required String code,
    required int price,
    required String sym,
  }) {
    var thermal33x15 = true;
    var copies = 6;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Cetak Label Barcode'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                variantName != null ? '$name — $variantName' : name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('Kode: $code • ${formatRupiah(price, symbol: sym)}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Stiker 33×15mm')),
                  ButtonSegment(value: false, label: Text('Kertas A4')),
                ],
                selected: {thermal33x15},
                onSelectionChanged: (v) => setS(() => thermal33x15 = v.first),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: '$copies',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jumlah Stiker (1–60)'),
                onChanged: (v) => copies = (int.tryParse(v) ?? 6).clamp(1, 60),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await PrinterService.previewAndPrintLabels(
                  productName: name,
                  variantName: variantName,
                  code: code,
                  price: price,
                  currencySymbol: sym,
                  thermal33x15: thermal33x15,
                  copies: copies,
                );
              },
              icon: const Icon(Icons.print),
              label: const Text('Cetak Label'),
            ),
          ],
        ),
      ),
    );
  }

  void _openProductForm({
    Product? existing,
    required List<Category> categories,
    required List<ProductVariant> existingVariants,
    required int nextSeq,
  }) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final skuCtrl = TextEditingController(
      text: existing?.sku ?? generateSku('PRD', nextSeq),
    );
    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    final priceCtrl = TextEditingController(text: existing != null ? '${existing.basePrice}' : '');
    final costCtrl = TextEditingController(text: existing != null ? '${existing.costPrice}' : '');
    final stockCtrl = TextEditingController(text: existing != null ? '${existing.stockQty}' : '10');
    final lowCtrl = TextEditingController(text: existing != null ? '${existing.lowStockThreshold}' : '5');
    final axis1NameCtrl = TextEditingController(text: 'Ukuran');
    final axis1ValCtrl = TextEditingController(text: '40, 41, 42');
    final axis2NameCtrl = TextEditingController(text: 'Warna');
    final axis2ValCtrl = TextEditingController(text: 'Hitam, Putih');

    var catId = existing?.categoryId ?? (categories.isNotEmpty ? categories.first.id : 'uncategorized');
    var hasVariants = existing?.hasVariants ?? false;
    var isPinned = existing?.isPinned ?? false;
    var variants = [...existingVariants];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'Tambah Produk' : 'Edit Produk',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Produk *'),
                  ),
                  const SizedBox(height: 10),
                  if (categories.isNotEmpty)
                    DropdownButtonFormField<String>(
                      value: categories.any((c) => c.id == catId) ? catId : categories.first.id,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                      items: categories
                          .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                          .toList(),
                      onChanged: (v) => setModal(() => catId = v ?? catId),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Harga Jual (Rp) *'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: costCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Harga Modal'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: skuCtrl,
                          decoration: const InputDecoration(labelText: 'Kode Produk'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: barcodeCtrl,
                          decoration: InputDecoration(
                            labelText: 'Barcode (Opsional)',
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.qr_code_scanner),
                              onPressed: () => showBarcodeScannerModal(
                                ctx,
                                onCodeDetected: (code) {
                                  barcodeCtrl.text = code;
                                  if (nameCtrl.text.trim().isEmpty) {
                                    BarcodeLookupService.lookup(code).then((found) {
                                      if (ctx.mounted &&
                                          found != null &&
                                          found.isNotEmpty &&
                                          nameCtrl.text.trim().isEmpty) {
                                        nameCtrl.text = found;
                                      }
                                    });
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Sematkan ke Tab Favorit'),
                    subtitle: const Text('Tampil di tab Favorit agar cepat dipilih'),
                    value: isPinned,
                    onChanged: (v) => setModal(() => isPinned = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Produk Punya Varian (Ukuran / Warna)'),
                    value: hasVariants,
                    onChanged: (v) => setModal(() => hasVariants = v),
                  ),
                  if (!hasVariants)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: stockCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Stok Awal'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: lowCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Batas Stok Menipis'),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: axis1NameCtrl,
                                  decoration: const InputDecoration(labelText: 'Pilihan 1'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: axis1ValCtrl,
                                  decoration: const InputDecoration(labelText: 'Daftar pilihan (pisah koma)'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: axis2NameCtrl,
                                  decoration: const InputDecoration(labelText: 'Pilihan 2'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: axis2ValCtrl,
                                  decoration: const InputDecoration(labelText: 'Daftar pilihan (pisah koma)'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              final generated = buildMatrixVariants(
                                productId: existing?.id ?? 'temp',
                                baseSku: skuCtrl.text.trim().isEmpty
                                    ? generateSku('PRD', nextSeq)
                                    : skuCtrl.text.trim(),
                                basePrice: int.tryParse(priceCtrl.text) ?? 0,
                                baseCost: int.tryParse(costCtrl.text) ?? 0,
                                axes: [
                                  MapEntry(axis1NameCtrl.text, axis1ValCtrl.text.split(',')),
                                  MapEntry(axis2NameCtrl.text, axis2ValCtrl.text.split(',')),
                                ],
                              );
                              setModal(() => variants = generated);
                            },
                            icon: const Icon(Icons.auto_fix_high),
                            label: Text('Buat Daftar Varian (${variants.length})'),
                          ),
                          if (variants.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            ...variants.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final v = entry.value;
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('${v.name} (${v.sku})',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                subtitle: Text(
                                    'Harga: ${formatRupiah(v.sellingPrice)} • Stok: ${v.stockQty}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                                  onPressed: () => setModal(() => variants.removeAt(idx)),
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: const Color(0xFF059669),
                    ),
                    onPressed: () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) return;
                      final now = DateTime.now().millisecondsSinceEpoch;
                      final pid = existing?.id ?? genId('prd');
                      final basePrice = int.tryParse(priceCtrl.text.trim()) ?? 0;
                      final costPrice = int.tryParse(costCtrl.text.trim()) ?? 0;
                      final finalSku = skuCtrl.text.trim().isEmpty
                          ? generateSku('PRD', nextSeq)
                          : skuCtrl.text.trim();

                      final cleanVars = hasVariants
                          ? variants
                              .map((v) => ProductVariant(
                                    id: v.id,
                                    productId: pid,
                                    name: v.name,
                                    attributes: v.attributes,
                                    sku: v.sku,
                                    barcode: v.barcode,
                                    costPrice: v.costPrice > 0 ? v.costPrice : costPrice,
                                    sellingPrice: v.sellingPrice > 0 ? v.sellingPrice : basePrice,
                                    stockQty: v.stockQty,
                                    lowStockThreshold: v.lowStockThreshold,
                                  ))
                              .toList()
                          : <ProductVariant>[];

                      final totalStock = hasVariants
                          ? cleanVars.fold<int>(0, (s, v) => s + v.stockQty)
                          : (int.tryParse(stockCtrl.text.trim()) ?? 0);

                      final prod = Product(
                        id: pid,
                        categoryId: catId,
                        name: name,
                        sku: finalSku,
                        barcode: barcodeCtrl.text.trim().isEmpty ? null : barcodeCtrl.text.trim(),
                        basePrice: basePrice,
                        costPrice: costPrice,
                        stockQty: totalStock,
                        lowStockThreshold: int.tryParse(lowCtrl.text.trim()) ?? 5,
                        hasVariants: hasVariants && cleanVars.isNotEmpty,
                        isPinned: isPinned,
                        createdAt: existing?.createdAt ?? now,
                        updatedAt: now,
                      );

                      await AppDatabase.instance.saveProductWithVariants(prod, cleanVars);
                      invalidateDb(ref);
                      Navigator.pop(ctx);
                    },
                    child: const Text('Simpan Produk'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openAddCategoryDialog(int nextOrder) {
    final ctrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Kategori'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Nama Kategori'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              await AppDatabase.instance.upsertCategory(
                Category(id: genId('cat'), name: ctrl.text.trim(), sortOrder: nextOrder),
              );
              invalidateDb(ref);
              Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const StoreSettings();
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final products = ref.watch(productsProvider).valueOrNull ?? const [];
    final variants = ref.watch(variantsProvider).valueOrNull ?? const [];
    final sym = settings.currencySymbol;

    final filtered = products.where((p) {
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          (p.barcode ?? '').toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF059669),
        foregroundColor: Colors.white,
        onPressed: () => _openProductForm(
          categories: categories,
          existingVariants: const [],
          nextSeq: products.length + 1,
        ),
        icon: const Icon(Icons.add),
        label: const Text('Produk'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Cari nama produk atau barcode...',
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const RapidScanScreen()),
                    ),
                    icon: const Icon(Icons.qr_code_scanner, size: 18),
                    label: const Text('Scan Massal'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: () => _openAddCategoryDialog(categories.length + 1),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: const Text('Kategori'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('Belum ada produk di katalog.'))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 80),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final p = filtered[idx];
                        final pVars = variants.where((v) => v.productId == p.id).toList();
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p.name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold, fontSize: 15)),
                                          Text(
                                            '${p.sku}${p.barcode != null ? ' • ${p.barcode}' : ''}',
                                            style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 11,
                                                color: Colors.black54),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        p.isPinned ? Icons.star : Icons.star_border,
                                        color: p.isPinned ? Colors.amber : Colors.grey,
                                      ),
                                      onPressed: () async {
                                        await AppDatabase.instance
                                            .togglePinProduct(p.id, !p.isPinned);
                                        invalidateDb(ref);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      formatRupiah(p.basePrice, symbol: sym),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF047857),
                                        fontSize: 15,
                                      ),
                                    ),
                                    if (p.costPrice > 0)
                                      Chip(
                                        label: Text('Modal ${formatRupiah(p.costPrice, symbol: sym)}',
                                            style: const TextStyle(fontSize: 11)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    Chip(
                                      label: Text('Stok ${p.stockQty}',
                                          style: const TextStyle(fontSize: 11)),
                                      backgroundColor: p.stockQty <= p.lowStockThreshold
                                          ? Colors.amber.shade100
                                          : null,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ),
                                if (p.hasVariants && pVars.isNotEmpty) ...[
                                  const Divider(height: 16),
                                  ...pVars.map((v) => Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 2),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${v.name} (${v.barcode ?? v.sku})',
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                            ),
                                            Text(
                                              '${formatRupiah(v.sellingPrice, symbol: sym)} [${v.stockQty}]',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600, fontSize: 12),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.print, size: 18),
                                              tooltip: 'Cetak Label Varian',
                                              onPressed: () => _openLabelModal(
                                                name: p.name,
                                                variantName: v.name,
                                                code: v.barcode ?? v.sku,
                                                price: v.sellingPrice,
                                                sym: sym,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )),
                                ],
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (!p.hasVariants)
                                      TextButton.icon(
                                        onPressed: () => _openLabelModal(
                                          name: p.name,
                                          code: p.barcode ?? p.sku,
                                          price: p.basePrice,
                                          sym: sym,
                                        ),
                                        icon: const Icon(Icons.print, size: 16),
                                        label: const Text('Label'),
                                      ),
                                    TextButton.icon(
                                      onPressed: () => _openProductForm(
                                        existing: p,
                                        categories: categories,
                                        existingVariants: pVars,
                                        nextSeq: products.length + 1,
                                      ),
                                      icon: const Icon(Icons.edit, size: 16),
                                      label: const Text('Edit'),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                                      onPressed: () async {
                                        await AppDatabase.instance.deleteProduct(p.id);
                                        invalidateDb(ref);
                                      },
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
        ),
      ),
    );
  }
}
