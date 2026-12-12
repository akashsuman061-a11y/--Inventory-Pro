import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class OnlineProductResult {
  final String barcode;
  final String? name;
  final String? brand;
  final String? category;
  final String? description;
  final String? manufacturer;
  final String? packaging;
  final String? weightSize;
  final String? unit;
  final String? imageUrl;
  final String source;

  const OnlineProductResult({
    required this.barcode,
    this.name,
    this.brand,
    this.category,
    this.description,
    this.manufacturer,
    this.packaging,
    this.weightSize,
    this.unit,
    this.imageUrl,
    required this.source,
  });

  bool get isValid => name != null && name!.trim().isNotEmpty;
}

class BarcodeLookupService {
  static const Duration _timeout = Duration(seconds: 8);
  static const Map<String, String> _headers = {
    'User-Agent': 'InventoryPro/2.0 (Enterprise Retail Suite)',
    'Accept': 'application/json',
  };

  // Optional Go-UPC API key (can be injected via secure environment or settings)
  static String? _goUpcApiKey;

  static void setGoUpcApiKey(String key) {
    _goUpcApiKey = key.trim().isNotEmpty ? key.trim() : null;
  }

  /// Universal Multi-API Lookup following priority:
  /// 1. Go-UPC API
  /// 2. UPCitemdb API
  /// 3. Open Products Facts API
  /// 4. Open Food Facts API
  static Future<OnlineProductResult?> lookupBarcode(String rawBarcode) async {
    final code = rawBarcode.trim();
    if (code.isEmpty) return null;

    debugPrint('[BarcodeLookupService] Starting multi-API lookup for barcode: $code');

    // 1. Go-UPC API (if API key is provided)
    if (_goUpcApiKey != null && _goUpcApiKey!.isNotEmpty) {
      final goUpcResult = await _lookupGoUpc(code);
      if (goUpcResult != null && goUpcResult.isValid) {
        debugPrint('[BarcodeLookupService] Successfully found via Go-UPC');
        return goUpcResult;
      }
    }

    // 2. UPCitemdb API (General retail, electronics, cosmetics, etc.)
    final upcResult = await _lookupUpcItemDb(code);
    if (upcResult != null && upcResult.isValid) {
      debugPrint('[BarcodeLookupService] Successfully found via UPCitemdb');
      return upcResult;
    }

    // 3. Open Products Facts API (General consumer goods, hardware, apparel, etc.)
    final opfResult = await _lookupOpenProductsFacts(code);
    if (opfResult != null && opfResult.isValid) {
      debugPrint('[BarcodeLookupService] Successfully found via Open Products Facts');
      return opfResult;
    }

    // 4. Open Food Facts API (Food, beverages, grocery, etc.)
    final offResult = await _lookupOpenFoodFacts(code);
    if (offResult != null && offResult.isValid) {
      debugPrint('[BarcodeLookupService] Successfully found via Open Food Facts');
      return offResult;
    }

    debugPrint('[BarcodeLookupService] No online provider found product for barcode: $code');
    return null;
  }

  // ── 1. Go-UPC API ──
  static Future<OnlineProductResult?> _lookupGoUpc(String code) async {
    try {
      final uri = Uri.parse('https://go-upc.com/api/v1/code/$code');
      final response = await http.get(uri, headers: {
        ..._headers,
        'Authorization': 'Bearer $_goUpcApiKey',
      }).timeout(_timeout);

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final product = data['product'];
      if (product is! Map<String, dynamic>) return null;

      final name = _firstNonEmpty([product['title'], product['name']]);
      if (name == null) return null;

      return OnlineProductResult(
        barcode: code,
        name: name,
        brand: _firstNonEmpty([product['brand']]),
        category: _firstNonEmpty([product['category']]),
        description: _firstNonEmpty([product['description']]),
        manufacturer: _firstNonEmpty([product['manufacturer']]),
        packaging: _firstNonEmpty([product['packaging']]),
        weightSize: _firstNonEmpty([product['size'], product['weight']]),
        unit: inferUnitFromText(name, product['size']?.toString(), product['description']?.toString()),
        imageUrl: _firstNonEmpty([product['imageUrl'], product['image']]),
        source: 'Go-UPC',
      );
    } catch (e) {
      debugPrint('[BarcodeLookupService] Go-UPC error: $e');
      return null;
    }
  }

  // ── 2. UPCitemdb API ──
  static Future<OnlineProductResult?> _lookupUpcItemDb(String code) async {
    try {
      final uri = Uri.parse('https://api.upcitemdb.com/prod/trial/lookup?upc=$code');
      final response = await http.get(uri, headers: _headers).timeout(_timeout);
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final items = data['items'];
      if (items is! List || items.isEmpty || items.first is! Map<String, dynamic>) {
        return null;
      }

      final item = items.first as Map<String, dynamic>;
      final name = _firstNonEmpty([item['title']]);
      if (name == null) return null;

      final images = item['images'];
      final imageUrl = (images is List && images.isNotEmpty) ? images.first?.toString() : null;

      return OnlineProductResult(
        barcode: code,
        name: name,
        brand: _firstNonEmpty([item['brand']]),
        category: _firstNonEmpty([item['category']])?.split('>').last.trim(),
        description: _firstNonEmpty([item['description']]),
        manufacturer: _firstNonEmpty([item['publisher'], item['brand']]),
        weightSize: _firstNonEmpty([item['size'], item['weight']]),
        unit: inferUnitFromText(name, item['size']?.toString(), item['description']?.toString()),
        imageUrl: imageUrl,
        source: 'UPCitemdb',
      );
    } catch (e) {
      debugPrint('[BarcodeLookupService] UPCitemdb error: $e');
      return null;
    }
  }

