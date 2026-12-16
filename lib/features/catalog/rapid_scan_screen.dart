import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/db/app_database.dart';
import '../../core/engine/pos_calculator.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/barcode_lookup_service.dart';
import '../pos/barcode_scanner_widget.dart';

class RapidScanScreen extends ConsumerStatefulWidget {
  const RapidScanScreen({super.key});

  @override
  ConsumerState<RapidScanScreen> createState() => _RapidScanScreenState();
}

class _RapidScanScreenState extends ConsumerState<RapidScanScreen> {
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _stockCtrl = TextEditingController(text: '10');
  final _restockCtrl = TextEditingController(text: '10');

  String? _activeBarcode;
  String? _selectedCatId;
  bool _lookingUp = false;
  bool _autoFilled = false;
  String? _errorText;

  Product? _existingProduct;
  ProductVariant? _existingVariant;

  final List<({String name, String barcode, int price, int stock})> _sessionAdded = [];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _costCtrl.dispose();
    _stockCtrl.dispose();
    _restockCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: color ?? const Color(0xFF0F172A),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _resetForNextScan() {
    setState(() {
      _activeBarcode = null;
      _existingProduct = null;
      _existingVariant = null;
      _lookingUp = false;
      _autoFilled = false;
      _errorText = null;
      _nameCtrl.clear();
      _priceCtrl.clear();
      _costCtrl.clear();
      _stockCtrl.text = '10';
      _restockCtrl.text = '10';
    });
  }

  void _onBarcodeDetected(
    String rawCode,
    List<Product> products,
    List<ProductVariant> variants,
  ) {
    final code = rawCode.trim();
    if (code.isEmpty || _activeBarcode != null) return;
    final lower = code.toLowerCase();

    // Check if barcode already exists on a variant
    Product? foundProduct;
    ProductVariant? foundVariant;
    for (final v in variants) {
      if ((v.barcode ?? '').toLowerCase() == lower || v.sku.toLowerCase() == lower) {
        final parent = products.where((p) => p.id == v.productId).firstOrNull;
        if (parent != null) {
          foundProduct = parent;
          foundVariant = v;
          break;
        }
      }
    }

    // Check if barcode already exists on a single product
    if (foundProduct == null) {
      for (final p in products) {
        if ((p.barcode ?? '').toLowerCase() == lower || p.sku.toLowerCase() == lower) {
          foundProduct = p;
          break;
        }
      }
    }

    if (foundProduct != null) {
      setState(() {
        _activeBarcode = code;
        _existingProduct = foundProduct;
        _existingVariant = foundVariant;
        _lookingUp = false;
        _autoFilled = false;
        _errorText = null;
        _restockCtrl.text = '10';
      });
      return;
    }

    setState(() {
      _activeBarcode = code;
      _existingProduct = null;
      _existingVariant = null;
      _lookingUp = true;
      _autoFilled = false;
      _errorText = null;
      _nameCtrl.clear();
      _priceCtrl.clear();
      _costCtrl.clear();
      _stockCtrl.text = '10';
    });

    BarcodeLookupService.lookup(code).then((found) {
      if (!mounted || _activeBarcode != code) return;
      setState(() {
        _lookingUp = false;
        if (found != null && found.isNotEmpty && _nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = found;
          _autoFilled = true;
        }
      });
    });
  }

  Future<void> _saveNewProduct(List<Category> categories, int nextSeq) async {
    final barcode = _activeBarcode;
    if (barcode == null) return;

    final name = _nameCtrl.text.trim();
    final price = int.tryParse(_priceCtrl.text.trim()) ?? 0;
    final cost = int.tryParse(_costCtrl.text.trim()) ?? 0;
    final stock = (int.tryParse(_stockCtrl.text.trim()) ?? 10).clamp(0, 1 << 20);

    if (name.isEmpty || price <= 0) {
      setState(() => _errorText = 'Isi nama produk dan harga jual terlebih dahulu.');
      return;
    }

    final catId = _selectedCatId != null && categories.any((c) => c.id == _selectedCatId)
        ? _selectedCatId!
        : (categories.isNotEmpty ? categories.first.id : 'uncategorized');

    final now = DateTime.now().millisecondsSinceEpoch;
    final prod = Product(
      id: genId('prd'),
      categoryId: catId,
      name: name,
      sku: generateSku('PRD', nextSeq),
      barcode: barcode,
      basePrice: price,
      costPrice: cost,
      stockQty: stock,
      createdAt: now,
      updatedAt: now,
    );

    await AppDatabase.instance.saveProductWithVariants(prod, const []);
    invalidateDb(ref);

    _sessionAdded.insert(0, (name: name, barcode: barcode, price: price, stock: stock));
    _snack('"$name" tersimpan ke katalog.', color: const Color(0xFF059669));
    _resetForNextScan();
  }

