import 'package:flutter/material.dart';
import '../models/discount_model.dart';
import '../models/payment_transaction_model.dart';
import '../models/product_model.dart';
import '../models/sale_model.dart';
import '../services/sale_service.dart';

class CartItem {
  final ProductModel product;
  double quantity;
  double unitPrice;
  double itemDiscount;

  CartItem({
    required this.product,
    required this.quantity,
    required this.unitPrice,
    this.itemDiscount = 0.0,
  });

  double get netUnitPrice => (unitPrice - itemDiscount).clamp(0.0, double.infinity);
  double get subtotal => quantity * netUnitPrice;

  /// GST amount for this line (Exclusive calculation: subtotal * rate / 100)
  double get gstAmount => subtotal * (product.gstRate / 100);

  /// Total including GST
  double get totalPrice => subtotal + gstAmount;

  double get cgstAmount => gstAmount / 2;
  double get sgstAmount => gstAmount / 2;
  double get igstAmount => gstAmount;

  CartItem copy() => CartItem(
        product: product,
        quantity: quantity,
        unitPrice: unitPrice,
        itemDiscount: itemDiscount,
      );
}

class HeldCart {
  final String id;
  final String label;
  final List<CartItem> items;
  final double discount;
  final String discountType;
  final DiscountModel? appliedPromotion;
  final bool isWholesale;
  final String placeOfSupply;
  final int? customerId;
  final String? customerName;
  final DateTime heldAt;

  HeldCart({
    required this.id,
    required this.label,
    required this.items,
    required this.discount,
    required this.discountType,
    this.appliedPromotion,
    required this.isWholesale,
    required this.placeOfSupply,
    this.customerId,
    this.customerName,
    required this.heldAt,
  });

  double get estimatedTotal {
    final sub = items.fold(0.0, (s, i) => s + i.subtotal);
    final disc = discountType == 'Percentage'
        ? (sub * (discount / 100)).clamp(0.0, sub)
        : discount.clamp(0.0, sub);
    final ratio = sub > 0 ? (sub - disc) / sub : 1.0;
    final gst = items.fold(0.0, (s, i) => s + (i.gstAmount * (ratio < 0 ? 0 : ratio)));
    return ((sub - disc).clamp(0.0, sub) + gst).clamp(0.0, double.infinity);
  }
}

class SaleProvider with ChangeNotifier {
  final SaleService _saleService = SaleService();
  List<SaleModel> _sales = [];
  bool _isLoading = false;
  String? _errorMessage;

  final List<CartItem> _cartItems = [];
  final List<HeldCart> _heldCarts = [];
  double _discount = 0.0;
  String _discountType = 'Fixed'; // 'Fixed' or 'Percentage'
  DiscountModel? _appliedPromotion;
  String _placeOfSupply = 'Intra-State'; // 'Intra-State' or 'Inter-State'
  bool _isTaxInclusive = false;
  bool _isWholesale = false;

  List<SaleModel> get sales => _sales;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  List<CartItem> get cartItems => _cartItems;
  List<HeldCart> get heldCarts => List.unmodifiable(_heldCarts);
  double get totalCartQuantity => _cartItems.fold(0.0, (sum, item) => sum + item.quantity);
  double get discount => _discount;
  String get discountType => _discountType;
  DiscountModel? get appliedPromotion => _appliedPromotion;
  String get placeOfSupply => _placeOfSupply;
  bool get isTaxInclusive => _isTaxInclusive;
  bool get isWholesale => _isWholesale;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void setWholesaleMode(bool wholesale) {
    _isWholesale = wholesale;
    for (var item in _cartItems) {
      final p = item.product;
      final newPrice = wholesale && p.wholesalePrice > 0 ? p.wholesalePrice : p.sellingPrice;
      item.unitPrice = newPrice;
    }
    notifyListeners();
  }

  /// Subtotal before GST and cart discount
  double get subtotal => _cartItems.fold(0.0, (sum, item) => sum + item.subtotal);

  /// Sum of per-item discounts
  double get totalItemDiscounts =>
      _cartItems.fold(0.0, (sum, item) => sum + (item.itemDiscount * item.quantity));

  /// Calculated cart discount amount
  double get calculatedDiscount {
    if (_discountType == 'Percentage') {
      return (subtotal * (_discount / 100)).clamp(0.0, subtotal);
    }
    return _discount.clamp(0.0, subtotal);
  }

  /// Taxable amount after cart discount proportion
  double get taxableAmount {
    final sub = subtotal;
    if (sub <= 0) return 0.0;
    final disc = calculatedDiscount;
    return (sub - disc).clamp(0.0, sub);
  }

  /// Total GST from all items (proportionally adjusted if cart discount applied)
  double get totalGst {
    final sub = subtotal;
    if (sub <= 0) return 0.0;
    final disc = calculatedDiscount;
    final ratio = (sub - disc) / sub;
    return _cartItems.fold(0.0, (sum, item) => sum + (item.gstAmount * (ratio < 0 ? 0 : ratio)));
  }