  // ── 3. Open Products Facts API ──
  static Future<OnlineProductResult?> _lookupOpenProductsFacts(String code) async {
    try {
      final uri = Uri.parse('https://world.openproductsfacts.org/api/v2/product/$code.json');
      final response = await http.get(uri, headers: _headers).timeout(_timeout);
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['status'] != 1 || data['product'] is! Map<String, dynamic>) {
        return null;
      }

      final product = data['product'] as Map<String, dynamic>;
      final name = _firstNonEmpty([product['product_name'], product['product_name_en']]);
      if (name == null) return null;

      return OnlineProductResult(
        barcode: code,
        name: name,
        brand: _firstNonEmpty([product['brands']]),
        category: _firstNonEmpty([product['categories']])?.split(',').first.trim(),
        description: _firstNonEmpty([product['generic_name']]),
        manufacturer: _firstNonEmpty([product['manufacturing_places'], product['brands']]),
        packaging: _firstNonEmpty([product['packaging']]),
        weightSize: _firstNonEmpty([product['quantity']]),
        unit: inferUnitFromText(name, product['quantity']?.toString(), product['generic_name']?.toString()),
        imageUrl: _firstNonEmpty([product['image_front_url'], product['image_url']]),
        source: 'Open Products Facts',
      );
    } catch (e) {
      debugPrint('[BarcodeLookupService] OpenProductsFacts error: $e');
      return null;
    }
  }

  // ── 4. Open Food Facts API ──
  static Future<OnlineProductResult?> _lookupOpenFoodFacts(String code) async {
    try {
      final uri = Uri.parse('https://world.openfoodfacts.org/api/v2/product/$code.json');
      final response = await http.get(uri, headers: _headers).timeout(_timeout);
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['status'] != 1 || data['product'] is! Map<String, dynamic>) {
        return null;
      }

      final product = data['product'] as Map<String, dynamic>;
      final name = _firstNonEmpty([product['product_name'], product['product_name_en'], product['generic_name']]);
      if (name == null) return null;

      return OnlineProductResult(
        barcode: code,
        name: name,
        brand: _firstNonEmpty([product['brands']]),
        category: _firstNonEmpty([product['categories']])?.split(',').first.trim(),
        description: _firstNonEmpty([product['generic_name'], product['ingredients_text']]),
        manufacturer: _firstNonEmpty([product['manufacturing_places'], product['brands']]),
        packaging: _firstNonEmpty([product['packaging']]),
        weightSize: _firstNonEmpty([product['quantity']]),
        unit: inferUnitFromText(name, product['quantity']?.toString(), product['generic_name']?.toString()),
        imageUrl: _firstNonEmpty([product['image_front_url'], product['image_url']]),
        source: 'Open Food Facts',
      );
    } catch (e) {
      debugPrint('[BarcodeLookupService] OpenFoodFacts error: $e');
      return null;
    }
  }

  static String? _firstNonEmpty(List<dynamic> values) {
    for (final v in values) {
      if (v != null && v.toString().trim().isNotEmpty) {
        return v.toString().trim();
      }
    }
    return null;
  }

  /// Smart unit detection from product name, quantity string, or description.
  static String inferUnitFromText(String? name, String? quantity, String? description) {
    final combined = '${name ?? ""} ${quantity ?? ""} ${description ?? ""}'.toLowerCase();
    if (combined.trim().isEmpty) return 'pcs';

    if (RegExp(r'\b\d+(\.\d+)?\s*(kg|kilo|kilogram|k\.g)\b').hasMatch(combined)) {
      return 'kg';
    }
    if (RegExp(r'\b\d+(\.\d+)?\s*(l|ltr|liter|litre|l\.)\b').hasMatch(combined)) {
      return 'L';
    }
    if (RegExp(r'\b\d+(\.\d+)?\s*(ml|m\.l|milliliter)\b').hasMatch(combined)) {
      return 'ml';
    }
    if (RegExp(r'\b\d+(\.\d+)?\s*(g|gm|gram|grams)\b').hasMatch(combined)) {
      return 'g';
    }
    if (RegExp(r'\b(pkt|pack|packet|pouch|pouches|pkts)\b').hasMatch(combined)) {
      return 'pkt';
    }
    if (RegExp(r'\b(box|carton|ctn|boxes)\b').hasMatch(combined)) {
      return 'box';
    }
    if (RegExp(r'\b(btl|bottle|bottles)\b').hasMatch(combined)) {
      return 'btl';
    }
    if (RegExp(r'\b(doz|dozen)\b').hasMatch(combined)) {
      return 'doz';
    }
    if (RegExp(r'\b\d+(\.\d+)?\s*(m|mtr|meter|metre)\b').hasMatch(combined)) {
      return 'm';
    }
    if (RegExp(r'\b(pair|pairs)\b').hasMatch(combined)) {
      return 'pair';
    }

    return 'pcs';
  }
}
