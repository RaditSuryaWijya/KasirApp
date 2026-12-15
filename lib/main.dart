import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/db/app_database.dart';
import 'core/models/models.dart';
import 'core/providers/app_providers.dart';
import 'features/catalog/catalog_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/pos/pos_screen.dart';
import 'features/reports/reports_screen.dart';
import 'features/settings/settings_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: KasirRetailApp()));
}

class KasirRetailApp extends StatelessWidget {
  const KasirRetailApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KasirRetail POS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF059669),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
        ),
      ),
      home: const PosShell(),
    );
  }
}

class PosShell extends ConsumerStatefulWidget {
  const PosShell({super.key});

  @override
  ConsumerState<PosShell> createState() => _PosShellState();
}

class _PosShellState extends ConsumerState<PosShell> {
  int _tabIndex = 0;
  bool _onboardingPrompted = false;

  static const _screens = <Widget>[
    PosScreen(),
    CatalogScreen(),
    InventoryScreen(),
    ReportsScreen(),
    SettingsScreen(),
  ];

  static const _destinations = <({String label, IconData icon})>[
    (label: 'Kasir', icon: Icons.point_of_sale),
    (label: 'Katalog', icon: Icons.inventory_2_outlined),
    (label: 'Stok', icon: Icons.warehouse_outlined),
    (label: 'Laporan', icon: Icons.bar_chart),
    (label: 'Setelan', icon: Icons.settings_outlined),
  ];

  void _maybeShowOnboarding(StoreSettings settings) {
    if (_onboardingPrompted || settings.onboardingCompleted) return;
    _onboardingPrompted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final storeCtrl = TextEditingController();
      var loadDemo = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            title: const Text('Selamat Datang di KasirRetail'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Aplikasi POS Retail 100% Offline-First. Semua data tersimpan lokal di perangkat & bisa di-backup ke Google Drive.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: storeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Toko Anda (opsional)',
                    hintText: 'Contoh: Toko Berkah Jaya',
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: loadDemo,
                  onChanged: (v) => setS(() => loadDemo = v ?? true),
                  title: const Text('Muat Produk Demo Retail', style: TextStyle(fontSize: 13)),
                  subtitle: const Text('Sepatu, kaos varian ukuran/warna & aksesoris'),
                ),
              ],
            ),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                onPressed: () async {
                  if (loadDemo) {
                    await AppDatabase.instance.seedRetailDemo();
                    if (storeCtrl.text.trim().isNotEmpty) {
                      final cur = await AppDatabase.instance.getSettings();
                      await AppDatabase.instance.saveSettings(
                        cur.copyWith(storeName: storeCtrl.text.trim(), onboardingCompleted: true),
                      );
                    }
                  } else {
                    await AppDatabase.instance.saveSettings(
                      settings.copyWith(
                        onboardingCompleted: true,
                        storeName: storeCtrl.text.trim().isEmpty
                            ? settings.storeName
                            : storeCtrl.text.trim(),
                      ),
                    );
                  }
                  invalidateDb(ref);
                  Navigator.pop(ctx);
                },
                child: const Text('Mulai Sekarang'),
              ),
            ],
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsProvider);
    final openShift = ref.watch(openShiftProvider).valueOrNull;
    final settings = settingsAsync.valueOrNull ?? const StoreSettings();

    if (settingsAsync.hasValue) {
      _maybeShowOnboarding(settings);
    }

    final isTablet = MediaQuery.of(context).size.width >= 840;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(settings.storeName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const Text('KasirRetail • Offline-First', style: TextStyle(fontSize: 11, color: Colors.white60)),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ActionChip(
              avatar: Icon(
                openShift != null ? Icons.lock_open : Icons.lock_outline,
                size: 16,
                color: openShift != null ? const Color(0xFF34D399) : Colors.amber,
              ),
              label: Text(
                openShift != null ? openShift.cashierName : 'Shift Tutup',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              backgroundColor: const Color(0xFF1E293B),
              side: BorderSide.none,
              onPressed: () => setState(() => _tabIndex = 3),
            ),
          ),
        ],
      ),
      body: isTablet
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (i) => setState(() => _tabIndex = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: _destinations
                      .map((d) => NavigationRailDestination(
                            icon: Icon(d.icon),
                            label: Text(d.label),
                          ))
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _screens[_tabIndex]),
              ],
            )
          : _screens[_tabIndex],
      bottomNavigationBar: isTablet
          ? null
          : NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: (i) => setState(() => _tabIndex = i),
              destinations: _destinations
                  .map((d) => NavigationDestination(icon: Icon(d.icon), label: d.label))
                  .toList(),
            ),
    );
  }
}
