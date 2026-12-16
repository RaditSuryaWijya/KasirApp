import 'dart:convert';
import 'package:http/http.dart' as http;

/// Looks up a product name from free public barcode databases without API keys.
/// Queries Open Food/Beauty/Products Facts in parallel, then falls back to UPCitemdb.
class BarcodeLookupService {
  static const _timeout = Duration(seconds: 3);
  static const _openFactsHosts = [
    'world.openfoodfacts.org',
    'world.openbeautyfacts.org',
    'world.openproductsfacts.org',
  ];

  // ponytail: in-memory session cache avoids repeat network hits; no disk cache needed.
  static final Map<String, String?> _cache = {};

  static Future<String?> lookup(String rawCode) async {
    final code = rawCode.trim();
    if (code.length < 6) return null;
    if (_cache.containsKey(code)) return _cache[code];

    final results = await Future.wait(
      _openFactsHosts.map((host) => _queryOpenFacts(host, code)),
    );
    String? found;
    for (final r in results) {
      if (r != null && r.isNotEmpty) {
        found = r;
        break;
      }
    }

    found ??= await _queryUpcItemDb(code);
    _cache[code] = found;
    return found;
  }

  static Future<String?> _queryOpenFacts(String host, String code) async {
    try {
      final uri = Uri.https(host, '/api/v2/product/$code.json', {
        'fields': 'product_name,product_name_id,brands,quantity',
      });
      final res = await http
          .get(uri, headers: const {'User-Agent': 'KasirRetail/1.0 (Android)'})
          .timeout(_timeout);
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body);
      if (data is! Map<String, dynamic> || data['status'] != 1) return null;
      final prod = data['product'];
      if (prod is! Map<String, dynamic>) return null;

      final nameId = (prod['product_name_id'] as String?)?.trim() ?? '';
      final nameDefault = (prod['product_name'] as String?)?.trim() ?? '';
      var base = nameId.isNotEmpty ? nameId : nameDefault;
      if (base.isEmpty) return null;

      final rawBrands = (prod['brands'] as String?)?.trim() ?? '';
      final brand = rawBrands.split(',').first.trim();
      final qty = (prod['quantity'] as String?)?.trim() ?? '';

      if (brand.isNotEmpty && !base.toLowerCase().contains(brand.toLowerCase())) {
        base = '$brand $base';
      }
      if (qty.isNotEmpty && !base.toLowerCase().contains(qty.toLowerCase())) {
        base = '$base $qty';
      }
      return base.trim();
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _queryUpcItemDb(String code) async {
    try {
      final uri = Uri.https('api.upcitemdb.com', '/prod/trial/lookup', {'upc': code});
      final res = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body);
      if (data is! Map<String, dynamic>) return null;
      final items = data['items'];
      if (items is! List || items.isEmpty) return null;
      final first = items.first;
      if (first is! Map<String, dynamic>) return null;

      final title = (first['title'] as String?)?.trim() ?? '';
      return title.isEmpty ? null : title;
    } catch (_) {
      return null;
    }
  }
}