  double get totalCgst => _placeOfSupply == 'Intra-State' ? totalGst / 2 : 0.0;
  double get totalSgst => _placeOfSupply == 'Intra-State' ? totalGst / 2 : 0.0;
  double get totalIgst => _placeOfSupply == 'Inter-State' ? totalGst : 0.0;

  /// Grand total = taxableAmount + totalGst
  double get grandTotal {
    final raw = taxableAmount + totalGst;
    return raw < 0 ? 0 : raw;
  }

  double get taxAmount => totalGst;

  SaleProvider() {
    loadSales();
  }

  Future<void> loadSales({
    String? query,
    String? statusFilter,
    String? startDate,
    String? endDate,
    String? pricingTypeFilter,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      _sales = await _saleService.getAllSales(
        query: query,
        statusFilter: statusFilter,
        startDate: startDate,
        endDate: endDate,
        pricingTypeFilter: pricingTypeFilter,
      );
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setPlaceOfSupply(String pos) {
    _placeOfSupply = pos;
    notifyListeners();
  }

  void setTaxInclusive(bool inclusive) {
    _isTaxInclusive = inclusive;
    notifyListeners();
  }

  void addToCart(ProductModel product, {double qty = 1.0, double unitPrice = 0.0}) {
    final defaultPrice =
        _isWholesale && product.wholesalePrice > 0 ? product.wholesalePrice : product.sellingPrice;
    final price = unitPrice > 0 ? unitPrice : defaultPrice;
    final existingIndex = _cartItems.indexWhere((item) => item.product.id == product.id);
    if (existingIndex >= 0) {
      final currentQty = _cartItems[existingIndex].quantity;
      if (currentQty + qty > product.currentStock) {
        _errorMessage =
            'Cannot add more. Stock limit (${product.currentStock}) reached for "${product.name}".';
        notifyListeners();
        return;
      }
      _cartItems[existingIndex].quantity += qty;
    } else {
      if (qty > product.currentStock) {
        _errorMessage =
            'Cannot add item. Stock limit (${product.currentStock}) reached for "${product.name}".';
        notifyListeners();
        return;
      }
      _cartItems.add(CartItem(
        product: product,
        quantity: qty,
        unitPrice: price,
      ));
    }
    _errorMessage = null;
    notifyListeners();
  }

  void updateCartQuantity(int productId, double quantity) {
    final index = _cartItems.indexWhere((item) => item.product.id == productId);
    if (index >= 0) {
      if (quantity <= 0) {
        _cartItems.removeAt(index);
      } else {
        final product = _cartItems[index].product;
        if (quantity > product.currentStock) {
          _errorMessage = 'Stock limit (${product.currentStock}) reached for "${product.name}".';
          notifyListeners();
          return;
        }
        _cartItems[index].quantity = quantity;
      }
      _errorMessage = null;
      notifyListeners();
    }
  }

  void updateCartPrice(int productId, double price) {
    final index = _cartItems.indexWhere((item) => item.product.id == productId);
    if (index >= 0) {
      if (price < 0) {
        _errorMessage = 'Price cannot be negative.';
        notifyListeners();
        return;
      }
      _cartItems[index].unitPrice = price;
      _errorMessage = null;
      notifyListeners();
    }
  }

  void updateItemDiscount(int productId, double discount) {
    final index = _cartItems.indexWhere((item) => item.product.id == productId);
    if (index >= 0) {
      if (discount < 0) {
        _errorMessage = 'Discount cannot be negative.';
        notifyListeners();
        return;
      }
      _cartItems[index].itemDiscount = discount;
      _errorMessage = null;
      notifyListeners();
    }
  }

  void removeFromCart(int productId) {
    _cartItems.removeWhere((item) => item.product.id == productId);
    _errorMessage = null;
    notifyListeners();
  }

  void setDiscount(double value, {String type = 'Fixed'}) {
    if (value < 0) {
      _errorMessage = 'Discount cannot be negative.';
      notifyListeners();
      return;
    }
    if (type == 'Percentage' && value > 100) {
      _errorMessage = 'Percentage discount cannot exceed 100%.';
      notifyListeners();
      return;
    }
    _discount = value;
    _discountType = type;
    _errorMessage = null;
    notifyListeners();
  }

  void applyPromotion(DiscountModel promo) {
    if (!promo.isCurrentlyValid()) {
      _errorMessage = 'Promotion is expired or inactive.';
      notifyListeners();
      return;
    }
    if (subtotal < promo.minPurchaseAmount) {
      _errorMessage =
          'Minimum purchase amount of ${promo.minPurchaseAmount.toStringAsFixed(2)} required for this promotion.';
      notifyListeners();
      return;
    }
    _appliedPromotion = promo;
    String type = promo.discountType == 'Percentage' ? 'Percentage' : 'Fixed';
    double val = promo.discountValue;
    if (promo.maxDiscountLimit != null && type == 'Percentage') {
      final calculated = subtotal * (val / 100);
      if (calculated > promo.maxDiscountLimit!) {
        type = 'Fixed';
        val = promo.maxDiscountLimit!;
      }
    }
    setDiscount(val, type: type);
  }

  void removePromotion() {
    _appliedPromotion = null;
    setDiscount(0.0, type: 'Fixed');
  }

  void holdCurrentCart({int? customerId, String? customerName, String? label}) {
    if (_cartItems.isEmpty) return;
    final now = DateTime.now();
    final holdLabel = (label != null && label.trim().isNotEmpty)
        ? label.trim()
        : (customerName != null && customerName.isNotEmpty
            ? customerName
            : 'Hold #${_heldCarts.length + 1}');

    _heldCarts.insert(
      0,
      HeldCart(
        id: now.microsecondsSinceEpoch.toString(),
        label: holdLabel,
        items: _cartItems.map((e) => e.copy()).toList(),
        discount: _discount,
        discountType: _discountType,
        appliedPromotion: _appliedPromotion,
        isWholesale: _isWholesale,
        placeOfSupply: _placeOfSupply,
        customerId: customerId,
        customerName: customerName,
        heldAt: now,
      ),
    );
    clearCart();
  }

  HeldCart? resumeHeldCart(String id) {
    final idx = _heldCarts.indexWhere((h) => h.id == id);
    if (idx < 0) return null;
    final held = _heldCarts.removeAt(idx);
    _cartItems
      ..clear()
      ..addAll(held.items.map((e) => e.copy()));
    _discount = held.discount;
    _discountType = held.discountType;
    _appliedPromotion = held.appliedPromotion;
    _isWholesale = held.isWholesale;
    _placeOfSupply = held.placeOfSupply;
    _errorMessage = null;
    notifyListeners();
    return held;
  }

  void deleteHeldCart(String id) {
    _heldCarts.removeWhere((h) => h.id == id);
    notifyListeners();
  }

  void clearCart() {
    _cartItems.clear();
    _discount = 0.0;
    _discountType = 'Fixed';
    _appliedPromotion = null;
    _errorMessage = null;
    notifyListeners();
  }

  Future<String> generateNextInvoiceNumber() async {
    return await _saleService.generateNextInvoiceNumber();
  }

  Future<bool> checkoutSale({
    required String invoiceNumber,
    int? customerId,
    required double paidAmount,
    required String paymentStatus,
    required String paymentMethod,
    required String saleDate,
    String? notes,
    required int createdBy,
    List<PaymentTransactionModel>? paymentsList,
  }) async {
    if (_cartItems.isEmpty) {
      _errorMessage = 'Cart is empty.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final sub = subtotal;
      final disc = calculatedDiscount;
      final ratio = sub > 0 ? (sub - disc) / sub : 1.0;

      final saleItems = _cartItems.map((ci) {
        final lineSub = ci.subtotal;
        final lineDisc = lineSub * (1.0 - ratio);
        final lineTaxable = lineSub - lineDisc;
        final lineGst = lineTaxable * (ci.product.gstRate / 100);
        final lineTotal = lineTaxable + lineGst;

        return SaleItemModel(
          productId: ci.product.id!,
          productName: ci.product.name,
          productSku: ci.product.sku,
          hsnSac: ci.product.hsnSac,
          quantity: ci.quantity,
          unitPrice: ci.unitPrice,
          gstRate: ci.product.gstRate,
          gstAmount: lineGst,
          discountAmount: (ci.itemDiscount * ci.quantity) + lineDisc,
          totalPrice: lineTotal,
          cgstAmount: _placeOfSupply == 'Intra-State' ? lineGst / 2 : 0.0,
          sgstAmount: _placeOfSupply == 'Intra-State' ? lineGst / 2 : 0.0,
          igstAmount: _placeOfSupply == 'Inter-State' ? lineGst : 0.0,
          gstType: _placeOfSupply == 'Intra-State' ? 'CGST+SGST' : 'IGST',
        );
      }).toList();

      final sale = SaleModel(
        invoiceNumber: invoiceNumber,
        customerId: customerId,
        totalAmount: sub,
        discount: disc,
        tax: totalGst,
        grandTotal: grandTotal,
        paidAmount: paidAmount,
        paymentStatus: paymentStatus,
        paymentMethod: paymentMethod,
        saleDate: saleDate,
        notes: notes,
        pricingType: _isWholesale ? 'Wholesale' : 'Retail',
        createdBy: createdBy,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
        payments: paymentsList ?? [],
      );

      await _saleService.createSale(sale, saleItems);
      clearCart();
      await loadSales();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> cancelSale(int saleId, int userId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _saleService.cancelSale(saleId, userId);
      if (success) await loadSales();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}
