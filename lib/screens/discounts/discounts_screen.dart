import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/discount_model.dart';
import '../../models/product_model.dart';
import '../../providers/discount_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';

class DiscountsScreen extends StatefulWidget {
  const DiscountsScreen({super.key});

  @override
  State<DiscountsScreen> createState() => _DiscountsScreenState();
}

class _DiscountsScreenState extends State<DiscountsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _statusFilter = 'All'; // 'All', 'Active', 'Inactive'

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ───────────────────────────── style helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;

  BoxDecoration _cardDeco(BuildContext c, {Color? borderAccent}) {
    final dark = _isDark(c);
    final primary = Theme.of(c).colorScheme.primary;
    return BoxDecoration(
      color: Theme.of(c).cardColor,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: borderAccent != null
            ? borderAccent.withValues(alpha: 0.35)
            : (dark ? Colors.white.withValues(alpha: 0.08) : AppColors.border),
      ),
      boxShadow: dark
          ? null
          : [
              BoxShadow(
                color: primary.withValues(alpha: 0.045),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
    );
  }

  Widget _glow(double size, double alpha, {Color color = Colors.white}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: alpha),
        ),
      );

  Widget _heroDivider() => Container(
    width: 1,
    height: 36,
    color: Colors.white.withValues(alpha: 0.20),
  );

  Widget _heroStat(IconData icon, String label, String value) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 13, color: Colors.white70),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _productAvatar(String? path, double radius) {
    final s = path ?? '';
    final isNet = s.startsWith('http');
    final isFile = s.isNotEmpty && !isNet && File(s).existsSync();
    ImageProvider<Object>? img;
    if (isNet) {
      img = NetworkImage(s);
    } else if (isFile) {
      img = FileImage(File(s));
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
      backgroundImage: img,
      onBackgroundImageError: isNet ? (_, __) {} : null,
      child: img == null
          ? Icon(Icons.inventory_2, size: radius, color: AppColors.primary)
          : null,
    );
  }

  // ───────────────────────────── dialog (behaviour unchanged) ─────────────────────────────

  void _showAddEditDiscountDialog(
      BuildContext context, [
        DiscountModel? discount,
      ]) {
    final nameCtrl = TextEditingController(text: discount?.name ?? '');
    final valueCtrl = TextEditingController(
      text: discount != null ? discount.discountValue.toString() : '',
    );
    final minPurchaseCtrl = TextEditingController(
      text: discount != null ? discount.minPurchaseAmount.toString() : '0.0',
    );
    final maxLimitCtrl = TextEditingController(
      text: discount?.maxDiscountLimit?.toString() ?? '',
    );
    String type = discount?.discountType ?? 'Percentage';
    bool isActive = discount?.isActive ?? true;
    int? selectedProductId = int.tryParse(discount?.applicableProducts ?? '');

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final products = Provider.of<ProductProvider>(context).products;
          if (selectedProductId == null && products.isNotEmpty) {
            selectedProductId = products.first.id;
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              discount == null
                  ? 'Create Discount / Promotion'
                  : 'Edit Discount',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Discount / Promo Name *',
                        prefixIcon: Icon(Icons.local_offer),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Discount Type *',
                        prefixIcon: Icon(Icons.tune),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Percentage',
                          child: Text('Percentage (%)'),
                        ),
                        DropdownMenuItem(
                          value: 'Fixed',
                          child: Text('Fixed Amount'),
                        ),
                        DropdownMenuItem(
                          value: 'Product',
                          child: Text('Product-Specific Discount'),
                        ),
                        DropdownMenuItem(
                          value: 'Category',
                          child: Text('Category-Level'),
                        ),
                        DropdownMenuItem(
                          value: 'Customer',
                          child: Text('Customer-Specific'),
                        ),
                        DropdownMenuItem(
                          value: 'Promotional',
                          child: Text('Promotional'),
                        ),
                      ],
                      onChanged: (val) =>
                          setDialogState(() => type = val ?? 'Percentage'),
                    ),
                    const SizedBox(height: 12),
                    if (type == 'Product') ...[
                      DropdownButtonFormField<int>(
                        initialValue: selectedProductId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Select Specific Product *',
                          prefixIcon: Icon(Icons.inventory_2),
                        ),
                        items: products.map((p) {
                          return DropdownMenuItem<int>(
                            value: p.id,
                            child: Row(
                              children: [
                                _productAvatar(p.imagePath, 14),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${p.name} (SKU: ${p.sku})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) =>
                            setDialogState(() => selectedProductId = val),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: valueCtrl,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: type == 'Percentage'
                            ? 'Discount Percentage (%) *'
                            : 'Discount Amount *',
                        prefixIcon: const Icon(Icons.attach_money),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: minPurchaseCtrl,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Minimum Purchase Amount',
                        prefixIcon: Icon(Icons.shopping_cart),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: maxLimitCtrl,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Max Discount Limit (Optional)',
                        prefixIcon: Icon(Icons.vertical_align_top),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active Status'),
                      value: isActive,
                      onChanged: (val) => setDialogState(() => isActive = val),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  final val = double.tryParse(valueCtrl.text) ?? 0.0;
                  final minP = double.tryParse(minPurchaseCtrl.text) ?? 0.0;
                  final maxL = double.tryParse(maxLimitCtrl.text);

                  if (name.isEmpty) return;

                  final provider =
                  Provider.of<DiscountProvider>(context, listen: false);
                  final now = DateTime.now().toIso8601String();
                  final productCode =
                  type == 'Product' && selectedProductId != null
                      ? selectedProductId.toString()
                      : null;

                  if (discount == null) {
                    await provider.addDiscount(
                      DiscountModel(
                        name: name,
                        discountType: type,
                        discountValue: val,
                        minPurchaseAmount: minP,
                        maxDiscountLimit: maxL,
                        applicableProducts: productCode,
                        isActive: isActive,
                        createdAt: now,
                        updatedAt: now,
                      ),
                    );
                  } else {
                    await provider.editDiscount(
                      DiscountModel(
                        id: discount.id,
                        name: name,
                        discountType: type,
                        discountValue: val,
                        minPurchaseAmount: minP,
                        maxDiscountLimit: maxL,
                        applicableProducts: productCode,
                        isActive: isActive,
                        createdAt: discount.createdAt,
                        updatedAt: now,
                      ),
                    );
                  }
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                },
                child: const Text('Save Discount'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final discountProvider = Provider.of<DiscountProvider>(context);
    final productProvider = Provider.of<ProductProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;

    final allDiscounts = discountProvider.discounts;
    final totalCount = allDiscounts.length;
    final activeCount = allDiscounts.where((d) => d.isActive).length;
    final inactiveCount = totalCount - activeCount;

    final query = _searchController.text.trim().toLowerCase();
    final filteredDiscounts = allDiscounts.where((d) {
      final matchesStatus = _statusFilter == 'All' ||
          (_statusFilter == 'Active' && d.isActive) ||
          (_statusFilter == 'Inactive' && !d.isActive);
      final matchesSearch = query.isEmpty ||
          d.name.toLowerCase().contains(query) ||
          d.discountType.toLowerCase().contains(query);
      return matchesStatus && matchesSearch;
    }).toList();

    return AppLayout(
      currentRoute: AppRoutes.discounts,
      title: 'Discount & Promotion Management',
      actions: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.add),
          label: const Text('New Discount'),
          onPressed: () => _showAddEditDiscountDialog(context),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _showAddEditDiscountDialog(context),
        icon: const Icon(Icons.local_offer_rounded),
        label: const Text('New Discount'),
      ),
      body: discountProvider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Reveal(
              index: 0,
              child: _buildRoyalHero(
                context: context,
                totalCount: totalCount,
                activeCount: activeCount,
                inactiveCount: inactiveCount,
              ),
            ),
            const SizedBox(height: 14),
            _Reveal(
              index: 1,
              child: _buildKpis(
                totalCount: totalCount,
                activeCount: activeCount,
                inactiveCount: inactiveCount,
              ),
            ),
            const SizedBox(height: 14),
            _Reveal(
              index: 2,
              child: _buildFilterBar(context),
            ),
            const SizedBox(height: 14),
            _Reveal(
              index: 3,
              child: filteredDiscounts.isEmpty
                  ? Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 44,
                  horizontal: 20,
                ),
                decoration: _cardDeco(context),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primary
                            .withValues(alpha: 0.09),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.local_offer_outlined,
                        size: 36,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      allDiscounts.isEmpty
                          ? 'No discounts or promotions configured yet.'
                          : 'No matching discounts found for this filter.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _muted(context),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              )
                  : Container(
                decoration: _cardDeco(context),
                clipBehavior: Clip.antiAlias,
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredDiscounts.length,
                  separatorBuilder: (_, __) =>
                  const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final d = filteredDiscounts[index];
                    ProductModel? assignedProduct;
                    if (d.discountType == 'Product' &&
                        d.applicableProducts != null) {
                      final pId =
                      int.tryParse(d.applicableProducts ?? '');
                      if (pId != null) {
                        assignedProduct = productProvider.products
                            .where((p) => p.id == pId)
                            .firstOrNull;
                      }
                    }

                    final statusColor = d.isActive
                        ? AppColors.success
                        : AppColors.danger;

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      leading: assignedProduct != null
                          ? _productAvatar(
                        assignedProduct.imagePath,
                        22,
                      )
                          : Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: statusColor.withValues(
                            alpha: 0.13,
                          ),
                          borderRadius:
                          BorderRadius.circular(14),
                        ),
                        child: Icon(
                          d.discountType == 'Percentage'
                              ? Icons.percent_rounded
                              : Icons.local_offer_rounded,
                          color: statusColor,
                          size: 21,
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              d.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(
                                alpha: 0.13,
                              ),
                              borderRadius:
                              BorderRadius.circular(20),
                            ),
                            child: Text(
                              d.isActive ? 'Active' : 'Inactive',
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Type: ${d.discountType} | Value: ${d.discountType == 'Percentage' ? "${d.discountValue}%" : Formatters.currency(d.discountValue, symbol: symbol)}'
                                  '${d.minPurchaseAmount > 0 ? " | Min: ${Formatters.currency(d.minPurchaseAmount, symbol: symbol)}" : ""}'
                                  '${d.maxDiscountLimit != null ? " | Cap: ${Formatters.currency(d.maxDiscountLimit!, symbol: symbol)}" : ""}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _muted(context),
                              ),
                            ),
                            if (assignedProduct != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Assigned Product: ${assignedProduct.name} (SKU: ${assignedProduct.sku})',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 20,
                              color: AppColors.primary,
                            ),
                            onPressed: () =>
                                _showAddEditDiscountDialog(
                                  context,
                                  d,
                                ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: AppColors.danger,
                            ),
                            onPressed: () async {
                              final confirm =
                              await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                    BorderRadius.circular(20),
                                  ),
                                  title: const Text(
                                    'Delete Discount',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  content: Text(
                                    'Are you sure you want to delete "${d.name}"?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                        AppColors.danger,
                                      ),
                                      onPressed: () =>
                                          Navigator.pop(ctx, true),
                                      child: const Text(
                                        'Delete',
                                        style: TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                await discountProvider
                                    .removeDiscount(d.id!);
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── hero & summary widgets ─────────────────────────────

  Widget _buildRoyalHero({
    required BuildContext context,
    required int totalCount,
    required int activeCount,
    required int inactiveCount,
  }) {
    final activePct = totalCount > 0 ? (activeCount / totalCount) * 100 : 0.0;
    final primary = Theme.of(context).colorScheme.primary;
    final accent = Theme.of(context).colorScheme.secondary;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primary,
              Color.lerp(primary, const Color(0xFF4F46E5), 0.45)!,
              Color.lerp(primary, accent, 0.55)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: primary.withValues(alpha: 0.28),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -55,
              top: -65,
              child: _glow(210, 0.14, color: Colors.white),
            ),
            Positioned(
              left: -45,
              bottom: -85,
              child: _glow(190, 0.08, color: Colors.white),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= 560;

                  final left = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                            child: const Icon(
                              Icons.local_offer_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Offers & Promo Engine',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Configure percentage offers, flat discounts, and product promos.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'ACTIVE PROMOTIONS',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      _CountUp(
                        value: activeCount.toDouble(),
                        format: (v) => v.toStringAsFixed(0),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$activeCount live of $totalCount total configured discounts',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.80),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  );

                  final ring = SizedBox(
                    width: 118,
                    height: 118,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: (activePct / 100).clamp(0.0, 1.0),
                      ),
                      duration: const Duration(milliseconds: 1000),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 118,
                            height: 118,
                            child: CircularProgressIndicator(
                              value: v,
                              strokeWidth: 11,
                              strokeCap: StrokeCap.round,
                              color: const Color(0xFF34D399),
                              backgroundColor:
                              Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${activePct.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                'active',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );

                  final stats = Container(
                    padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _heroStat(
                          Icons.confirmation_number_rounded,
                          'Total',
                          '$totalCount',
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.check_circle_rounded,
                          'Active',
                          '$activeCount',
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.pause_circle_filled_rounded,
                          'Inactive',
                          '$inactiveCount',
                        ),
                      ],
                    ),
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      wide
                          ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: left),
                          const SizedBox(width: 20),
                          ring,
                        ],
                      )
                          : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          left,
                          const SizedBox(height: 16),
                          Center(child: ring),
                        ],
                      ),
                      const SizedBox(height: 18),
                      stats,
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text(
                            'New Discount',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () => _showAddEditDiscountDialog(context),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpis({
    required int totalCount,
    required int activeCount,
    required int inactiveCount,
  }) {
    final items = <(String, String, IconData, Color)>[
      (
      'Total Offers',
      '$totalCount',
      Icons.local_offer_rounded,
      AppColors.primary,
      ),
      (
      'Active Offers',
      '$activeCount',
      Icons.check_circle_rounded,
      AppColors.success,
      ),
      (
      'Inactive Offers',
      '$inactiveCount',
      Icons.cancel_rounded,
      AppColors.danger,
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 700 ? 3 : 1;
        const gap = 12.0;
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final it in items)
              SizedBox(
                width: w,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: _cardDeco(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: it.$4.withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(it.$3, color: it.$4, size: 18),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              it.$1,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _muted(context),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        it.$2,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: it.$4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    final dark = _isDark(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(context),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 250,
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search discount or type...',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                filled: true,
                fillColor: dark ? Colors.white10 : Colors.grey.shade50,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          for (final status in ['All', 'Active', 'Inactive'])
            ChoiceChip(
              label: Text(status),
              selected: _statusFilter == status,
              showCheckmark: false,
              selectedColor: AppColors.primary,
              backgroundColor: dark ? Colors.white10 : Colors.grey.shade100,
              shape: const StadiumBorder(),
              labelStyle: TextStyle(
                color: _statusFilter == status ? Colors.white : _muted(context),
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
              onSelected: (selected) {
                if (selected) setState(() => _statusFilter = status);
              },
            ),
        ],
      ),
    );
  }
}

class _Reveal extends StatelessWidget {
  final int index;
  final Widget child;
  const _Reveal({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 80),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 16),
          child: c,
        ),
      ),
      child: child,
    );
  }
}

class _CountUp extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle? style;
  const _CountUp({required this.value, required this.format, this.style});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(format(v), style: style, maxLines: 1),
    );
  }
}