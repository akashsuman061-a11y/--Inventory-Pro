import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/category_model.dart';
import '../../providers/category_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';

/// Maximum nesting depth supported by the app (Main > Sub > Sub-sub).
const int _maxLevels = 3;

enum _ViewMode { grid, tree }

enum _SortMode { standard, name, items, value }

// ═════════════════════════════════════════════════════════════════════════════
//  CATEGORIES SCREEN
// ═════════════════════════════════════════════════════════════════════════════

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final TextEditingController _searchController = TextEditingController();
  Offset? _fabOffset;
  _ViewMode _view = _ViewMode.grid;
  _SortMode _sort = _SortMode.standard;
  final Set<int> _collapsed = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ───────────────────────────── helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;

  BoxDecoration _cardDeco(BuildContext c, {Color? border}) {
    final dark = _isDark(c);
    return BoxDecoration(
      color: Theme.of(c).cardColor,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: border ?? (dark ? Colors.white10 : Colors.black.withValues(alpha: 0.05))),
      boxShadow: dark
          ? null
          : [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 16, offset: const Offset(0, 5))],
    );
  }

  /// 1 = main category, 2 = subcategory, 3 = sub-subcategory.
  int _levelOf(CategoryModel c, Map<int, CategoryModel> byId) {
    var level = 1;
    var parent = c.parentId;
    var guard = 0;
    while (parent != null && guard < 6) {
      level++;
      parent = byId[parent]?.parentId;
      guard++;
    }
    return level;
  }

  Color _levelColor(int level) => switch (level) {
    1 => AppColors.primary,
    2 => const Color(0xFF8B5CF6),
    _ => const Color(0xFF14B8A6),
  };

  String _levelLabel(int level) => switch (level) {
    1 => 'MAIN',
    2 => 'SUB',
    _ => 'SUB-SUB',
  };

  List<CategoryModel> _sorted(List<CategoryModel> list) {
    final l = [...list];
    switch (_sort) {
      case _SortMode.standard:
        break;
      case _SortMode.name:
        l.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case _SortMode.items:
        l.sort((a, b) => b.productCount.compareTo(a.productCount));
      case _SortMode.value:
        l.sort((a, b) => b.stockValue.compareTo(a.stockValue));
    }
    return l;
  }

  Widget _categoryImage(String path, {double iconSize = 36}) {
    Widget fallback() => Container(
      color: AppColors.primary.withValues(alpha: 0.1),
      child: Icon(Icons.category, size: iconSize, color: AppColors.primary),
    );
    if (path.startsWith('http')) {
      return Image.network(path, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback());
    }
    if (path.isNotEmpty && File(path).existsSync()) {
      return Image.file(File(path), fit: BoxFit.cover);
    }
    return fallback();
  }

  String _effectiveImage(CategoryModel cat) => (cat.imagePath != null && cat.imagePath!.trim().isNotEmpty)
      ? cat.imagePath!.trim()
      : CategoryProvider.getCategorySampleImage(cat.name);

  // ───────────────────────────── dialogs ─────────────────────────────

  void _showCategoryDialog(BuildContext context, {CategoryModel? category, int? parentId}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => CategoryFormDialog(category: category, initialParentId: parentId),
    );
  }

  void _confirmDelete(BuildContext context, CategoryModel category, List<CategoryModel> all) {
    final children = all.where((c) => c.parentId == category.id).length;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete Category'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to delete "${category.name}"?'),
            if (category.productCount > 0 || children > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        [
                          if (category.productCount > 0) '${category.productCount} product(s) use this category',
                          if (children > 0) '$children subcategor${children == 1 ? "y" : "ies"} inside it',
                        ].join(' • '),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(context);
              final provider = Provider.of<CategoryProvider>(context, listen: false);
              final success = await provider.deleteCategory(category.id!);
              if (success && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Category deleted successfully'), backgroundColor: AppColors.success),
                );
              } else if (provider.errorMessage != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(provider.errorMessage!), backgroundColor: AppColors.danger),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<CategoryProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final categories = provider.categories;
    final byId = <int, CategoryModel>{for (final c in categories) if (c.id != null) c.id!: c};

    return AppLayout(
      currentRoute: AppRoutes.categories,
      title: 'Categories & Subcategories Management',
      body: LayoutBuilder(builder: (context, box) {
        const fabW = 232.0;
        const fabH = 52.0;
        final maxX = math.max(10.0, box.maxWidth - fabW);
        final maxY = math.max(10.0, box.maxHeight - fabH - 8);
        final fab = _fabOffset == null
            ? Offset(maxX, maxY)
            : Offset(_fabOffset!.dx.clamp(10.0, maxX), _fabOffset!.dy.clamp(10.0, maxY));

        return Stack(
          children: [
            Column(
              children: [
                _buildStats(categories, byId, symbol),
                const SizedBox(height: 12),
                _buildToolbar(context, provider),
                const SizedBox(height: 12),
                Expanded(child: _buildBody(context, provider, byId, symbol)),
              ],
            ),
            Positioned(
              left: fab.dx,
              top: fab.dy,
              child: GestureDetector(
                onPanUpdate: (d) => setState(() {
                  _fabOffset = Offset(
                    (fab.dx + d.delta.dx).clamp(10.0, maxX),
                    (fab.dy + d.delta.dy).clamp(10.0, maxY),
                  );
                }),
                child: _buildFab(context),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildFab(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(30),
      color: AppColors.primary,
      shadowColor: AppColors.primary.withValues(alpha: 0.45),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: () => _showCategoryDialog(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: LinearGradient(
              colors: [AppColors.primary, Color.lerp(AppColors.primary, const Color(0xFF0F172A), 0.4)!],
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_a_photo, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text('Add Category & Photo', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              SizedBox(width: 6),
              Icon(Icons.drag_indicator, color: Colors.white70, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── stats ─────────────────────────────

  Widget _buildStats(List<CategoryModel> cats, Map<int, CategoryModel> byId, String symbol) {
    final mains = cats.where((c) => c.parentId == null).length;
    final subs = cats.length - mains;
    final items = cats.fold<int>(0, (s, c) => s + c.productCount.toInt());
    // Stock value of a category covers its own products only, so summing is safe.
    final value = cats.fold<double>(0, (s, c) => s + c.stockValue.toDouble());

    final tiles = <(IconData, String, String, Color)>[
      (Icons.category_rounded, '${cats.length}', 'Total categories', AppColors.primary),
      (Icons.account_tree_rounded, '$mains main • $subs sub', 'Structure', const Color(0xFF8B5CF6)),
      (Icons.inventory_2_rounded, '$items', 'Products categorized', AppColors.info),
      (Icons.account_balance_rounded, Formatters.currency(value, symbol: symbol), 'Total stock value', AppColors.success),
    ];

    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 760 ? 4 : 2;
      const gap = 10.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final t in tiles)
            SizedBox(
              width: w,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: _cardDeco(context),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(color: t.$4.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
                      child: Icon(t.$1, color: t.$4, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(t.$2, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: t.$4)),
                          ),
                          Text(t.$3, style: TextStyle(fontSize: 11.5, color: _muted(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }

  // ───────────────────────────── toolbar ─────────────────────────────

  Widget _buildToolbar(BuildContext context, CategoryProvider provider) {
    final dark = _isDark(context);
    OutlineInputBorder border() =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300));

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDeco(context),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 320,
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search category or subcategory by name...',
                isDense: true,
                filled: true,
                fillColor: dark ? Colors.white10 : Colors.grey.shade50,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    provider.loadCategories(query: '');
                    setState(() {});
                  },
                ),
                border: border(),
                enabledBorder: border(),
              ),
              onChanged: (val) {
                provider.loadCategories(query: val);
                setState(() {});
              },
            ),
          ),
          SegmentedButton<_ViewMode>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: _ViewMode.grid, icon: Icon(Icons.grid_view_rounded, size: 18), label: Text('Cards')),
              ButtonSegment(value: _ViewMode.tree, icon: Icon(Icons.account_tree_outlined, size: 18), label: Text('Tree')),
            ],
            selected: {_view},
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
          PopupMenuButton<_SortMode>(
            tooltip: 'Sort',
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => [
              _sortItem(_SortMode.standard, 'Default order'),
              _sortItem(_SortMode.name, 'Name (A-Z)'),
              _sortItem(_SortMode.items, 'Most products'),
              _sortItem(_SortMode.value, 'Highest stock value'),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.sort_rounded, size: 18),
                  const SizedBox(width: 6),
                  Text(switch (_sort) {
                    _SortMode.standard => 'Sort',
                    _SortMode.name => 'Name',
                    _SortMode.items => 'Most products',
                    _SortMode.value => 'Highest value',
                  }, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<_SortMode> _sortItem(_SortMode m, String label) => PopupMenuItem(
    value: m,
    child: Row(
      children: [
        Icon(_sort == m ? Icons.radio_button_checked : Icons.radio_button_off, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Text(label),
      ],
    ),
  );

  // ───────────────────────────── body ─────────────────────────────

  Widget _buildBody(BuildContext context, CategoryProvider provider, Map<int, CategoryModel> byId, String symbol) {
    if (provider.isLoading) return const Center(child: CircularProgressIndicator());

    if (provider.categories.isEmpty) {
      final searching = _searchController.text.trim().isNotEmpty;
      return Container(
        decoration: _cardDeco(context),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(searching ? Icons.search_off_rounded : Icons.category_outlined, size: 52, color: _muted(context)),
                const SizedBox(height: 10),
                Text(searching ? 'No categories match your search.' : 'No categories found.',
                    style: TextStyle(color: _muted(context), fontSize: 15)),
                if (!searching) ...[
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Create your first category'),
                    onPressed: () => _showCategoryDialog(context),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final list = _sorted(provider.categories);
    return _view == _ViewMode.grid
        ? _buildGrid(context, list, provider.categories, byId, symbol)
        : _buildTree(context, list, provider.categories, byId, symbol);
  }

  // ───────────────────────────── grid view ─────────────────────────────

  Widget _buildGrid(BuildContext context, List<CategoryModel> list, List<CategoryModel> all, Map<int, CategoryModel> byId, String symbol) {
    final maxValue = list.fold<double>(0, (m, c) => math.max(m, c.stockValue.toDouble()));
    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 320,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        mainAxisExtent: 272,
      ),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final cat = list[index];
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 280 + math.min(index, 8) * 45),
          curve: Curves.easeOutCubic,
          builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: child)),
          child: _categoryCard(context, cat, all, byId, symbol, maxValue),
        );
      },
    );
  }

  Widget _categoryCard(BuildContext context, CategoryModel cat, List<CategoryModel> all, Map<int, CategoryModel> byId,
      String symbol, double maxValue) {
    final level = _levelOf(cat, byId);
    final lc = _levelColor(level);
    final fraction = maxValue <= 0 ? 0.0 : (cat.stockValue.toDouble() / maxValue).clamp(0.0, 1.0);
    final subCount = all.where((c) => c.parentId == cat.id).length;

    return Container(
      decoration: _cardDeco(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 108,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _categoryImage(_effectiveImage(cat)),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black.withValues(alpha: 0.05), Colors.black.withValues(alpha: 0.78)],
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: lc, borderRadius: BorderRadius.circular(20)),
                    child: Text(_levelLabel(level),
                        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                  ),
                ),
                if (subCount > 0)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.subdirectory_arrow_right, size: 11, color: Colors.white),
                          const SizedBox(width: 3),
                          Text('$subCount', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (cat.parentName != null)
                        Text('↳ Sub of ${cat.parentName}',
                            style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      Text(
                        cat.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          shadows: [Shadow(blurRadius: 3, color: Colors.black)],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _chip(Icons.inventory_2_outlined, '${cat.productCount} Items', AppColors.primary),
                      const SizedBox(width: 6),
                      Flexible(child: _chip(Icons.payments_outlined, Formatters.currency(cat.stockValue, symbol: symbol), AppColors.success)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: fraction),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => LinearProgressIndicator(
                        value: v,
                        minHeight: 5,
                        color: AppColors.success,
                        backgroundColor: AppColors.success.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Text(
                      (cat.description != null && cat.description!.isNotEmpty) ? cat.description! : 'No description provided.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: _muted(context)),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _actionButton(Icons.edit_outlined, 'Edit', AppColors.primary, () => _showCategoryDialog(context, category: cat)),
                            if (level < _maxLevels) ...[
                              const SizedBox(width: 2),
                              _actionButton(Icons.add_circle_outline, 'Sub', const Color(0xFF8B5CF6),
                                  () => _showCategoryDialog(context, parentId: cat.id)),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 18),
                        tooltip: 'Delete Category',
                        onPressed: () => _confirmDelete(context, cat, all),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  Widget _actionButton(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                label,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── tree view ─────────────────────────────

  Widget _buildTree(BuildContext context, List<CategoryModel> sortedList, List<CategoryModel> all, Map<int, CategoryModel> byId, String symbol) {
    final present = {for (final c in sortedList) if (c.id != null) c.id!};
    final childrenOf = <int, List<CategoryModel>>{};
    final roots = <CategoryModel>[];
    for (final c in sortedList) {
      // During a search the parent may be filtered out: show such items as roots.
      if (c.parentId == null || !present.contains(c.parentId)) {
        roots.add(c);
      } else {
        childrenOf.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    final rows = <(CategoryModel, int)>[];
    void walk(CategoryModel c, int depth) {
      rows.add((c, depth));
      if (c.id != null && _collapsed.contains(c.id)) return;
      for (final ch in childrenOf[c.id] ?? const <CategoryModel>[]) {
        if (depth < 6) walk(ch, depth + 1);
      }
    }

    for (final r in roots) {
      walk(r, 0);
    }

    return Container(
      decoration: _cardDeco(context),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 90),
        itemCount: rows.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: _isDark(context) ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
        itemBuilder: (context, i) {
          final (cat, depth) = rows[i];
          final hasKids = (childrenOf[cat.id] ?? const []).isNotEmpty;
          final collapsed = cat.id != null && _collapsed.contains(cat.id);
          final level = _levelOf(cat, byId);
          final lc = _levelColor(level);

          return InkWell(
            onTap: hasKids && cat.id != null
                ? () => setState(() => collapsed ? _collapsed.remove(cat.id) : _collapsed.add(cat.id!))
                : () => _showCategoryDialog(context, category: cat),
            child: Padding(
              padding: EdgeInsets.fromLTRB(8 + depth * 24.0, 8, 4, 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: hasKids
                        ? Icon(collapsed ? Icons.chevron_right_rounded : Icons.expand_more_rounded, color: lc)
                        : Icon(Icons.circle, size: 6, color: lc.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(width: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 42, height: 42, child: _categoryImage(_effectiveImage(cat), iconSize: 20)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(cat.name,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(color: lc.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
                              child: Text(_levelLabel(level), style: TextStyle(color: lc, fontSize: 9, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text('${cat.productCount} items • ${Formatters.currency(cat.stockValue, symbol: symbol)}',
                            style: TextStyle(fontSize: 11.5, color: _muted(context))),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Actions',
                    onSelected: (v) {
                      switch (v) {
                        case 'edit':
                          _showCategoryDialog(context, category: cat);
                        case 'sub':
                          _showCategoryDialog(context, parentId: cat.id);
                        case 'delete':
                          _confirmDelete(context, cat, all);
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.edit_outlined, color: AppColors.primary), title: Text('Edit')),
                      ),
                      if (level < _maxLevels)
                        const PopupMenuItem(
                          value: 'sub',
                          child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.add_circle_outline, color: Color(0xFF8B5CF6)), title: Text('Add subcategory')),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.delete_outline, color: AppColors.danger), title: Text('Delete')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  CATEGORY FORM DIALOG
// ═════════════════════════════════════════════════════════════════════════════

class CategoryFormDialog extends StatefulWidget {
  final CategoryModel? category;

  /// Pre-selects the parent when adding a subcategory from a card.
  final int? initialParentId;

  const CategoryFormDialog({super.key, this.category, this.initialParentId});

  @override
  State<CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends State<CategoryFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _descController;
  int? _selectedParentId;
  String? _imagePath;
  bool _saving = false;

  final Map<String, String> _sampleCategoryPhotos = {
    '🛒 Groceries': 'https://images.unsplash.com/photo-1542838132-92c53300491e?w=400&auto=format&fit=crop',
    '🥤 Beverages': 'https://images.unsplash.com/photo-1527661591475-527312dd65f5?w=400&auto=format&fit=crop',
    '🥛 Dairy': 'https://images.unsplash.com/photo-1628088062854-d1870b4553da?w=400&auto=format&fit=crop',
    '🍿 Snacks': 'https://images.unsplash.com/photo-1599490659213-e2b9527bd087?w=400&auto=format&fit=crop',
    '💄 Beauty': 'https://images.unsplash.com/photo-1522337360788-8b13dee7a37e?w=400&auto=format&fit=crop',
    '💻 Electronics': 'https://images.unsplash.com/photo-1498049794561-7780e7231661?w=400&auto=format&fit=crop',
    '👕 Apparel': 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=400&auto=format&fit=crop',
    '🧹 Cleaning': 'https://images.unsplash.com/photo-1583947215259-38e31be8751f?w=400&auto=format&fit=crop',
    '🍎 Fruits/Veg': 'https://images.unsplash.com/photo-1610832958506-aa56368176cf?w=400&auto=format&fit=crop',
    '📦 General': 'https://images.unsplash.com/photo-1607082348824-0a96f2a4b9da?w=400&auto=format&fit=crop',
  };

  /// Names that the barcode auto-category matching understands best.
  static const List<String> _quickNames = [
    'Grocery',
    'Beverages',
    'Snacks',
    'Dairy',
    'Personal Care',
    'Household',
    'Electronics',
    'Clothing',
    'Stationery',
    'General Merchandise',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.category?.name ?? '');
    _descController = TextEditingController(text: widget.category?.description ?? '');
    _selectedParentId = widget.category?.parentId ?? widget.initialParentId;
    _imagePath = widget.category?.imagePath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() => _imagePath = pickedFile.path);
    }
  }

  void _saveCategory() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    final provider = Provider.of<CategoryProvider>(context, listen: false);
    final now = DateTime.now().toIso8601String();

    // Auto-assign sample photo if user didn't pick any photo
    final finalImage = (_imagePath != null && _imagePath!.trim().isNotEmpty)
        ? _imagePath!.trim()
        : CategoryProvider.getCategorySampleImage(_nameController.text.trim());

    final cat = CategoryModel(
      id: widget.category?.id,
      name: _nameController.text.trim(),
      description: _descController.text.trim(),
      parentId: _selectedParentId,
      imagePath: finalImage,
      iconName: 'category',
      createdAt: widget.category?.createdAt ?? now,
      updatedAt: now,
    );

    bool success;
    if (widget.category != null) {
      success = await provider.updateCategory(cat);
    } else {
      success = await provider.addCategory(cat);
    }

    if (!mounted) return;
    setState(() => _saving = false);
    if (success) {
      Navigator.pop(context);
    } else if (provider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.errorMessage!), backgroundColor: AppColors.danger),
      );
    }
  }

  Widget _imagePreview() {
    final path = _imagePath ?? '';
    final isNet = path.startsWith('http');
    final isFile = path.isNotEmpty && !isNet && File(path).existsSync();

    Widget content;
    if (isNet) {
      content = Image.network(
        path,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
      );
    } else if (isFile) {
      content = Image.file(File(path), fit: BoxFit.cover, width: double.infinity);
    } else {
      content = const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_a_photo, color: AppColors.primary, size: 28),
          SizedBox(height: 4),
          Text('Tap to Upload Custom Category Photo',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
        ],
      );
    }

    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 130,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3), width: 1.5),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(13), child: content),
            if (isNet || isFile)
              Positioned(
                top: 6,
                right: 6,
                child: InkWell(
                  onTap: () => setState(() => _imagePath = null),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                    child: const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allCategories = Provider.of<CategoryProvider>(context).categories;
    final isEdit = widget.category != null;

    // Eligible parents: Level 1 (Main) or Level 2 (Sub). Level 3 cannot have children.
    final eligibleParents = allCategories.where((c) {
      if (widget.category != null && c.id == widget.category!.id) return false;

      if (c.parentId != null) {
        final parent = allCategories.where((p) => p.id == c.parentId).firstOrNull;
        if (parent != null && parent.parentId != null) {
          return false; // Level 3 cannot be a parent
        }
      }

      if (widget.category != null && widget.category!.id != null) {
        int? curr = c.parentId;
        while (curr != null) {
          if (curr == widget.category!.id) return false;
          final match = allCategories.where((m) => m.id == curr).firstOrNull;
          curr = match?.parentId;
        }
      }

      return true;
    }).toList();

    final effectiveParent = eligibleParents.any((c) => c.id == _selectedParentId) ? _selectedParentId : null;

    // Level this category will have.
    var level = 1;
    if (effectiveParent != null) {
      final p = allCategories.where((c) => c.id == effectiveParent).firstOrNull;
      level = (p?.parentId == null ? 1 : 2) + 1;
    }
    const levelNames = {1: 'Main category (Level 1)', 2: 'Subcategory (Level 2)', 3: 'Sub-subcategory (Level 3)'};
    final levelColor = level == 1 ? AppColors.primary : (level == 2 ? const Color(0xFF8B5CF6) : const Color(0xFF14B8A6));

    // Quick names that are not used yet (avoid creating duplicates).
    final existing = allCategories.map((c) => c.name.trim().toLowerCase()).toSet();
    final quick = isEdit ? const <String>[] : _quickNames.where((n) => !existing.contains(n.toLowerCase())).toList();

    final mq = MediaQuery.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: mq.size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [AppColors.primary, Color.lerp(AppColors.primary, const Color(0xFF0F172A), 0.5)!]),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.category_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(isEdit ? 'Edit Category Details' : 'Add New Category',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 16, 20, mq.viewInsets.bottom + 16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _imagePreview(),
                      const SizedBox(height: 12),

                      // 1-Click Preset Sample Photos Selector
                      const Text('📷 Or Select 1-Click Sample Preset Photo:',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 62,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: _sampleCategoryPhotos.entries.map((entry) {
                            final isSelected = _imagePath == entry.value;
                            return GestureDetector(
                              onTap: () => setState(() => _imagePath = entry.value),
                              child: Container(
                                width: 84,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: isSelected ? AppColors.primary : Colors.grey.shade300, width: isSelected ? 2.5 : 1),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.network(entry.value, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Colors.grey.shade300)),
                                      Container(color: Colors.black.withValues(alpha: 0.4)),
                                      Center(
                                        child: Text(entry.key,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                                      ),
                                      if (isSelected)
                                        const Positioned(top: 3, right: 3, child: Icon(Icons.check_circle, color: Colors.white, size: 16)),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Category Name *',
                          hintText: 'e.g., Cold Drinks, Bakery, Fruits',
                          prefixIcon: Icon(Icons.label_outline),
                        ),
                        validator: (v) {
                          final name = (v ?? '').trim();
                          if (name.isEmpty) return 'Enter category name';
                          final dup = allCategories.any((c) =>
                          c.id != widget.category?.id &&
                              c.parentId == effectiveParent &&
                              c.name.trim().toLowerCase() == name.toLowerCase());
                          return dup ? 'This category already exists here' : null;
                        },
                      ),
                      if (quick.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text('Quick names (work best with barcode auto-category):',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 0,
                          children: [
                            for (final n in quick)
                              ActionChip(
                                label: Text(n, style: const TextStyle(fontSize: 11.5)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() => _nameController.text = n),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),

                      DropdownButtonFormField<int?>(
                        // Key rebuilds the field when the selection changes programmatically.
                        key: ValueKey('parent-$effectiveParent-${eligibleParents.length}'),
                        initialValue: effectiveParent,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Parent Category (Optional - Max 3 Levels)',
                          prefixIcon: Icon(Icons.account_tree_outlined),
                        ),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('None (Main Category / Level 1)')),
                          ...eligibleParents.map((c) {
                            final isSub = c.parentId != null;
                            final prefix = isSub ? '  ↳ Sub: ' : '• Main: ';
                            return DropdownMenuItem(value: c.id, child: Text('$prefix${c.name}', overflow: TextOverflow.ellipsis));
                          }),
                        ],
                        onChanged: (val) => setState(() => _selectedParentId = val),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: levelColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.layers_outlined, size: 14, color: levelColor),
                            const SizedBox(width: 6),
                            Text(levelNames[level]!, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: levelColor)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _descController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Description (Optional)',
                          prefixIcon: Icon(Icons.notes_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _saving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.save_rounded, size: 18),
                    label: Text(_saving ? 'Saving...' : 'Save Category', style: const TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: _saving ? null : _saveCategory,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}