  Future<void> _restockExisting() async {
    final prod = _existingProduct;
    if (prod == null) return;
    final variant = _existingVariant;
    final addQty = int.tryParse(_restockCtrl.text.trim()) ?? 0;
    if (addQty <= 0) {
      setState(() => _errorText = 'Masukkan jumlah stok masuk lebih dari 0.');
      return;
    }

    final currentStock = variant?.stockQty ?? prod.stockQty;
    await AppDatabase.instance.adjustStock(
      productId: prod.id,
      variantId: variant?.id,
      productName: prod.name,
      variantName: variant?.name,
      type: 'restock',
      newStockQty: currentStock + addQty,
      note: 'Scan massal',
    );
    invalidateDb(ref);
    final label = variant != null ? '${prod.name} (${variant.name})' : prod.name;
    _snack('Stok "$label" ditambah +$addQty.', color: const Color(0xFF059669));
    _resetForNextScan();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const StoreSettings();
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final products = ref.watch(productsProvider).valueOrNull ?? const [];
    final variants = ref.watch(variantsProvider).valueOrNull ?? const [];
    final sym = settings.currencySymbol;

    final effectiveCatId = _selectedCatId != null && categories.any((c) => c.id == _selectedCatId)
        ? _selectedCatId!
        : (categories.isNotEmpty ? categories.first.id : null);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text(
          'Input Cepat dengan Scan',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_sessionAdded.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                label: Text(
                  '${_sessionAdded.length} tersimpan',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                backgroundColor: const Color(0xFFD1FAE5),
                side: BorderSide.none,
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: BarcodeScannerPanel(
              docked: true,
              paused: _activeBarcode != null,
              hintText: _activeBarcode != null
                  ? 'Scanner dijeda — lengkapi data di bawah'
                  : 'Silakan scan barcode produk berikutnya',
              onClose: () => Navigator.of(context).pop(),
              onCodeDetected: (code) => _onBarcodeDetected(code, products, variants),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_activeBarcode == null) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Icon(Icons.qr_code_scanner, size: 36, color: Colors.grey.shade500),
                            const SizedBox(height: 8),
                            const Text(
                              'Arahkan kamera ke barcode produk',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Setiap barcode yang terbaca bisa langsung diisi harga & stok lalu lanjut ke produk berikutnya.',
                              style: TextStyle(fontSize: 12, color: Colors.black54),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_sessionAdded.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Baru Disimpan (${_sessionAdded.length})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 6),
                      ..._sessionAdded.map((item) => Card(
                            margin: const EdgeInsets.only(bottom: 6),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.check_circle, color: Color(0xFF059669)),
                              title: Text(
                                item.name,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              subtitle: Text(
                                '${item.barcode} • Stok ${item.stock}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Text(
                                formatRupiah(item.price, symbol: sym),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF047857),
                                ),
                              ),
                            ),
                          )),
                    ],
                  ] else if (_existingProduct != null) ...[
                    Card(
                      color: Colors.amber.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.info_outline, color: Colors.amber.shade900),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Produk Sudah Terdaftar',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ),
                                Text(
                                  _activeBarcode!,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _existingVariant != null
                                  ? '${_existingProduct!.name} (${_existingVariant!.name})'
                                  : _existingProduct!.name,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              'Harga: ${formatRupiah(_existingVariant?.sellingPrice ?? _existingProduct!.basePrice, symbol: sym)} • '
                              'Stok saat ini: ${_existingVariant?.stockQty ?? _existingProduct!.stockQty}',
                              style: const TextStyle(fontSize: 12, color: Colors.black87),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _restockCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Jumlah Tambah Stok (+)'),
                            ),
                            if (_errorText != null) ...[
                              const SizedBox(height: 6),
                              Text(_errorText!,
                                  style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                OutlinedButton(
                                  onPressed: _resetForNextScan,
                                  child: const Text('Scan Lain'),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(44),
                                      backgroundColor: const Color(0xFF059669),
                                    ),
                                    onPressed: _restockExisting,
                                    icon: const Icon(Icons.add),
                                    label: const Text('Tambah Stok & Lanjut'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Produk Baru',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _activeBarcode!,
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (_lookingUp)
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
                            else if (_autoFilled)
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
                            const SizedBox(height: 10),
                            TextField(
                              controller: _nameCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(labelText: 'Nama Produk *'),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _priceCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(labelText: 'Harga Jual (Rp) *'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _costCtrl,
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
                                    controller: _stockCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(labelText: 'Stok Awal'),
                                  ),
                                ),
                                if (categories.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: DropdownButtonFormField<String>(
                                      value: effectiveCatId,
                                      decoration: const InputDecoration(labelText: 'Kategori'),
                                      items: categories
                                          .map((c) => DropdownMenuItem(
                                                value: c.id,
                                                child: Text(c.name, overflow: TextOverflow.ellipsis),
                                              ))
                                          .toList(),
                                      onChanged: (v) => setState(() => _selectedCatId = v),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (_errorText != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _errorText!,
                                style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                OutlinedButton(
                                  onPressed: _resetForNextScan,
                                  child: const Text('Lewati'),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(46),
                                      backgroundColor: const Color(0xFF059669),
                                    ),
                                    onPressed: () => _saveNewProduct(categories, products.length + 1),
                                    icon: const Icon(Icons.check),
                                    label: const Text('Simpan & Scan Berikutnya'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
