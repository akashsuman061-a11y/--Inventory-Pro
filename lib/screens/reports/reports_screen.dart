import 'dart:io';
import 'dart:math' as math;

import 'package:csv/csv.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';
import '../../providers/auth_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/report_service.dart';

const List<Color> _chartPalette = [
  Color(0xFF2563EB),
  Color(0xFF10B981),
  Color(0xFF0EA5E9),
  Color(0xFF6366F1),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF14B8A6),
  Color(0xFFEF4444),
];

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late int _tabCount;

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    _tabCount = auth.isAdmin ? 6 : 3;
    _tabController = TabController(length: _tabCount, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ───────────────────────────── 2026 style helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : AppColors.textMuted;
  Color _gridColor(BuildContext c) =>
      _isDark(c) ? Colors.white12 : Colors.black.withValues(alpha: 0.08);

  BoxDecoration _cardDeco(BuildContext c, {Color? borderAccent}) {
    final dark = _isDark(c);
    final primary = Theme.of(c).colorScheme.primary;
    return BoxDecoration(
      color: Theme.of(c).cardColor,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: borderAccent != null
            ? borderAccent.withValues(alpha: 0.32)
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

  Widget _sectionHeader(
    IconData icon,
    String title,
    String subtitle,
    Color color, {
    Widget? trailing,
  }) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: _muted(context)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  Widget _emptyState(IconData icon, String message) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 20),
      decoration: _cardDeco(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.09),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 34, color: primary),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _muted(context),
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _compact(double v) {
    String t(double x, String suffix) =>
        '${x.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}$suffix';
    final a = v.abs();
    if (a >= 10000000) return t(v / 10000000, 'Cr');
    if (a >= 100000) return t(v / 100000, 'L');
    if (a >= 1000) return t(v / 1000, 'K');
    return v.toStringAsFixed(0);
  }

  Future<void> _pickCustomDateRange(ReportProvider report) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2032),
      initialDateRange: DateTimeRange(
        start: report.startDate,
        end: report.endDate,
      ),
    );
    if (picked != null) {
      report.setDateFilter(
        DateFilterType.custom,
        customStart: picked.start,
        customEnd: picked.end,
      );
    }
  }

  // ───────────────────────────── Multi-Section Executive PDF & Real CSV Export ─────────────────────────────

  Future<void> _exportPdf(
    BuildContext context,
    ReportProvider report,
    SettingsProvider settings,
  ) async {
    final pdf = pw.Document();
    final metrics = report.metrics;
    final gst = report.gstSummary;
    final exp = report.expenseAnalytics;
    final currency =
        settings.currencySymbol == '₹' ? 'Rs. ' : settings.currencySymbol;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (pw.Context ctx) {
          return [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      settings.businessName,
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900,
                      ),
                    ),
                    if (settings.businessAddress.isNotEmpty)
                      pw.Text(
                        settings.businessAddress,
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                    if (settings.businessPhone.isNotEmpty)
                      pw.Text(
                        'Phone: ${settings.businessPhone}',
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                    if (settings.businessGst.isNotEmpty)
                      pw.Text(
                        'GSTIN: ${settings.businessGst}',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'BUSINESS ANALYTICS REPORT',
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue800,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Period: ${DateFormat('yyyy-MM-dd').format(report.startDate)} to ${DateFormat('yyyy-MM-dd').format(report.endDate)}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      'Generated: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Divider(thickness: 1, color: PdfColors.blue900),
            pw.SizedBox(height: 14),
            pw.Text(
              '1. Executive Financial Summary',
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blue800,
              ),
            ),
            pw.SizedBox(height: 8),
            if (metrics != null) ...[
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  children: [
                    _pdfRow(
                      'Total Sales Revenue (${metrics.salesTxCount} bills):',
                      '$currency${metrics.salesTotal.toStringAsFixed(2)}',
                      PdfColors.green800,
                    ),
                    _pdfRow(
                      '  • Retail Sales (${metrics.retailTxCount} bills):',
                      '$currency${metrics.retailSalesTotal.toStringAsFixed(2)}',
                      PdfColors.blue800,
                    ),
                    _pdfRow(
                      '  • Wholesale Sales (${metrics.wholesaleTxCount} bills):',
                      '$currency${metrics.wholesaleSalesTotal.toStringAsFixed(2)}',
                      PdfColors.purple800,
                    ),
                    _pdfRow(
                      'Cost of Goods Sold (COGS):',
                      '$currency${metrics.cogs.toStringAsFixed(2)}',
                      PdfColors.orange800,
                    ),
                    _pdfRow(
                      'Operating Expenses:',
                      '$currency${metrics.expensesTotal.toStringAsFixed(2)}',
                      PdfColors.red800,
                    ),
                    _pdfRow(
                      'Customer Receivables (Udhaar):',
                      '$currency${metrics.customerOutstanding.toStringAsFixed(2)}',
                      PdfColors.black,
                    ),
                    _pdfRow(
                      'Supplier Payables:',
                      '$currency${metrics.supplierOutstanding.toStringAsFixed(2)}',
                      PdfColors.black,
                    ),
                    _pdfRow(
                      'Cash in Hand:',
                      '$currency${metrics.cashBalance.toStringAsFixed(2)}',
                      PdfColors.blue800,
                    ),
                    pw.Divider(),
                    _pdfRow(
                      'Net Profit / Loss:',
                      '$currency${metrics.netProfit.toStringAsFixed(2)}',
                      metrics.netProfit >= 0
                          ? PdfColors.green800
                          : PdfColors.red800,
                      bold: true,
                    ),
                  ],
                ),
              ),
            ],
            pw.SizedBox(height: 18),
            pw.Text(
              '2. Top Performing Products',
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blue800,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headers: ['Product Name', 'SKU', 'Qty Sold', 'Revenue', 'Profit'],
              data: report.topProducts.map((p) {
                return [
                  p.productName,
                  p.sku,
                  p.totalQuantity.toStringAsFixed(0),
                  '$currency${p.totalRevenue.toStringAsFixed(2)}',
                  '$currency${p.totalProfit.toStringAsFixed(2)}',
                ];
              }).toList(),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 9.5,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.blue800,
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellAlignment: pw.Alignment.centerLeft,
            ),
            if (exp != null && exp.categoryBreakdown.isNotEmpty) ...[
              pw.SizedBox(height: 18),
              pw.Text(
                '3. Expense Breakdown by Category',
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue800,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.TableHelper.fromTextArray(
                headers: ['Category', 'Entries', 'Total Amount'],
                data: exp.categoryBreakdown
                    .map((c) => [
                          c.categoryName,
                          '${c.count}',
                          '$currency${c.amount.toStringAsFixed(2)}',
                        ])
                    .toList(),
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                  fontSize: 9.5,
                ),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.blue800,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
              ),
            ],
            if (report.staffPerformance.isNotEmpty) ...[
              pw.SizedBox(height: 18),
              pw.Text(
                '4. Staff Performance Summary',
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue800,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.TableHelper.fromTextArray(
                headers: ['Staff Member', 'Bills', 'Total Sales'],
                data: report.staffPerformance
                    .map((s) => [
                          s.staffName,
                          '${s.salesCount}',
                          '$currency${s.totalSalesAmount.toStringAsFixed(2)}',
                        ])
                    .toList(),
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                  fontSize: 9.5,
                ),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.blue800,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
              ),
            ],
            if (gst != null) ...[
              pw.SizedBox(height: 18),
              pw.Text(
                '5. GST & Tax Summary',
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue800,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  children: [
                    _pdfRow(
                      'Total Taxable Sales:',
                      '$currency${gst.totalTaxableSales.toStringAsFixed(2)}',
                      PdfColors.black,
                    ),
                    _pdfRow(
                      'CGST / SGST / IGST:',
                      '$currency${gst.totalCgst.toStringAsFixed(2)} / $currency${gst.totalSgst.toStringAsFixed(2)} / $currency${gst.totalIgst.toStringAsFixed(2)}',
                      PdfColors.blue800,
                    ),
                    _pdfRow(
                      'Total GST Collected:',
                      '$currency${gst.totalGstCollected.toStringAsFixed(2)}',
                      PdfColors.green800,
                      bold: true,
                    ),
                  ],
                ),
              ),
            ],
          ];
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (_) => pdf.save());
  }

  pw.Widget _pdfRow(String label, String val, PdfColor color,
      {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              fontSize: 10,
            ),
          ),
          pw.Text(
            val,
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: color,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCsv(
    BuildContext context,
    ReportProvider report,
    SettingsProvider settings,
  ) async {
    final m = report.metrics;
    final gst = report.gstSummary;
    final exp = report.expenseAnalytics;
    final List<List<dynamic>> rows = [];

    rows.add([
      'StockMaster Pro Business Report',
      settings.businessName,
      'Period: ${DateFormat('yyyy-MM-dd').format(report.startDate)} to ${DateFormat('yyyy-MM-dd').format(report.endDate)}',
    ]);
    rows.add([]);

    if (m != null) {
      rows.add(['EXECUTIVE FINANCIAL SUMMARY']);
      rows.add(['Metric', 'Value']);
      rows.add(['Total Sales Revenue', m.salesTotal.toStringAsFixed(2)]);
      rows.add(['Bills Count', m.salesTxCount]);
      rows.add(['Average Bill Value', m.avgBillValue.toStringAsFixed(2)]);
      rows.add(['COGS', m.cogs.toStringAsFixed(2)]);
      rows.add(['Operating Expenses', m.expensesTotal.toStringAsFixed(2)]);
      rows.add(['Net Profit / Loss', m.netProfit.toStringAsFixed(2)]);
      rows.add(['Customer Receivables', m.customerOutstanding.toStringAsFixed(2)]);
      rows.add(['Supplier Payables', m.supplierOutstanding.toStringAsFixed(2)]);
      rows.add(['Cash Balance', m.cashBalance.toStringAsFixed(2)]);
      rows.add(['Total Stock Valuation', m.totalStockValue.toStringAsFixed(2)]);
      rows.add([]);
    }

    rows.add(['TOP PERFORMING PRODUCTS']);
    rows.add([
      'Product Name',
      'SKU',
      'Quantity Sold',
      'Total Revenue',
      'Total Profit',
    ]);
    for (final p in report.topProducts) {
      rows.add([
        p.productName,
        p.sku,
        p.totalQuantity,
        p.totalRevenue.toStringAsFixed(2),
        p.totalProfit.toStringAsFixed(2),
      ]);
    }
    rows.add([]);

    if (exp != null && exp.categoryBreakdown.isNotEmpty) {
      rows.add(['EXPENSES BY CATEGORY']);
      rows.add(['Category', 'Transactions', 'Total Amount']);
      for (final c in exp.categoryBreakdown) {
        rows.add([c.categoryName, c.count, c.amount.toStringAsFixed(2)]);
      }
      rows.add([]);
    }

    if (report.staffPerformance.isNotEmpty) {
      rows.add(['STAFF PERFORMANCE']);
      rows.add(['Staff ID', 'Name', 'Bills', 'Total Sales']);
      for (final s in report.staffPerformance) {
        rows.add([
          s.staffId,
          s.staffName,
          s.salesCount,
          s.totalSalesAmount.toStringAsFixed(2),
        ]);
      }
      rows.add([]);
    }

    if (gst != null) {
      rows.add(['GST SUMMARY']);
      rows.add(['Taxable Sales', gst.totalTaxableSales.toStringAsFixed(2)]);
      rows.add(['Total GST Collected', gst.totalGstCollected.toStringAsFixed(2)]);
      rows.add(['CGST', gst.totalCgst.toStringAsFixed(2)]);
      rows.add(['SGST', gst.totalSgst.toStringAsFixed(2)]);
      rows.add(['IGST', gst.totalIgst.toStringAsFixed(2)]);
    }

    final csvData = const ListToCsvConverter().convert(rows);
    String? savedPath;

    if (!kIsWeb) {
      try {
        Directory? dir;
        try {
          dir = await getDownloadsDirectory();
        } catch (_) {}
        dir ??= await getApplicationDocumentsDirectory();
        final fileName =
            'stockmaster_report_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv';
        final file = File('${dir.path}${Platform.pathSeparator}$fileName');
        await file.writeAsString(csvData);
        savedPath = file.path;
      } catch (_) {}
    }

    await Clipboard.setData(ClipboardData(text: csvData));

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          savedPath != null
              ? 'CSV saved to $savedPath (and copied to clipboard)'
              : 'Full Business CSV copied to clipboard!',
        ),
        backgroundColor: AppColors.success,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reportProvider = Provider.of<ReportProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final auth = Provider.of<AuthProvider>(context);
    final symbol = settings.currencySymbol;
    final isAdmin = auth.isAdmin;

    final tabDefs = <_TabItem>[
      if (isAdmin)
        const _TabItem(
          label: 'Financials & P&L',
          icon: Icons.account_balance_rounded,
        ),
      const _TabItem(
        label: 'Sales Analytics',
        icon: Icons.trending_up_rounded,
      ),
      const _TabItem(
        label: 'Inventory Valuation',
        icon: Icons.inventory_2_rounded,
      ),
      const _TabItem(
        label: 'Expenses',
        icon: Icons.receipt_long_rounded,
      ),
      if (isAdmin)
        const _TabItem(
          label: 'Staff Performance',
          icon: Icons.badge_rounded,
        ),
      const _TabItem(
        label: 'GST & Tax Summary',
        icon: Icons.verified_user_rounded,
      ),
    ];

    return AppLayout(
      currentRoute: AppRoutes.reports,
      title: 'Business Analytics & Reports',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Refresh Reports',
          onPressed: () => reportProvider.loadDashboardData(),
        ),
        IconButton(
          icon: const Icon(Icons.picture_as_pdf_rounded),
          tooltip: 'Export PDF Report',
          onPressed: () => _exportPdf(context, reportProvider, settings),
        ),
        IconButton(
          icon: const Icon(Icons.table_chart_rounded),
          tooltip: 'Export CSV',
          onPressed: () => _exportCsv(context, reportProvider, settings),
        ),
      ],
      body: RefreshIndicator(
        onRefresh: () async => reportProvider.loadDashboardData(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Reveal(
                index: 0,
                child: _buildPrimaryHero(
                  context,
                  reportProvider,
                  settings,
                  symbol,
                  isAdmin,
                ),
              ),
              const SizedBox(height: 14),
              _Reveal(
                index: 1,
                child: _buildDateFilterCard(context, reportProvider),
              ),
              const SizedBox(height: 14),
              _Reveal(
                index: 2,
                child: _buildExportBar(context, reportProvider, settings),
              ),
              const SizedBox(height: 16),
              _Reveal(
                index: 3,
                child: _buildTabStrip(tabDefs),
              ),
              const SizedBox(height: 16),
              reportProvider.isLoading
                  ? Container(
                      height: 240,
                      decoration: _cardDeco(context),
                      child: const Center(child: CircularProgressIndicator()),
                    )
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.025),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(_tabController.index),
                        child: _buildActiveTab(
                          reportProvider,
                          symbol,
                          isAdmin,
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── 2026 Primary Hero Banner ─────────────────────────────

  Widget _buildPrimaryHero(
    BuildContext context,
    ReportProvider report,
    SettingsProvider settings,
    String symbol,
    bool isAdmin,
  ) {
    final m = report.metrics;
    final sales = m?.salesTotal ?? 0.0;
    final netProfit = m?.netProfit ?? 0.0;
    final expensesAndCogs = (m?.cogs ?? 0.0) + (m?.expensesTotal ?? 0.0);
    final marginPct =
        sales > 0 ? ((netProfit / sales) * 100).clamp(-100.0, 100.0) : 0.0;
    final positiveMargin = marginPct >= 0;
    final growth = m?.salesGrowthPercent ?? 0.0;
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
                  final wide = c.maxWidth >= 600;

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
                              Icons.analytics_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              settings.businessName.isNotEmpty
                                  ? '${settings.businessName} • Intelligence'
                                  : 'Primary Business Intelligence',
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
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${DateFormat('dd MMM yyyy').format(report.startDate)} – ${DateFormat('dd MMM yyyy').format(report.endDate)}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: (growth >= 0
                                      ? AppColors.success
                                      : AppColors.danger)
                                  .withValues(alpha: 0.30),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${growth >= 0 ? '+' : ''}${growth.toStringAsFixed(1)}% vs prev',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        isAdmin ? 'NET PROFIT / SURPLUS' : 'TOTAL SALES REVENUE',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 11,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      _CountUp(
                        value: isAdmin ? netProfit : sales,
                        format: (v) => Formatters.currency(v, symbol: symbol),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isAdmin
                            ? (netProfit >= 0
                                ? 'Healthy surplus remaining after COGS & operating costs'
                                : 'Net deficit in selected period — review costs & margins')
                            : 'Gross sales recorded across selected date range',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.82),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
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
                        end: (marginPct.abs() / 100).clamp(0.0, 1.0),
                      ),
                      duration: const Duration(milliseconds: 1100),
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
                              color: positiveMargin
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFFFB7185),
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${marginPct.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                'margin',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );

                  final statsStrip = Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Row(
                      children: [
                        _heroStat(
                          Icons.payments_rounded,
                          'Sales',
                          Formatters.currency(sales, symbol: symbol),
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.account_balance_wallet_rounded,
                          'Costs',
                          Formatters.currency(expensesAndCogs, symbol: symbol),
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.inventory_2_rounded,
                          'Stock Value',
                          Formatters.currency(
                            m?.totalStockValue ?? 0.0,
                            symbol: symbol,
                          ),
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
                                const SizedBox(width: 22),
                                ring,
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                left,
                                const SizedBox(height: 18),
                                Center(child: ring),
                              ],
                            ),
                      const SizedBox(height: 18),
                      statsStrip,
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

  // ───────────────────────────── date filter card ─────────────────────────────

  Widget _buildDateFilterCard(BuildContext context, ReportProvider report) {
    final primary = Theme.of(context).colorScheme.primary;
    final customSelected = report.selectedFilter == DateFilterType.custom;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.date_range_rounded,
                  color: primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Reporting Period',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${DateFormat('dd MMM yyyy').format(report.startDate)} - ${DateFormat('dd MMM yyyy').format(report.endDate)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: primary,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip(report, DateFilterType.today, 'Today'),
                _filterChip(report, DateFilterType.yesterday, 'Yesterday'),
                _filterChip(report, DateFilterType.thisWeek, 'This Week'),
                _filterChip(report, DateFilterType.lastWeek, 'Last Week'),
                _filterChip(report, DateFilterType.last7Days, 'Last 7 Days'),
                _filterChip(report, DateFilterType.last30Days, 'Last 30 Days'),
                _filterChip(report, DateFilterType.thisMonth, 'This Month'),
                _filterChip(report, DateFilterType.lastMonth, 'Last Month'),
                _filterChip(report, DateFilterType.thisYear, 'This Year'),
                _filterChip(report, DateFilterType.lastYear, 'Last Year'),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: ChoiceChip(
                    avatar: Icon(
                      Icons.calendar_month_rounded,
                      size: 15,
                      color: customSelected ? Colors.white : primary,
                    ),
                    label: const Text('Custom Range'),
                    selected: customSelected,
                    showCheckmark: false,
                    selectedColor: primary,
                    backgroundColor: _isDark(context)
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF1F5F9),
                    shape: const StadiumBorder(),
                    side: BorderSide(
                      color: customSelected ? primary : AppColors.border,
                    ),
                    labelStyle: TextStyle(
                      color: customSelected ? Colors.white : _muted(context),
                      fontWeight:
                          customSelected ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) => _pickCustomDateRange(report),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(ReportProvider report, DateFilterType filter, String label) {
    final isSelected = report.selectedFilter == filter;
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        selectedColor: primary,
        backgroundColor: _isDark(context)
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFF1F5F9),
        shape: const StadiumBorder(),
        side: BorderSide(
          color: isSelected
              ? primary
              : (_isDark(context) ? Colors.white12 : AppColors.border),
        ),
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : _muted(context),
          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          fontSize: 12.5,
        ),
        onSelected: (selected) {
          if (selected) report.setDateFilter(filter);
        },
      ),
    );
  }

  // ───────────────────────────── export & quick actions bar ─────────────────────────────

  Widget _buildExportBar(
    BuildContext context,
    ReportProvider report,
    SettingsProvider settings,
  ) {
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 520;
        final cards = [
          _quickActionTile(
            title: 'Export Executive PDF',
            subtitle: 'P&L, products, expenses, staff & GST',
            icon: Icons.picture_as_pdf_rounded,
            color: AppColors.danger,
            onTap: () => _exportPdf(context, report, settings),
          ),
          _quickActionTile(
            title: 'Export Full CSV',
            subtitle: 'Saves file + copies spreadsheet data',
            icon: Icons.table_chart_rounded,
            color: AppColors.success,
            onTap: () => _exportCsv(context, report, settings),
          ),
        ];

        if (narrow) {
          return Column(
            children: [
              cards[0],
              const SizedBox(height: 10),
              cards[1],
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ],
        );
      },
    );
  }

  Widget _quickActionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: color,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 11.5, color: _muted(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: color.withValues(alpha: 0.75),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── 2026 pill tab strip ─────────────────────────────

  Widget _buildTabStrip(List<_TabItem> tabs) {
    final dark = _isDark(context);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: dark
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFE8EEF8),
        borderRadius: BorderRadius.circular(18),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (int i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              _tabButton(i, tabs[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tabButton(int index, _TabItem item) {
    final selected = _tabController.index == index;
    final primary = Theme.of(context).colorScheme.primary;
    final accent = Theme.of(context).colorScheme.secondary;

    return GestureDetector(
      onTap: () {
        _tabController.animateTo(index);
        setState(() {});
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 15),
        decoration: BoxDecoration(
          gradient: selected ? LinearGradient(colors: [primary, accent]) : null,
          borderRadius: BorderRadius.circular(13),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              item.icon,
              size: 16,
              color: selected ? Colors.white : _muted(context),
            ),
            const SizedBox(width: 7),
            Text(
              item.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : _muted(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── tab router ─────────────────────────────

  Widget _buildActiveTab(
    ReportProvider report,
    String symbol,
    bool isAdmin,
  ) {
    final idx = _tabController.index;
    if (isAdmin) {
      switch (idx) {
        case 0:
          return _buildFinancialsTab(report, symbol);
        case 1:
          return _buildSalesTab(report, symbol);
        case 2:
          return _buildInventoryTab(report, symbol);
        case 3:
          return _buildExpensesTab(report, symbol);
        case 4:
          return _buildStaffTab(report, symbol);
        case 5:
          return _buildGstTab(report, symbol);
        default:
          return _buildFinancialsTab(report, symbol);
      }
    } else {
      switch (idx) {
        case 0:
          return _buildSalesTab(report, symbol);
        case 1:
          return _buildInventoryTab(report, symbol);
        case 2:
          return _buildExpensesTab(report, symbol);
        default:
          return _buildSalesTab(report, symbol);
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 1: FINANCIALS & P&L (Bento KPIs + P&L Bar Chart + Ledger Breakdown)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildFinancialsTab(ReportProvider report, String symbol) {
    final m = report.metrics;
    if (m == null) {
      return _emptyState(
          Icons.analytics_outlined, 'No financial data available.');
    }

    final primary = Theme.of(context).colorScheme.primary;
    final desktop = Responsive.isDesktop(context);
    final grossProfit = m.salesTotal - m.cogs;
    final grossMarginPct =
        m.salesTotal > 0 ? (grossProfit / m.salesTotal) * 100 : 0.0;
    final netMarginPct =
        m.salesTotal > 0 ? (m.netProfit / m.salesTotal) * 100 : 0.0;

    final chartItems = <_BarMetric>[
      _BarMetric('Sales', m.salesTotal, primary),
      _BarMetric('COGS', m.cogs, AppColors.warning),
      _BarMetric('Purchases', m.purchasesTotal, const Color(0xFF6366F1)),
      _BarMetric('Expenses', m.expensesTotal, AppColors.danger),
      _BarMetric(
        'Net Profit',
        math.max(0.0, m.netProfit),
        m.netProfit >= 0 ? AppColors.success : AppColors.danger,
      ),
    ];

    final maxVal = chartItems.fold<double>(
        0.0, (prev, el) => math.max(prev, el.value));
    final chartMax = maxVal <= 0 ? 100.0 : maxVal * 1.25;

    final liquidityCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.account_balance_rounded,
            'Liquidity & Khata Position',
            'Live receivables, supplier payables, purchases, and cash in hand.',
            primary,
            trailing: _pill('ADMIN P&L', primary),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth >= 680 ? 4 : (c.maxWidth >= 420 ? 2 : 1);
              const gap = 10.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              final boxes = [
                _miniStatBox(
                  title: 'To Receive (Udhaar)',
                  value: Formatters.currency(m.customerOutstanding,
                      symbol: symbol),
                  icon: Icons.call_received_rounded,
                  color: AppColors.success,
                  subtitle: 'Customer dues',
                ),
                _miniStatBox(
                  title: 'To Pay (Suppliers)',
                  value: Formatters.currency(m.supplierOutstanding,
                      symbol: symbol),
                  icon: Icons.call_made_rounded,
                  color: AppColors.danger,
                  subtitle: 'Vendor payables',
                ),
                _miniStatBox(
                  title: 'Cash in Hand',
                  value: Formatters.currency(m.cashBalance, symbol: symbol),
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.info,
                  subtitle: 'Cash book balance',
                ),
                _miniStatBox(
                  title: 'Period Purchases',
                  value:
                      Formatters.currency(m.purchasesTotal, symbol: symbol),
                  icon: Icons.shopping_bag_rounded,
                  color: const Color(0xFF6366F1),
                  subtitle: 'Stock procured',
                ),
              ];
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final b in boxes) SizedBox(width: w, child: b),
                ],
              );
            },
          ),
        ],
      ),
    );

    final barChartCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.bar_chart_rounded,
            'Revenue vs Cost Breakdown',
            'Visual comparison of sales, COGS, purchases, expenses & net profit.',
            primary,
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 230,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: chartMax,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: chartMax / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: _gridColor(context),
                    strokeWidth: 1,
                    dashArray: [5, 5],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: chartMax / 4,
                      getTitlesWidget: (v, _) => Text(
                        _compact(v),
                        style: TextStyle(fontSize: 10, color: _muted(context)),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (v, _) {
                        final idx = v.toInt();
                        if (idx < 0 || idx >= chartItems.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            chartItems[idx].label,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _muted(context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.secondary,
                    getTooltipItem: (group, _, rod, __) => BarTooltipItem(
                      '${chartItems[group.x].label}\n',
                      const TextStyle(color: Colors.white70, fontSize: 11),
                      children: [
                        TextSpan(
                          text: Formatters.currency(rod.toY, symbol: symbol),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                barGroups: [
                  for (int i = 0; i < chartItems.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: chartItems[i].value,
                          width: 26,
                          color: chartItems[i].color,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(8)),
                          backDrawRodData: BackgroundBarChartRodData(
                            show: true,
                            toY: chartMax,
                            color: chartItems[i].color.withValues(alpha: 0.08),
                          ),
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

    final statementCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context, borderAccent: primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.receipt_long_rounded,
            'Profit & Loss Statement',
            'Detailed period accounting & margin efficiency.',
            AppColors.success,
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 6),
          _metricRow(
            'Gross Sales Revenue (${m.salesTxCount} bills)',
            Formatters.currency(m.salesTotal, symbol: symbol),
            color: primary,
            isBold: true,
          ),
          _metricRow(
            '  • Retail Sales (${m.retailTxCount} bills)',
            Formatters.currency(m.retailSalesTotal, symbol: symbol),
            color: AppColors.info,
          ),
          _metricRow(
            '  • Wholesale Sales (${m.wholesaleTxCount} bills)',
            Formatters.currency(m.wholesaleSalesTotal, symbol: symbol),
            color: Colors.purple,
          ),
          _metricRow(
            'Cost of Goods Sold (COGS)',
            '- ${Formatters.currency(m.cogs, symbol: symbol)}',
            color: AppColors.warning,
          ),
          _metricRow(
            'Gross Profit (${grossMarginPct.toStringAsFixed(1)}%)',
            Formatters.currency(grossProfit, symbol: symbol),
            color: grossProfit >= 0 ? AppColors.success : AppColors.danger,
            isBold: true,
          ),
          _metricRow(
            'Operating Expenses',
            '- ${Formatters.currency(m.expensesTotal, symbol: symbol)}',
            color: AppColors.danger,
          ),
          const Divider(height: 20),
          _metricRow(
            'Net Business Profit / Surplus',
            Formatters.currency(m.netProfit, symbol: symbol),
            color: m.netProfit >= 0 ? AppColors.success : AppColors.danger,
            isBold: true,
            fontSize: 16.5,
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                  begin: 0, end: (netMarginPct / 100).clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                backgroundColor: primary.withValues(alpha: 0.12),
                color: m.netProfit >= 0 ? AppColors.success : AppColors.danger,
                minHeight: 8,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Net Margin: ${netMarginPct.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: _muted(context),
                ),
              ),
              Text(
                'Avg Bill: ${Formatters.currency(m.avgBillValue, symbol: symbol)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  color: primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        liquidityCard,
        const SizedBox(height: 14),
        if (desktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: barChartCard),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: statementCard),
            ],
          )
        else ...[
          barChartCard,
          const SizedBox(height: 14),
          statementCard,
        ],
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 2: SALES ANALYTICS (Trend LineChart + Payment Donut + Top Products)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildSalesTab(ReportProvider report, String symbol) {
    final m = report.metrics;
    final primary = Theme.of(context).colorScheme.primary;
    final desktop = Responsive.isDesktop(context);
    final trend = report.salesTrend;
    final payments = report.paymentBreakdown;

    final spots = <FlSpot>[
      for (var i = 0; i < trend.length; i++)
        FlSpot(i.toDouble(), trend[i].amount.toDouble()),
    ];
    final maxV = spots.fold<double>(0, (a, s) => math.max(a, s.y));
    final chartMax = maxV <= 0 ? 1.0 : maxV * 1.2;
    final step = math.max(1, (spots.length / 6).ceil()).toDouble();
    final payTotal =
        payments.fold<double>(0, (sum, p) => sum + p.amount.toDouble());
    final maxProdRev = report.topProducts
        .fold<double>(0, (prev, p) => math.max(prev, p.totalRevenue));

    final trendCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.show_chart_rounded,
            'Sales Revenue Trend',
            'Daily billing trajectory across the selected reporting window.',
            primary,
            trailing: _pill('${m?.salesTxCount ?? 0} Bills', primary),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 220,
            child: spots.isEmpty
                ? Center(
                    child: Text(
                      'No sales data in selected period.',
                      style: TextStyle(color: _muted(context)),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: spots.length > 1
                          ? (spots.length - 1).toDouble()
                          : 1,
                      minY: 0,
                      maxY: chartMax,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: chartMax / 4,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: _gridColor(context),
                          strokeWidth: 1,
                          dashArray: [5, 5],
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 44,
                            interval: chartMax / 4,
                            getTitlesWidget: (v, _) => Text(
                              _compact(v),
                              style: TextStyle(
                                  fontSize: 10, color: _muted(context)),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                            interval: step,
                            getTitlesWidget: (v, _) {
                              final i = v.toInt();
                              if (i < 0 || i >= trend.length) {
                                return const SizedBox.shrink();
                              }
                              final lbl = trend[i].label;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  lbl.length >= 10 ? lbl.substring(5) : lbl,
                                  style: TextStyle(
                                      fontSize: 10, color: _muted(context)),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => AppColors.secondary,
                          getTooltipItems: (touched) => touched.map((t) {
                            final idx = t.x
                                .toInt()
                                .clamp(0, trend.length - 1)
                                .toInt();
                            return LineTooltipItem(
                              '${trend[idx].label}\n',
                              const TextStyle(
                                  color: Colors.white70, fontSize: 11),
                              children: [
                                TextSpan(
                                  text: Formatters.currency(t.y,
                                      symbol: symbol),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          curveSmoothness: 0.28,
                          preventCurveOverShooting: true,
                          barWidth: 3.5,
                          isStrokeCapRound: true,
                          gradient: LinearGradient(
                            colors: [primary, AppColors.accent],
                          ),
                          dotData: FlDotData(show: spots.length <= 14),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                primary.withValues(alpha: 0.24),
                                primary.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );

    final paymentDonutCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.pie_chart_rounded,
            'Payment Mode Split',
            'Cash, UPI, Card & other settlement shares.',
            const Color(0xFF6366F1),
          ),
          const SizedBox(height: 16),
          if (payments.isEmpty || payTotal <= 0)
            SizedBox(
              height: 180,
              child: Center(
                child: Text(
                  'No payment transactions recorded.',
                  style: TextStyle(color: _muted(context)),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 165,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 3,
                      centerSpaceRadius: 48,
                      startDegreeOffset: -90,
                      sections: [
                        for (int i = 0; i < payments.length; i++)
                          PieChartSectionData(
                            value: math.max(payments[i].amount, 0.001),
                            color: _chartPalette[i % _chartPalette.length],
                            radius: 22,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Collected',
                          style: TextStyle(
                              fontSize: 11, color: _muted(context))),
                      Text(
                        '$symbol${_compact(payTotal)}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (int i = 0; i < payments.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _chartPalette[i % _chartPalette.length],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        payments[i].method,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    Text(
                      '${payments[i].percentage.toStringAsFixed(0)}% • ${Formatters.currency(payments[i].amount, symbol: symbol)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: _muted(context),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 600 ? 3 : 1;
            const gap = 12.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            final cards = [
              _miniStatBox(
                title: 'Cash Collected',
                value: Formatters.currency(m?.cashCollection ?? 0.0,
                    symbol: symbol),
                icon: Icons.payments_rounded,
                color: AppColors.success,
                subtitle: 'Physical drawer inflow',
              ),
              _miniStatBox(
                title: 'Digital / UPI Collected',
                value: Formatters.currency(m?.digitalCollection ?? 0.0,
                    symbol: symbol),
                icon: Icons.qr_code_2_rounded,
                color: AppColors.info,
                subtitle: 'Cards & online settlements',
              ),
              _miniStatBox(
                title: 'Average Bill Value',
                value: Formatters.currency(m?.avgBillValue ?? 0.0,
                    symbol: symbol),
                icon: Icons.receipt_rounded,
                color: primary,
                subtitle: '${m?.salesTxCount ?? 0} completed bills',
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in cards) SizedBox(width: w, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        if (desktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: trendCard),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: paymentDonutCard),
            ],
          )
        else ...[
          trendCard,
          const SizedBox(height: 14),
          paymentDonutCard,
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _cardDeco(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionHeader(
                Icons.emoji_events_rounded,
                'Top Performing Products Leaderboard',
                'Revenue, units sold, and net profit contribution per SKU.',
                AppColors.warning,
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              if (report.topProducts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'No product sales recorded for this period.',
                      style: TextStyle(color: _muted(context)),
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: report.topProducts.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final p = report.topProducts[index];
                    final ratio = maxProdRev > 0
                        ? (p.totalRevenue / maxProdRev).clamp(0.0, 1.0)
                        : 0.0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '#${index + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: primary,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.productName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'SKU: ${p.sku} • ${p.totalQuantity.toStringAsFixed(0)} sold • Profit ${Formatters.currency(p.totalProfit, symbol: symbol)}',
                                  style: TextStyle(
                                      fontSize: 11.5, color: _muted(context)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 6,
                                    color: primary,
                                    backgroundColor:
                                        primary.withValues(alpha: 0.12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            Formatters.currency(p.totalRevenue, symbol: symbol),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: AppColors.success,
                              fontSize: 14,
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
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 3: INVENTORY VALUATION (Stock Health + Category Shares + Slow Moving)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildInventoryTab(ReportProvider report, String symbol) {
    final m = report.metrics;
    final primary = Theme.of(context).colorScheme.primary;
    final desktop = Responsive.isDesktop(context);
    final totalStockVal = report.categoryDistribution
        .fold<double>(0.0, (sum, c) => sum + c.stockValue);

    final categoryCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.category_rounded,
            'Category Stock Valuation',
            'Capital locked and unit counts across each product category.',
            primary,
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          if (report.categoryDistribution.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No category stock distribution available.',
                  style: TextStyle(color: _muted(context)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: report.categoryDistribution.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final cat = report.categoryDistribution[index];
                final share = totalStockVal > 0
                    ? (cat.stockValue / totalStockVal).clamp(0.0, 1.0)
                    : 0.0;
                final barColor = _chartPalette[index % _chartPalette.length];

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: barColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(Icons.category_rounded,
                            color: barColor, size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cat.categoryName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${cat.count} SKUs • ${cat.totalQuantity.toStringAsFixed(0)} Units (${(share * 100).toStringAsFixed(1)}%)',
                              style: TextStyle(
                                  fontSize: 11.5, color: _muted(context)),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: share,
                                minHeight: 6,
                                color: barColor,
                                backgroundColor: barColor.withValues(alpha: 0.12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        Formatters.currency(cat.stockValue, symbol: symbol),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: barColor,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );

    final slowMovingCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.hourglass_bottom_rounded,
            'Slow-Moving Stock Watchlist',
            'In-stock items with oldest or zero recent sales activity.',
            AppColors.warning,
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          if (report.slowMovingProducts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'All stocked items are moving well.',
                  style: TextStyle(color: _muted(context)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: report.slowMovingProducts.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = report.slowMovingProducts[index];
                final lastSold = item.lastSoldDate == null
                    ? 'Never sold'
                    : 'Last sold: ${item.lastSoldDate!.substring(0, math.min(10, item.lastSoldDate!.length))}';
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  leading: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.inventory_rounded,
                        color: AppColors.warning, size: 18),
                  ),
                  title: Text(
                    item.productName,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    '${item.categoryName} • $lastSold',
                    style: TextStyle(fontSize: 11.5, color: _muted(context)),
                  ),
                  trailing: _pill(
                    '${item.currentStock.toStringAsFixed(0)} in stock',
                    AppColors.warning,
                  ),
                );
              },
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 700 ? 4 : (c.maxWidth >= 420 ? 2 : 1);
            const gap = 10.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            final cards = [
              _miniStatBox(
                title: 'Total Stock Value',
                value: Formatters.currency(m?.totalStockValue ?? 0.0,
                    symbol: symbol),
                icon: Icons.warehouse_rounded,
                color: primary,
                subtitle: '${m?.totalProducts ?? 0} active SKUs',
              ),
              _miniStatBox(
                title: 'Healthy In-Stock',
                value: '${m?.inStockCount ?? 0} SKUs',
                icon: Icons.check_circle_rounded,
                color: AppColors.success,
                subtitle: 'Above min stock level',
              ),
              _miniStatBox(
                title: 'Low Stock Warning',
                value: '${m?.lowStockCount ?? 0} SKUs',
                icon: Icons.warning_amber_rounded,
                color: AppColors.warning,
                subtitle: 'Reorder soon',
              ),
              _miniStatBox(
                title: 'Out of Stock',
                value: '${m?.outOfStockCount ?? 0} SKUs',
                icon: Icons.remove_shopping_cart_rounded,
                color: AppColors.danger,
                subtitle: 'Zero quantity left',
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in cards) SizedBox(width: w, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        if (desktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: categoryCard),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: slowMovingCard),
            ],
          )
        else ...[
          categoryCard,
          const SizedBox(height: 14),
          slowMovingCard,
        ],
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 4: EXPENSES (Category Donut + Ratio + Category Breakdown + Ledger)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildExpensesTab(ReportProvider report, String symbol) {
    final m = report.metrics;
    final exp = report.expenseAnalytics;
    final totalExp = exp?.totalExpenses ?? m?.expensesTotal ?? 0.0;
    final sales = m?.salesTotal ?? 0.0;
    final expRatioPct = sales > 0 ? (totalExp / sales) * 100 : 0.0;
    final categories = exp?.categoryBreakdown ?? [];
    final recent = exp?.recentExpenses ?? [];
    final desktop = Responsive.isDesktop(context);

    final categoryChartCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.donut_large_rounded,
            'Expense Category Mix',
            'Where operational budget was spent during this period.',
            Colors.deepOrange,
          ),
          const SizedBox(height: 16),
          if (categories.isEmpty || totalExp <= 0)
            SizedBox(
              height: 160,
              child: Center(
                child: Text(
                  'No expenses recorded in selected date range.',
                  style: TextStyle(color: _muted(context)),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 165,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 3,
                      centerSpaceRadius: 46,
                      startDegreeOffset: -90,
                      sections: [
                        for (int i = 0; i < categories.length; i++)
                          PieChartSectionData(
                            value: math.max(categories[i].amount, 0.001),
                            color: _chartPalette[i % _chartPalette.length],
                            radius: 22,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Total',
                          style: TextStyle(
                              fontSize: 11, color: _muted(context))),
                      Text(
                        '$symbol${_compact(totalExp)}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            for (int i = 0; i < categories.length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _chartPalette[i % _chartPalette.length],
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${categories[i].categoryName} (${categories[i].count})',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                        Text(
                          Formatters.currency(categories[i].amount,
                              symbol: symbol),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: totalExp > 0
                            ? (categories[i].amount / totalExp).clamp(0.0, 1.0)
                            : 0.0,
                        minHeight: 5,
                        color: _chartPalette[i % _chartPalette.length],
                        backgroundColor: _chartPalette[i % _chartPalette.length]
                            .withValues(alpha: 0.14),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );

    final recentExpensesCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.receipt_long_rounded,
            'Recent Expense Ledger',
            'Latest recorded operational vouchers in this period.',
            AppColors.danger,
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No expense entries recorded.',
                  style: TextStyle(color: _muted(context)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recent.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = recent[index];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  leading: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.payments_outlined,
                        color: AppColors.danger, size: 18),
                  ),
                  title: Text(
                    item.description.isNotEmpty
                        ? item.description
                        : item.categoryName,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${item.categoryName} • ${item.paymentMethod} • ${item.date.length >= 10 ? item.date.substring(0, 10) : item.date}',
                    style: TextStyle(fontSize: 11.5, color: _muted(context)),
                  ),
                  trailing: Text(
                    Formatters.currency(item.amount, symbol: symbol),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: AppColors.danger,
                      fontSize: 13.5,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 560 ? 3 : 1;
            const gap = 12.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            final cards = [
              _miniStatBox(
                title: 'Total Period Expenses',
                value: Formatters.currency(totalExp, symbol: symbol),
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.danger,
                subtitle: '${recent.length} recent entries',
              ),
              _miniStatBox(
                title: 'Expense / Sales Ratio',
                value: '${expRatioPct.toStringAsFixed(1)}%',
                icon: Icons.percent_rounded,
                color: AppColors.warning,
                subtitle: 'Share of gross revenue',
              ),
              _miniStatBox(
                title: 'Active Expense Heads',
                value: '${categories.length} Categories',
                icon: Icons.category_rounded,
                color: const Color(0xFF6366F1),
                subtitle: 'Cost centers tracked',
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in cards) SizedBox(width: w, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        if (desktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: categoryChartCard),
              const SizedBox(width: 14),
              Expanded(flex: 3, child: recentExpensesCard),
            ],
          )
        else ...[
          categoryChartCard,
          const SizedBox(height: 14),
          recentExpensesCard,
        ],
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 5: STAFF PERFORMANCE (Leaderboard + Sales BarChart + Activity)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildStaffTab(ReportProvider report, String symbol) {
    final staffList = report.staffPerformance;
    final primary = Theme.of(context).colorScheme.primary;
    final totalStaffSales =
        staffList.fold<double>(0, (sum, s) => sum + s.totalSalesAmount);
    final maxStaffSales = staffList.fold<double>(
        0, (prev, s) => math.max(prev, s.totalSalesAmount));
    final desktop = Responsive.isDesktop(context);

    final leaderboardCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.badge_rounded,
            'Staff Sales Leaderboard',
            'Individual billing output and share of total store sales.',
            primary,
            trailing: _pill('${staffList.length} Members', primary),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          if (staffList.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No staff performance data available.',
                  style: TextStyle(color: _muted(context)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: staffList.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final staff = staffList[index];
                final share = totalStaffSales > 0
                    ? (staff.totalSalesAmount / totalStaffSales) * 100
                    : 0.0;
                final ratio = maxStaffSales > 0
                    ? (staff.totalSalesAmount / maxStaffSales).clamp(0.0, 1.0)
                    : 0.0;
                final avgTicket = staff.salesCount > 0
                    ? staff.totalSalesAmount / staff.salesCount
                    : 0.0;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: primary.withValues(alpha: 0.13),
                        child: Text(
                          staff.staffName.isNotEmpty
                              ? staff.staffName[0].toUpperCase()
                              : 'S',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    staff.staffName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14),
                                  ),
                                ),
                                if (index == 0 && staff.totalSalesAmount > 0)
                                  _pill('TOP PERFORMER', AppColors.success),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${staff.salesCount} bills • Avg ${Formatters.currency(avgTicket, symbol: symbol)} • ${share.toStringAsFixed(1)}% share',
                              style: TextStyle(
                                  fontSize: 11.5, color: _muted(context)),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 6,
                                color: AppColors.success,
                                backgroundColor:
                                    AppColors.success.withValues(alpha: 0.13),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        Formatters.currency(staff.totalSalesAmount,
                            symbol: symbol),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );

    final activityCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.history_rounded,
            'Recent Store Activity',
            'Latest bills, purchases, expenses & ledger settlements.',
            AppColors.info,
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          if (report.recentActivity.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No recent activity recorded.',
                  style: TextStyle(color: _muted(context)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: report.recentActivity.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final act = report.recentActivity[index];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.bolt_rounded, color: primary, size: 18),
                  ),
                  title: Text(
                    act.reference,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${act.type} • ${act.date.length >= 10 ? act.date.substring(0, 10) : act.date}',
                    style: TextStyle(fontSize: 11.5, color: _muted(context)),
                  ),
                  trailing: Text(
                    Formatters.currency(act.amount, symbol: symbol),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                );
              },
            ),
        ],
      ),
    );

    return desktop
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: leaderboardCard),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: activityCard),
            ],
          )
        : Column(
            children: [
              leaderboardCard,
              const SizedBox(height: 14),
              activityCard,
            ],
          );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 6: GST & TAX SUMMARY (Real SQL GST Breakdown + Tax Slab Table)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildGstTab(ReportProvider report, String symbol) {
    final gst = report.gstSummary;
    final primary = Theme.of(context).colorScheme.primary;
    final taxable = gst?.totalTaxableSales ?? 0.0;
    final collected = gst?.totalGstCollected ?? 0.0;
    final cgst = gst?.totalCgst ?? 0.0;
    final sgst = gst?.totalSgst ?? 0.0;
    final igst = gst?.totalIgst ?? 0.0;
    final rateWise = gst?.rateWise ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 700 ? 4 : (c.maxWidth >= 420 ? 2 : 1);
            const gap = 10.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            final cards = [
              _miniStatBox(
                title: 'Taxable Sales',
                value: Formatters.currency(taxable, symbol: symbol),
                icon: Icons.receipt_long_rounded,
                color: primary,
                subtitle: 'Pre-tax turnover',
              ),
              _miniStatBox(
                title: 'Total GST Collected',
                value: Formatters.currency(collected, symbol: symbol),
                icon: Icons.verified_user_rounded,
                color: AppColors.success,
                subtitle: 'Output tax liability',
              ),
              _miniStatBox(
                title: 'CGST + SGST',
                value: Formatters.currency(cgst + sgst, symbol: symbol),
                icon: Icons.call_split_rounded,
                color: AppColors.info,
                subtitle: 'Intra-state split',
              ),
              _miniStatBox(
                title: 'IGST',
                value: Formatters.currency(igst, symbol: symbol),
                icon: Icons.swap_horiz_rounded,
                color: const Color(0xFF6366F1),
                subtitle: 'Inter-state supply',
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in cards) SizedBox(width: w, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _cardDeco(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionHeader(
                Icons.percent_rounded,
                'Rate-Wise GST Slab Summary',
                'Taxable turnover and GST collected grouped by item tax slab.',
                primary,
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calculate_rounded, size: 16),
                      label: const Text('GST Calculator'),
                      onPressed: () => Navigator.pushNamed(
                          context, AppRoutes.gstCalculator),
                    ),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('Full GST Ledger'),
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.gstReports),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              if (rateWise.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'No GST transactions recorded in selected period.',
                      style: TextStyle(color: _muted(context)),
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
                    final row = rateWise[index];
                    final rate =
                        (row['gst_rate'] as num? ?? 0).toStringAsFixed(0);
                    final taxableVal =
                        (row['taxable_val'] as num? ?? 0.0).toDouble();
                    final taxVal = (row['tax_val'] as num? ?? 0.0).toDouble();

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      leading: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: primary,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Text(
                          '$rate%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      title: Text(
                        'Taxable Value: ${Formatters.currency(taxableVal, symbol: symbol)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                      subtitle: Text(
                        'Slab $rate% GST',
                        style:
                            TextStyle(fontSize: 11.5, color: _muted(context)),
                      ),
                      trailing: Text(
                        Formatters.currency(taxVal, symbol: symbol),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: AppColors.success,
                          fontSize: 14,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────────── reusable sub-widgets ─────────────────────────────

  Widget _miniStatBox({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    String? subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    color: _muted(context),
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: _muted(context)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricRow(
    String label,
    String val, {
    Color? color,
    bool isBold = false,
    double fontSize = 14,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
                color: _muted(context),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            val,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
              color: color ?? Theme.of(context).textTheme.bodyLarge?.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabItem {
  final String label;
  final IconData icon;
  const _TabItem({required this.label, required this.icon});
}

class _BarMetric {
  final String label;
  final double value;
  final Color color;
  const _BarMetric(this.label, this.value, this.color);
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
