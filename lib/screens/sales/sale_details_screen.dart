import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/sale_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sale_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/invoice_pdf_service.dart';
import '../../services/sale_service.dart';

class SaleDetailsScreen extends StatefulWidget {
  final SaleModel sale;

  const SaleDetailsScreen({super.key, required this.sale});

  @override
  State<SaleDetailsScreen> createState() => _SaleDetailsScreenState();
}

class _SaleDetailsScreenState extends State<SaleDetailsScreen> {
  late SaleModel _sale;
  bool _isPrinting = false;
  final _saleService = SaleService();

  @override
  void initState() {
    super.initState();
    _sale = widget.sale;
  }

  Future<void> _printInvoice(String format) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await InvoicePdfService.generateInvoicePdf(
        sale: _sale,
        business: BusinessProfileInfo(
          name: settings.businessName,
          email: settings.businessEmail,
          phone: settings.businessPhone,
          address: settings.businessAddress,
          gstin: settings.businessGst,
        ),
        currencySymbol: settings.currencySymbol,
        paperFormat: format,
      );

      PdfPageFormat pageFormat = PdfPageFormat.a4;
      if (format == 'thermal_80') {
        pageFormat = PdfPageFormat(80 * PdfPageFormat.mm, double.infinity);
      } else if (format == 'thermal_58') {
        pageFormat = PdfPageFormat(58 * PdfPageFormat.mm, double.infinity);
      }

