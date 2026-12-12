import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/report_service.dart';

class GstReportsScreen extends StatefulWidget {
  const GstReportsScreen({super.key});

  @override
  State<GstReportsScreen> createState() => _GstReportsScreenState();
}

class _GstReportsScreenState extends State<GstReportsScreen> {
  final ReportService _reportService = ReportService();
  bool _isLoading = true;
  GstSummaryReport? _report;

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
      final rep = await _reportService.getGstSummaryReport(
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

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final taxableSales = _report?.totalTaxableSales ?? 0.0;
    final gstCollected = _report?.totalGstCollected ?? 0.0;
    final cgst = _report?.totalCgst ?? 0.0;
    final sgst = _report?.totalSgst ?? 0.0;
    final igst = _report?.totalIgst ?? 0.0;
    final rateWise = _report?.rateWise ?? const [];
    final monthLabel = DateFormat('MMMM yyyy').format(DateTime.now());

    return AppLayout(
      currentRoute: AppRoutes.gstReports,
      title: 'GST Liability & Sales Summary Reports',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Refresh GST Report',
          onPressed: _loadReport,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: _loadReport,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 44),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Reveal(
                index: 0,
                child: _buildRoyalHero(
                  monthLabel: monthLabel,
                  taxableSales: taxableSales,
                  gstCollected: gstCollected,
                  slabCount: rateWise.length,
                  symbol: symbol,
                ),
              ),
              const SizedBox(height: 14),
              _Reveal(
                index: 1,
                child: _buildTaxComponentTiles(
                  context: context,
                  cgst: cgst,
                  sgst: sgst,
                  igst: igst,
                  symbol: symbol,
                ),
              ),
              const SizedBox(height: 14),
              _Reveal(
                index: 2,
                child: _buildSummaryCard(
                  context: context,
                  taxableSales: taxableSales,
                  gstCollected: gstCollected,
                  cgst: cgst,
                  sgst: sgst,
                  igst: igst,
                  symbol: symbol,
                ),
              ),
              const SizedBox(height: 16),
              _Reveal(
                index: 3,
                child: _buildRateWiseCard(
                  context: context,
                  rateWise: rateWise,
                  symbol: symbol,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── royal hero ─────────────────────────────

  Widget _buildRoyalHero({
    required String monthLabel,
    required double taxableSales,
    required double gstCollected,
    required int slabCount,
    required String symbol,
  }) {
    final effectiveRate =
        taxableSales > 0 ? ((gstCollected / taxableSales) * 100) : 0.0;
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
                          Icons.verified_user_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'GST Ledger • $monthLabel',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Eff. ${effectiveRate.toStringAsFixed(1)}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'TOTAL GST COLLECTED (THIS MONTH)',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 11,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _CountUp(
                    value: gstCollected,
                    format: (v) => Formatters.currency(v, symbol: symbol),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'On taxable sales of ${Formatters.currency(taxableSales, symbol: symbol)} this month',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _heroStat(
                          Icons.receipt_long_rounded,
                          'Taxable Sales',
                          Formatters.currency(taxableSales, symbol: symbol),
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.account_balance_rounded,
                          'GST Collected',
                          Formatters.currency(gstCollected, symbol: symbol),
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.layers_rounded,
                          'Slabs',
                          '$slabCount',
                        ),
                      ],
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

  // ───────────────────────────── CGST / SGST / IGST tiles ─────────────────────────────

  Widget _buildTaxComponentTiles({
    required BuildContext context,
    required double cgst,
    required double sgst,
    required double igst,
    required String symbol,
  }) {
    final tiles = <(String, double, IconData, Color)>[
      ('Total CGST', cgst, Icons.call_split_rounded, AppColors.info),
      ('Total SGST', sgst, Icons.account_tree_rounded, AppColors.info),
      ('Total IGST', igst, Icons.swap_horiz_rounded, AppColors.primary),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 660 ? 3 : 1;
        const gap = 12.0;
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in tiles)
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
                              color: t.$4.withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(t.$3, color: t.$4, size: 18),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              t.$1,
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
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          Formatters.currency(t.$2, symbol: symbol),
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: t.$4,
                          ),
                          maxLines: 1,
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

  // ───────────────────────────── monthly summary card ─────────────────────────────

  Widget _buildSummaryCard({
    required BuildContext context,
    required double taxableSales,
    required double gstCollected,
    required double cgst,
    required double sgst,
    required double igst,
    required String symbol,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context, borderAccent: primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.analytics_rounded,
                  color: primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'GST Summary (This Month)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),
          _summaryRow(
            context,
            'Total Taxable Sales:',
            Formatters.currency(taxableSales, symbol: symbol),
          ),
          const SizedBox(height: 10),
          _summaryRow(
            context,
            'Total GST Collected:',
            Formatters.currency(gstCollected, symbol: symbol),
            color: AppColors.success,
            bold: true,
          ),
          const SizedBox(height: 10),
          _summaryRow(
            context,
            'Total CGST:',
            Formatters.currency(cgst, symbol: symbol),
            color: AppColors.info,
          ),
          const SizedBox(height: 10),
          _summaryRow(
            context,
            'Total SGST:',
            Formatters.currency(sgst, symbol: symbol),
            color: AppColors.info,
          ),
          const SizedBox(height: 10),
          _summaryRow(
            context,
            'Total IGST:',
            Formatters.currency(igst, symbol: symbol),
            color: AppColors.info,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '* Note: Operational sales summaries for internal review, not official statutory tax returns.',
              style: TextStyle(
                fontSize: 11.5,
                color: _muted(context),
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── rate-wise GST card ─────────────────────────────

  Widget _buildRateWiseCard({
    required BuildContext context,
    required List<Map<String, dynamic>> rateWise,
    required String symbol,
  }) {
    return Container(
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
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.percent_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Rate-Wise GST Summary',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Taxable value and tax collected across each GST slab.',
                      style: TextStyle(fontSize: 12, color: _muted(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          if (rateWise.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Center(
                child: Text(
                  'No rate-wise transactions recorded.',
                  style: TextStyle(
                    color: _muted(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: rateWise.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = rateWise[index];
                final rateVal =
                (item['gst_rate'] as num? ?? 0).toStringAsFixed(0);
                final taxableVal =
                (item['taxable_val'] as num? ?? 0.0).toDouble();
                final taxVal = (item['tax_val'] as num? ?? 0.0).toDouble();

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 4,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Theme.of(context).colorScheme.primary,
                              Theme.of(context).colorScheme.secondary,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$rateVal%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Taxable Value',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _muted(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              Formatters.currency(taxableVal, symbol: symbol),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Tax Collected',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: _muted(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            Formatters.currency(taxVal, symbol: symbol),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _summaryRow(
      BuildContext context,
      String label,
      String value, {
        Color? color,
        bool bold = false,
      }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14.5,
              color: _muted(context),
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            color: color ?? Theme.of(context).textTheme.bodyLarge?.color,
          ),
        ),
      ],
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
