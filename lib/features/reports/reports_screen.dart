import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/db/app_database.dart';
import '../../core/engine/pos_calculator.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/gdrive_backup_service.dart';
import '../../core/services/printer_service.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _period = 'day'; // day | week | month | all
  final _cashierCtrl = TextEditingController(text: 'Kasir 1');
  final _openCashCtrl = TextEditingController(text: '200000');
  final _actualCashCtrl = TextEditingController();
  final _shiftNoteCtrl = TextEditingController();
  final _backupService = GDriveBackupService();

  @override
  void dispose() {
    _cashierCtrl.dispose();
    _openCashCtrl.dispose();
    _actualCashCtrl.dispose();
    _shiftNoteCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg.replaceFirst('Exception: ', '')),
        backgroundColor: color ?? const Color(0xFF0F172A),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const StoreSettings();
    final txs = ref.watch(transactionsProvider).valueOrNull ?? const [];
    final openShift = ref.watch(openShiftProvider).valueOrNull;
    final shifts = ref.watch(shiftsProvider).valueOrNull ?? const [];
    final sym = settings.currencySymbol;

    final now = DateTime.now();
    int cutoff = 0;
    if (_period == 'day') {
      cutoff = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    } else if (_period == 'week') {
      cutoff = now.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    } else if (_period == 'month') {
      cutoff = now.subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    }

    final periodTxs = txs.where((t) => t.createdAt >= cutoff).toList();
    final completed = periodTxs.where((t) => t.status == 'completed').toList();

    final revenue = completed.fold<int>(0, (s, t) => s + t.total);
    final profit = completed.fold<int>(0, (s, t) => s + t.grossProfit);
    final marginPct = revenue > 0 ? (profit * 100 / revenue) : 0.0;

    final paymentTotals = <String, int>{};
    final topSkuMap = <String, ({String name, int qty, int rev})>{};
    for (final tx in completed) {
      for (final p in tx.payments) {
        final net = p.methodType == 'cash' ? (p.amount - tx.changeAmount).clamp(0, 1 << 30) : p.amount;
        paymentTotals[p.methodName] = (paymentTotals[p.methodName] ?? 0) + net;
      }
      for (final item in tx.items) {
        final key = item.variantName != null ? '${item.name} (${item.variantName})' : item.name;
        final prev = topSkuMap[key];
        topSkuMap[key] = (
          name: key,
          qty: (prev?.qty ?? 0) + item.qty,
          rev: (prev?.rev ?? 0) + item.lineTotal,
        );
      }
    }
    final topSkus = topSkuMap.values.toList()..sort((a, b) => b.qty.compareTo(a.qty));

    // Active shift expected cash
    int shiftCashSales = 0;
    if (openShift != null) {
      for (final tx in txs.where((t) =>
          t.status == 'completed' &&
          (t.shiftId == openShift.id || t.createdAt >= openShift.openedAt))) {
        for (final p in tx.payments) {
          if (p.methodType == 'cash') {
            shiftCashSales += (p.amount - tx.changeAmount).clamp(0, 1 << 30);
          }
        }
      }
    }
    final expectedCash = (openShift?.openingCash ?? 0) + shiftCashSales;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // SHIFT CARD
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Shift Kasir',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    Chip(
                      label: Text(
                        openShift != null ? 'Aktif: ${openShift.cashierName}' : 'Shift Tutup',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      backgroundColor:
                          openShift != null ? const Color(0xFFD1FAE5) : Colors.amber.shade100,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (openShift == null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _cashierCtrl,
                          decoration: const InputDecoration(labelText: 'Nama Kasir'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _openCashCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Modal Awal (Rp)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                    onPressed: () async {
                      await AppDatabase.instance.openShift(
                        ShiftRecord(
                          id: genId('shf'),
                          cashierName:
                              _cashierCtrl.text.trim().isEmpty ? 'Kasir' : _cashierCtrl.text.trim(),
                          openedAt: DateTime.now().millisecondsSinceEpoch,
                          openingCash: int.tryParse(_openCashCtrl.text.trim()) ?? 0,
                        ),
                      );
                      invalidateDb(ref);
                      _snack('Shift dibuka!', color: const Color(0xFF059669));
                    },
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Buka Shift'),
                  ),
                ] else ...[
                  Text(
                    'Modal Awal: ${formatRupiah(openShift.openingCash, symbol: sym)} • '
                    'Penjualan Tunai: ${formatRupiah(shiftCashSales, symbol: sym)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Kas Seharusnya di Laci: ${formatRupiah(expectedCash, symbol: sym)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: Color(0xFF047857), fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _actualCashCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Kas Fisik Dihitung',
                            hintText: '$expectedCash',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _shiftNoteCtrl,
                          decoration: const InputDecoration(labelText: 'Catatan'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
                    onPressed: () async {
                      final actual = int.tryParse(_actualCashCtrl.text.trim()) ?? expectedCash;
                      await AppDatabase.instance.closeShift(
                        shiftId: openShift.id,
                        expectedCash: expectedCash,
                        actualCash: actual,
                        note: _shiftNoteCtrl.text.trim().isEmpty ? null : _shiftNoteCtrl.text.trim(),
                      );
                      _actualCashCtrl.clear();
                      _shiftNoteCtrl.clear();
                      invalidateDb(ref);
                      final diff = actual - expectedCash;
                      _snack(
                        'Shift ditutup. Selisih: ${diff >= 0 ? '+' : ''}${formatRupiah(diff, symbol: sym)}',
                      );
                    },
                    icon: const Icon(Icons.lock),
                    label: const Text('Tutup Shift'),
                  ),
                ],
                if (shifts.where((s) => s.status == 'closed').isNotEmpty) ...[
                  const Divider(height: 20),
                  const Text('Riwayat Shift Terakhir',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ...shifts.where((s) => s.status == 'closed').take(3).map((s) => Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${s.cashierName} • Seharusnya ${formatRupiah(s.expectedCash ?? 0, symbol: sym)} • '
                          'Dihitung ${formatRupiah(s.actualCash ?? 0, symbol: sym)} • '
                          'Selisih ${formatRupiah(s.variance ?? 0, symbol: sym)}',
                          style: const TextStyle(fontSize: 11, color: Colors.black54),
                        ),
                      )),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // PERIOD FILTER + EXPORT CSV
        Row(
          children: [
            Expanded(
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'day', label: Text('Hari Ini')),
                  ButtonSegment(value: 'week', label: Text('7H')),
                  ButtonSegment(value: 'month', label: Text('30H')),
                  ButtonSegment(value: 'all', label: Text('Semua')),
                ],
                selected: {_period},
                onSelectionChanged: (v) => setState(() => _period = v.first),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Ekspor Laporan',
              icon: const Icon(Icons.download),
              onPressed: () async {
                try {
                  await _backupService.shareSalesCsv(periodTxs);
                } catch (e) {
                  _snack(e.toString(), color: Colors.red.shade700);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 12),

        // KPI GRID
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          childAspectRatio: 2.1,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          children: [
            _KpiTile('Omzet', formatRupiah(revenue, symbol: sym), const Color(0xFF0F172A)),
            _KpiTile(
              'Laba Kotor (${marginPct.toStringAsFixed(1)}%)',
              formatRupiah(profit, symbol: sym),
              const Color(0xFF047857),
            ),
            _KpiTile('Transaksi', '${completed.length}', Colors.indigo),
            _KpiTile(
              'Rata-rata Struk',
              formatRupiah(completed.isEmpty ? 0 : (revenue ~/ completed.length), symbol: sym),
              Colors.amber.shade900,
            ),
          ],
        ),
        const SizedBox(height: 12),

        // PAYMENT BREAKDOWN
        if (paymentTotals.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Rincian Metode Pembayaran',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 8),
                  ...paymentTotals.entries.map((e) {
                    final ratio = revenue > 0 ? (e.value / revenue).clamp(0.0, 1.0) : 0.0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(e.key, style: const TextStyle(fontSize: 12)),
                              Text(formatRupiah(e.value, symbol: sym),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: ratio,
                            color: const Color(0xFF059669),
                            backgroundColor: Colors.grey.shade200,
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

        // TOP SKU
        if (topSkus.isNotEmpty) ...[
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Produk Terlaris',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 8),
                  ...topSkus.take(6).map((item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                                child: Text(item.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13))),
                            Text(
                              '${item.qty}x • ${formatRupiah(item.rev, symbol: sym)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: Color(0xFF047857)),
                            ),
                          ],
                        ),
                      )),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 12),
        Text('Riwayat Transaksi (${periodTxs.length})',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        ...periodTxs.map((tx) {
          final dt = DateTime.fromMillisecondsSinceEpoch(tx.createdAt);
          final isVoid = tx.status == 'void';
          return Card(
            color: isVoid ? Colors.red.shade50 : null,
            child: ListTile(
              title: Text(
                '${tx.invoiceNo} • ${formatRupiah(tx.total, symbol: sym)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  decoration: isVoid ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text(
                '${dt.day}/${dt.month} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} • '
                '${tx.payments.map((p) => p.methodName).join(' + ')}',
                style: const TextStyle(fontSize: 12),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.print, size: 20),
                    tooltip: 'Cetak Ulang',
                    onPressed: () async {
                      try {
                        await PrinterService.printThermalReceipt(tx, settings);
                        _snack('Struk dicetak ulang!', color: const Color(0xFF059669));
                      } catch (e) {
                        _snack(e.toString(), color: Colors.red.shade700);
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.chat, size: 20, color: Color(0xFF059669)),
                    tooltip: 'Kirim WA',
                    onPressed: () async {
                      final txt = formatWhatsAppReceipt(tx, settings);
                      await launchUrl(
                        buildWhatsAppUri(txt, phone: tx.customerPhone),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                  if (!isVoid)
                    IconButton(
                      icon: const Icon(Icons.cancel_outlined, size: 20, color: Colors.red),
                      tooltip: 'Batalkan Transaksi',
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('Batalkan ${tx.invoiceNo}?'),
                            content: const Text(
                                'Transaksi akan dibatalkan dan stok barang akan dikembalikan otomatis.'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Batal')),
                              FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Batalkan & Kembalikan Stok')),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await AppDatabase.instance.voidTransaction(tx, restoreStock: true);
                          invalidateDb(ref);
                          _snack('${tx.invoiceNo} dibatalkan & stok dikembalikan.');
                        }
                      },
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _KpiTile(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
