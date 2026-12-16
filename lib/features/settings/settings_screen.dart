import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/db/app_database.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/gdrive_backup_service.dart';
import '../../core/services/printer_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _backupService = GDriveBackupService();
  List<DriveBackupItem> _driveBackups = const [];
  bool _busy = false;

  void _snack(String msg, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg.replaceFirst('Exception: ', '')),
        backgroundColor: color ?? const Color(0xFF0F172A),
      ),
    );
  }

  String _formatDateTime(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(dt.day)}/${pad(dt.month)}/${dt.year} ${pad(dt.hour)}:${pad(dt.minute)}';
  }

  Future<void> _pickBluetoothPrinter(StoreSettings current) async {
    try {
      final devices = await PrinterService.getPairedPrinters();
      if (!mounted) return;
      if (devices.isEmpty) {
        _snack('Belum ada printer Bluetooth terhubung. Sambungkan printer di pengaturan Bluetooth HP terlebih dahulu.');
        return;
      }
      showModalBottomSheet<void>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Pilih Printer Bluetooth',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...devices.map((d) => ListTile(
                    leading: const Icon(Icons.print),
                    title: Text(d.name),
                    subtitle: Text(d.macAdress),
                    onTap: () async {
                      await AppDatabase.instance.saveSettings(
                        current.copyWith(printerMac: d.macAdress, printerName: d.name),
                      );
                      invalidateDb(ref);
                      Navigator.pop(ctx);
                      _snack('Printer dipilih: ${d.name}', color: const Color(0xFF059669));
                    },
                  )),
            ],
          ),
        ),
      );
    } catch (e) {
      _snack(e.toString(), color: Colors.red.shade700);
    }
  }

  Future<void> _editStoreProfile(StoreSettings s) async {
    final nameCtrl = TextEditingController(text: s.storeName);
    final addrCtrl = TextEditingController(text: s.storeAddress);
    final phoneCtrl = TextEditingController(text: s.storePhone);
    final footerCtrl = TextEditingController(text: s.receiptFooter);
    final taxRateCtrl = TextEditingController(text: s.taxRate.toString());
    var taxMode = s.taxMode;
    var width = s.receiptWidth;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Profil Toko & Pajak'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama Toko')),
                const SizedBox(height: 8),
                TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Alamat')),
                const SizedBox(height: 8),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Telepon / WA')),
                const SizedBox(height: 8),
                TextField(controller: footerCtrl, decoration: const InputDecoration(labelText: 'Catatan Bawah Struk')),
                const SizedBox(height: 8),
                TextField(
                  controller: taxRateCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tarif PPN (%)'),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'exclusive', label: Text('Di Luar Harga')),
                    ButtonSegment(value: 'inclusive', label: Text('Termasuk Harga')),
                  ],
                  selected: {taxMode},
                  onSelectionChanged: (v) => setS(() => taxMode = v.first),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: '58mm', label: Text('Kertas 58mm')),
                    ButtonSegment(value: '80mm', label: Text('Kertas 80mm')),
                  ],
                  selected: {width},
                  onSelectionChanged: (v) => setS(() => width = v.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                await AppDatabase.instance.saveSettings(
                  s.copyWith(
                    storeName: nameCtrl.text.trim(),
                    storeAddress: addrCtrl.text.trim(),
                    storePhone: phoneCtrl.text.trim(),
                    receiptFooter: footerCtrl.text.trim(),
                    taxRate: double.tryParse(taxRateCtrl.text.trim()) ?? s.taxRate,
                    taxMode: taxMode,
                    receiptWidth: width,
                  ),
                );
                invalidateDb(ref);
                Navigator.pop(ctx);
                _snack('Pengaturan toko tersimpan.', color: const Color(0xFF059669));
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const StoreSettings();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // STORE PROFILE & TAX
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.store, color: Color(0xFF059669)),
                title: Text(settings.storeName, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${settings.taxName} ${settings.taxRate.toStringAsFixed(0)}% (${settings.taxMode == 'inclusive' ? 'termasuk harga' : 'di luar harga'}) • Kertas ${settings.receiptWidth}',
                ),
                trailing: const Icon(Icons.edit),
                onTap: () => _editStoreProfile(settings),
              ),
              SwitchListTile(
                title: const Text('Izinkan Stok Negatif'),
                subtitle: const Text('Transaksi tetap bisa dilanjutkan meski stok 0'),
                value: settings.allowNegativeStock,
                onChanged: (v) async {
                  await AppDatabase.instance.saveSettings(settings.copyWith(allowNegativeStock: v));
                  invalidateDb(ref);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // BLUETOOTH THERMAL PRINTER
        Card(
          child: ListTile(
            leading: const Icon(Icons.bluetooth, color: Colors.blue),
            title: const Text('Printer Bluetooth'),
            subtitle: Text(
              settings.printerName != null
                  ? '${settings.printerName} (${settings.printerMac})'
                  : 'Belum dipilih — ketuk untuk memilih printer',
            ),
            trailing: FilledButton.tonal(
              onPressed: () => _pickBluetoothPrinter(settings),
              child: const Text('Pilih'),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // DEMO DATA SEEDER
        Card(
          child: ListTile(
            leading: const Icon(Icons.auto_awesome, color: Colors.amber),
            title: const Text('Muat Data Contoh'),
            subtitle: const Text('Isi produk contoh untuk percobaan'),
            trailing: FilledButton.tonal(
              onPressed: () async {
                await AppDatabase.instance.seedRetailDemo();
                invalidateDb(ref);
                _snack('Data contoh berhasil dimuat!', color: const Color(0xFF059669));
              },
              child: const Text('Muat'),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // GOOGLE DRIVE APP DATA FOLDER BACKUP & LOCAL FALLBACK
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.cloud_done, color: Color(0xFF059669)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cadangkan Data',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Simpan cadangan data toko dengan aman di Google Drive atau di perangkat.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                if (settings.lastBackupAt != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Cadangan terakhir: ${_formatDateTime(settings.lastBackupAt!)}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                      onPressed: _busy
                          ? null
                          : () async {
                              setState(() => _busy = true);
                              try {
                                await _backupService.uploadBackup();
                                final list = await _backupService.listBackups();
                                setState(() => _driveBackups = list);
                                invalidateDb(ref);
                                _snack('Cadangan berhasil disimpan ke Google Drive!',
                                    color: const Color(0xFF059669));
                              } catch (e) {
                                _snack(e.toString(), color: Colors.red.shade700);
                              } finally {
                                setState(() => _busy = false);
                              }
                            },
                      icon: const Icon(Icons.cloud_upload),
                      label: Text(_busy ? 'Memproses...' : 'Simpan ke Drive'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              setState(() => _busy = true);
                              try {
                                final list = await _backupService.listBackups();
                                setState(() => _driveBackups = list);
                                _snack('Ditemukan ${list.length} cadangan di Google Drive.');
                              } catch (e) {
                                _snack(e.toString(), color: Colors.red.shade700);
                              } finally {
                                setState(() => _busy = false);
                              }
                            },
                      icon: const Icon(Icons.history),
                      label: const Text('Riwayat Drive'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _backupService.exportLocalJsonBackup();
                      },
                      icon: const Icon(Icons.download),
                      label: const Text('Simpan ke Perangkat'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final ok = await _backupService.importLocalJsonBackup();
                          if (ok) {
                            invalidateDb(ref);
                            _snack('Data berhasil dipulihkan!',
                                color: const Color(0xFF059669));
                          }
                        } catch (e) {
                          _snack(e.toString(), color: Colors.red.shade700);
                        }
                      },
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Pulihkan dari Perangkat'),
                    ),
                  ],
                ),
                if (_driveBackups.isNotEmpty) ...[
                  const Divider(height: 20),
                  ..._driveBackups.map((f) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(f.name,
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                        subtitle: Text('${(f.sizeBytes / 1024).toStringAsFixed(1)} KB • ${f.createdTime}'),
                        trailing: FilledButton.tonal(
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  try {
                                    await _backupService.restoreBackup(f.id);
                                    invalidateDb(ref);
                                    _snack('Data berhasil dipulihkan dari Google Drive!',
                                        color: const Color(0xFF059669));
                                  } catch (e) {
                                    _snack(e.toString(), color: Colors.red.shade700);
                                  } finally {
                                    setState(() => _busy = false);
                                  }
                                },
                          child: const Text('Pulihkan'),
                        ),
                      )),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
