import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/db/app_database.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';

class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  void _openAdjustDialog(
    BuildContext context,
    WidgetRef ref, {
    required String productId,
    String? variantId,
    required String productName,
    String? variantName,
    required int currentStock,
  }) {
    var mode = 'restock'; // 'restock' (+qty) or 'opname' (=qty)
    final qtyCtrl = TextEditingController(text: mode == 'restock' ? '10' : '$currentStock');
    final noteCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(variantName != null ? '$productName ($variantName)' : productName),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Stok saat ini: $currentStock',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'restock', label: Text('Barang Masuk (+)')),
                  ButtonSegment(value: 'opname', label: Text('Stock Opname (=)')),
                ],
                selected: {mode},
                onSelectionChanged: (v) {
                  setS(() {
                    mode = v.first;
                    qtyCtrl.text = mode == 'restock' ? '10' : '$currentStock';
                  });
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: mode == 'restock' ? 'Jumlah Tambah Stok' : 'Stok Fisik Aktual',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Catatan (opsional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                final val = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                final newQty = mode == 'restock' ? currentStock + val : val;
                await AppDatabase.instance.adjustStock(
                  productId: productId,
                  variantId: variantId,
                  productName: productName,
                  variantName: variantName,
                  type: mode,
                  newStockQty: newQty < 0 ? 0 : newQty,
                  note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
                );
                invalidateDb(ref);
                Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productsProvider).valueOrNull ?? const [];
    final variants = ref.watch(variantsProvider).valueOrNull ?? const [];
    final movements = ref.watch(stockMovementsProvider).valueOrNull ?? const [];

    final stockRows = <({
      String productId,
      String? variantId,
      String productName,
      String? variantName,
      String sku,
      int stock,
      int threshold,
    })>[];

    for (final p in products) {
      if (!p.trackStock) continue;
      if (p.hasVariants) {
        for (final v in variants.where((vr) => vr.productId == p.id)) {
          stockRows.add((
            productId: p.id,
            variantId: v.id,
            productName: p.name,
            variantName: v.name,
            sku: v.sku,
            stock: v.stockQty,
            threshold: v.lowStockThreshold,
          ));
        }
      } else {
        stockRows.add((
          productId: p.id,
          variantId: null,
          productName: p.name,
          variantName: null,
          sku: p.sku,
          stock: p.stockQty,
          threshold: p.lowStockThreshold,
        ));
      }
    }

    stockRows.sort((a, b) => (a.stock - a.threshold).compareTo(b.stock - b.threshold));

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Stok & Opname'),
              Tab(text: 'Kartu Stok (Mutasi)'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                // Tab 1: Stock list + Restock/Opname
                stockRows.isEmpty
                    ? const Center(child: Text('Belum ada produk dengan pelacakan stok.'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: stockRows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, idx) {
                          final row = stockRows[idx];
                          final low = row.stock <= row.threshold;
                          return Card(
                            color: low ? Colors.amber.shade50 : null,
                            child: ListTile(
                              title: Text(
                                row.variantName != null
                                    ? '${row.productName} (${row.variantName})'
                                    : row.productName,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              subtitle: Text('SKU: ${row.sku} • Batas min: ${row.threshold}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Chip(
                                    label: Text(
                                      'Stok ${row.stock}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: row.stock <= 0 ? Colors.red.shade900 : null,
                                      ),
                                    ),
                                    backgroundColor: row.stock <= 0
                                        ? Colors.red.shade100
                                        : low
                                            ? Colors.amber.shade200
                                            : const Color(0xFFD1FAE5),
                                  ),
                                  const SizedBox(width: 6),
                                  FilledButton.tonal(
                                    onPressed: () => _openAdjustDialog(
                                      context,
                                      ref,
                                      productId: row.productId,
                                      variantId: row.variantId,
                                      productName: row.productName,
                                      variantName: row.variantName,
                                      currentStock: row.stock,
                                    ),
                                    child: const Text('Atur'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),

                // Tab 2: Stock Movements Audit Log
                movements.isEmpty
                    ? const Center(child: Text('Belum ada riwayat mutasi stok.'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: movements.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, idx) {
                          final m = movements[idx];
                          final dt = DateTime.fromMillisecondsSinceEpoch(m.createdAt);
                          final positive = m.qtyDelta >= 0;
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    positive ? Colors.green.shade100 : Colors.red.shade100,
                                child: Text(
                                  '${positive ? '+' : ''}${m.qtyDelta}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: positive ? Colors.green.shade800 : Colors.red.shade800,
                                  ),
                                ),
                              ),
                              title: Text(
                                m.variantName != null
                                    ? '${m.productName} (${m.variantName})'
                                    : m.productName,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              subtitle: Text(
                                '${m.type.toUpperCase()} • Sisa: ${m.stockAfter} • '
                                '${dt.day}/${dt.month} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
                                '${m.note != null ? ' • ${m.note}' : ''}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