      await Printing.layoutPdf(
        onLayout: (_) => pdfBytes,
        format: pageFormat,
        name: 'Invoice_${_sale.invoiceNumber}.pdf',
      );
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  void _showPdfPreview({String initialFormat = 'a4'}) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    String selectedFormat = initialFormat;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final size = MediaQuery.of(ctx).size;
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: size.width > 820 ? 780 : size.width * 0.94,
              height: size.height * 0.86,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    color: AppColors.primary,
                    child: Row(
                      children: [
                        const Icon(Icons.receipt_long, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Invoice #${_sale.invoiceNumber}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownButton<String>(
                          value: selectedFormat,
                          dropdownColor: AppColors.primary,
                          underline: const SizedBox.shrink(),
                          iconEnabledColor: Colors.white,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                          items: const [
                            DropdownMenuItem(value: 'a4', child: Text('A4 Invoice')),
                            DropdownMenuItem(value: 'thermal_80', child: Text('80mm Thermal')),
                            DropdownMenuItem(value: 'thermal_58', child: Text('58mm Thermal')),
                          ],
                          onChanged: (v) {
                            if (v != null) setDlgState(() => selectedFormat = v);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PdfPreview(
                      key: ValueKey(selectedFormat),
                      build: (_) => InvoicePdfService.generateInvoicePdf(
                        sale: _sale,
                        business: BusinessProfileInfo(
                          name: settings.businessName,
                          email: settings.businessEmail,
                          phone: settings.businessPhone,
                          address: settings.businessAddress,
                          gstin: settings.businessGst,
                        ),
                        currencySymbol: settings.currencySymbol,
                        paperFormat: selectedFormat,
                      ),
                      pdfFileName: 'Invoice_${_sale.invoiceNumber}.pdf',
                      allowPrinting: true,
                      allowSharing: true,
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _confirmCancel() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Sale'),
        content: Text(
          'Are you sure you want to cancel invoice #${_sale.invoiceNumber}?\n\n'
              'This action will:\n'
              '• Restore stock to original batches\n'
              '• Reverse customer ledger entries\n'
              '• Reverse cash book entries\n\n'
              'The original invoice will be preserved as Cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Keep Sale'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(ctx);
              final auth = Provider.of<AuthProvider>(context, listen: false);
              final saleProvider =
              Provider.of<SaleProvider>(context, listen: false);
              final productProvider =
              Provider.of<ProductProvider>(context, listen: false);
              final customerProvider =
                  Provider.of<CustomerProvider>(context, listen: false);
              final inventoryProvider =
                  Provider.of<InventoryProvider>(context, listen: false);

              final success = await saleProvider.cancelSale(
                _sale.id!,
                auth.currentUser?.id ?? 1,
              );
              if (mounted) {
                if (success) {
                  productProvider.loadProducts();
                  customerProvider.loadCustomers();
                  inventoryProvider.loadTransactions();
                  inventoryProvider.loadReorderSuggestions();
                  // Reload the sale details
                  final messenger = ScaffoldMessenger.of(context);
                  final updated = await _saleService.getSaleById(_sale.id!);
                  if (!mounted) return;
                  if (updated != null) setState(() => _sale = updated);
                  messenger.showSnackBar(
                    const SnackBar(
                      content:
                      Text('Sale cancelled and stock restored successfully'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          saleProvider.errorMessage ?? 'Cancellation failed'),
                      backgroundColor: AppColors.danger,
                    ),
                  );
                }
              }
            },
            child:
            const Text('Cancel Sale', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final symbol = settings.currencySymbol;
    final theme = Theme.of(context);
    final isCancelled = _sale.paymentStatus == 'Cancelled';
    final isPaid = _sale.paymentStatus == 'Paid';

    final statusColor = isCancelled
        ? AppColors.danger
        : isPaid
        ? AppColors.success
        : AppColors.warning;

    return Scaffold(
      appBar: AppBar(
        title: Text('Invoice #${_sale.invoiceNumber}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: 'Preview PDF Bill',
            onPressed: () => _showPdfPreview(),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.print),
            tooltip: 'Print Invoice',
            onSelected: _printInvoice,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'a4', child: Text('A4 Invoice PDF')),
              PopupMenuItem(
                value: 'thermal_80',
                child: Text('Thermal 80mm Receipt'),
              ),
              PopupMenuItem(
                value: 'thermal_58',
                child: Text('Thermal 58mm Receipt'),
              ),
            ],
          ),
          if (!isCancelled && Provider.of<AuthProvider>(context, listen: false).isAdmin)
            IconButton(
              icon: const Icon(Icons.cancel_outlined, color: AppColors.danger),
              tooltip: 'Cancel Sale',
              onPressed: _confirmCancel,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isCancelled
                    ? AppColors.dangerBg
                    : isPaid
                    ? AppColors.successBg
                    : AppColors.warningBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isCancelled
                        ? Icons.cancel
                        : isPaid
                        ? Icons.check_circle
                        : Icons.access_time,
                    color: statusColor,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _sale.paymentStatus,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: statusColor,
                    ),
                  ),
                  if (isCancelled) ...[
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'This sale has been cancelled. Historical record preserved.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.danger,
                        ),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Invoice header
            _sectionCard(
              theme,
              'Invoice Details',
              [
                _detailRow('Invoice #', _sale.invoiceNumber, bold: true),
                _detailRow(
                  'Pricing Type',
                  _sale.pricingType,
                  bold: true,
                  valueColor: _sale.pricingType == 'Wholesale' ? Colors.purple : AppColors.success,
                ),
                _detailRow(
                  'Date',
                  _sale.saleDate.length >= 10
                      ? _sale.saleDate.substring(0, 10)
                      : _sale.saleDate,
                ),
                _detailRow('Payment Method', _sale.paymentMethod),
                _detailRow(
                  'Created By',
                  _sale.createdByName != null
                      ? '${_sale.createdByName} (ID: #${_sale.createdBy})'
                      : 'Staff (ID: #${_sale.createdBy})',
                  isLast: true,
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Customer details
            _sectionCard(
              theme,
              'Customer',
              [
                _detailRow(
                  'Name',
                  _sale.customerName ?? 'Walk-In Customer',
                  bold: true,
                  isLast: _sale.customerId != null,
                ),
                if (_sale.customerId == null)
                  _detailRow(
                    'Type',
                    'Walk-In (No Account)',
                    isLast: true,
                  ),
              ],
            ),

            const SizedBox(height: 12),

            // Items
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.35),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Sold Items',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15.5,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_sale.items.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: WidgetStatePropertyAll(AppColors.primary.withValues(alpha: 0.05)),
                        columns: const [
                          DataColumn(label: Text('#')),
                          DataColumn(label: Text('Product Name')),
                          DataColumn(label: Text('Qty')),
                          DataColumn(label: Text('Unit Price')),
                          DataColumn(label: Text('GST')),
                          DataColumn(label: Text('Total')),
                        ],
                        rows: List.generate(_sale.items.length, (idx) {
                          final item = _sale.items[idx];
                          return DataRow(cells: [
                            DataCell(Text('${idx + 1}')),
                            DataCell(Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(item.productName ?? '—', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                if (item.productSku != null)
                                  Text(item.productSku!, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                                if (item.batchNumber != null)
                                  Text('Batch: ${item.batchNumber}', style: const TextStyle(fontSize: 10, color: AppColors.info)),
                              ],
                            )),
                            DataCell(Text(Formatters.number(item.quantity))),
                            DataCell(Text(Formatters.currency(item.unitPrice, symbol: symbol))),
                            DataCell(Text(item.gstRate > 0 ? '${item.gstRate.toStringAsFixed(0)}% (+${Formatters.currency(item.gstAmount, symbol: symbol)})' : '—')),
                            DataCell(Text(Formatters.currency(item.totalPrice, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold))),
                          ]);
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Totals
            _sectionCard(
              theme,
              'Bill Summary',
              [
                _detailRow(
                  'Subtotal',
                  Formatters.currency(_sale.totalAmount, symbol: symbol),
                ),
                if (_sale.tax > 0)
                  _detailRow(
                    'GST',
                    Formatters.currency(_sale.tax, symbol: symbol),
                    valueColor: AppColors.info,
                  ),
                if (_sale.discount > 0)
                  _detailRow(
                    'Discount',
                    '-${Formatters.currency(_sale.discount, symbol: symbol)}',
                    valueColor: AppColors.success,
                  ),
                if (_sale.roundOff != 0)
                  _detailRow(
                    'Round Off',
                    Formatters.currency(_sale.roundOff, symbol: symbol),
                  ),
                const Divider(height: 14),
                _detailRow(
                  'Grand Total',
                  Formatters.currency(_sale.grandTotal, symbol: symbol),
                  bold: true,
                  valueColor: AppColors.primary,
                ),
                _detailRow(
                  'Paid Amount',
                  Formatters.currency(_sale.paidAmount, symbol: symbol),
                  valueColor: AppColors.success,
                  isLast: _sale.dueAmount <= 0.001,
                ),
                if (_sale.dueAmount > 0.001)
                  _detailRow(
                    'Outstanding Due',
                    Formatters.currency(_sale.dueAmount, symbol: symbol),
                    bold: true,
                    valueColor: AppColors.danger,
                    isLast: true,
                  ),
              ],
            ),

            const SizedBox(height: 12),

            // Payment transactions
            if (_sale.payments.isNotEmpty)
              _sectionCard(
                theme,
                'Payment Breakdown',
                [
                  ..._sale.payments.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final p = entry.value;
                    final isLastPayment = idx == _sale.payments.length - 1;

                    return Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        border: isLastPayment
                            ? null
                            : Border(
                          bottom: BorderSide(
                            color: Colors.grey.withValues(alpha: 0.16),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              p.paymentMethod == 'Cash'
                                  ? Icons.payments_outlined
                                  : Icons.payment,
                              size: 16,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p.paymentMethod,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (p.transactionReference?.isNotEmpty == true)
                            Text(
                              'Ref: ${p.transactionReference}  ',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                          Text(
                            Formatters.currency(p.amount, symbol: symbol),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),

            const SizedBox(height: 20),

            // Print buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: _isPrinting
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Icon(Icons.print),
                    label: const Text(
                      'Print A4 Invoice',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onPressed: _isPrinting ? null : () => _printInvoice('a4'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.receipt),
                    label: const Text(
                      'Thermal Receipt',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onPressed:
                    _isPrinting ? null : () => _printInvoice('thermal_80'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(ThemeData theme, String title, List<Widget> children) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: theme.dividerColor.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
            ),
            const Divider(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _detailRow(
      String label,
      String value, {
        bool bold = false,
        Color? valueColor,
        bool isLast = false,
      }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(
          bottom: BorderSide(
            color: Colors.grey.withValues(alpha: 0.16),
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w500,
              color: valueColor,
              fontSize: bold ? 14.5 : 13.5,
            ),
          ),
        ],
      ),
    );
  }
}

// Extension removed - direct service access used