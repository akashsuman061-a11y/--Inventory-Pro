import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/report_service.dart';

class DiscountReportsScreen extends StatefulWidget {
  const DiscountReportsScreen({super.key});

  @override
  State<DiscountReportsScreen> createState() => _DiscountReportsScreenState();
}

class _DiscountReportsScreenState extends State<DiscountReportsScreen> {
  final ReportService _reportService = ReportService();
  bool _isLoading = true;
  DiscountSummaryReport? _report;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1).toIso8601String();
    final end = now.toIso8601String();

    try {
      final rep = await _reportService.getDiscountSummaryReport(
        startDate: start,
        endDate: end,
      );
      if (!mounted) return;
      setState(() {
        _report = rep;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  // ───────────────────────────── 2026 style helpers ─────────────────────────────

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

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final totalGiven = _report?.totalDiscountsGiven ?? 0.0;
    final items = _report?.productWiseDiscounts ?? const [];
    final maxDisc = items.isEmpty
        ? 0.0
        : items
        .map((e) => (e['disc_sum'] as num? ?? 0.0).toDouble())
        .reduce((a, b) => a > b ? a : b);
    final monthLabel = DateFormat('MMMM yyyy').format(DateTime.now());

    return AppLayout(
      currentRoute: AppRoutes.discountReports,
      title: 'Discount & Promotion Reports',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Refresh Report',
          onPressed: _loadReport,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: _loadReport,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Reveal(
                index: 0,
                child: _buildRoyalHero(
                  context: context,
                  totalGiven: totalGiven,
                  productCount: items.length,
                  monthLabel: monthLabel,
                  symbol: symbol,
                ),
              ),
              const SizedBox(height: 14),
              _Reveal(
                index: 1,
                child: _buildSummaryCard(
                  context: context,
                  totalGiven: totalGiven,
                  productCount: items.length,
                  symbol: symbol,
                ),
              ),
              const SizedBox(height: 16),
              _Reveal(
                index: 2,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: _cardDeco(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.local_offer_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Product-Wise Discounts with Photos',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Item-level promotional savings for $monthLabel',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _muted(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      if (items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 36,
                            horizontal: 16,
                          ),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(
                                  Icons.local_offer_outlined,
                                  size: 40,
                                  color: _muted(context),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No product discounts recorded in this period.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _muted(context),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                          const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final name =
                                item['product_name'] as String? ?? '—';
                            final imagePath =
                            item['image_path'] as String?;
                            final discSum =
                            (item['disc_sum'] as num? ?? 0.0)
                                .toDouble();
                            final ratio = maxDisc > 0
                                ? (discSum / maxDisc).clamp(0.0, 1.0)
                                : 0.0;
                            final sharePct = totalGiven > 0
                                ? ((discSum / totalGiven) * 100)
                                .toStringAsFixed(1)
                                : '0.0';

                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 4,
                              ),
                              child: Row(
                                children: [
                                  _productAvatar(imagePath, 22),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '$sharePct% of monthly discounts',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: _muted(context),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        ClipRRect(
                                          borderRadius:
                                          BorderRadius.circular(6),
                                          child: LinearProgressIndicator(
                                            value: ratio,
                                            minHeight: 6,
                                            color: AppColors.success,
                                            backgroundColor: AppColors
                                                .success
                                                .withValues(alpha: 0.14),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    Formatters.currency(
                                      discSum,
                                      symbol: symbol,
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.success,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoyalHero({
    required BuildContext context,
    required double totalGiven,
    required int productCount,
    required String monthLabel,
    required String symbol,
  }) {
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
              child: Column(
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
                      Expanded(
                        child: Text(
                          'Discount Analytics • $monthLabel',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'TOTAL DISCOUNTS GIVEN (THIS MONTH)',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 11,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _CountUp(
                    value: totalGiven,
                    format: (v) => Formatters.currency(v, symbol: symbol),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Across $productCount discounted product${productCount == 1 ? '' : 's'} this month',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard({
    required BuildContext context,
    required double totalGiven,
    required int productCount,
    required String symbol,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDeco(context, borderAccent: Theme.of(context).colorScheme.primary),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.savings_rounded,
              color: AppColors.success,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Total Discounts Given (This Month):',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$productCount product${productCount == 1 ? '' : 's'} with active discounts',
                  style: TextStyle(fontSize: 12, color: _muted(context)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            Formatters.currency(totalGiven, symbol: symbol),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: AppColors.success,
            ),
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
