import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/purchase_model.dart';
import '../models/supplier_model.dart';

/// A service class responsible for generating and printing professional PDF purchase orders
/// and purchase bills using the `pdf` and `printing` packages.
class PurchasePdfService {
  /// Generates a PDF document for a given [PurchaseModel] order/bill, including supplier details,
  /// itemized purchase list, tax, and discount breakdowns, notes, and grand totals.
  ///
  /// Supports `'a4'`, `'thermal_80'`, and `'thermal_58'` [paperFormat] values.
  static Future<Uint8List> generatePurchasePdf({
    required PurchaseModel purchase,
    SupplierModel? supplier,
    required String currencySymbol,
    String businessName = 'StockMaster Pro',
    String businessAddress = 'Main Commercial Complex, Store #102',
    String businessPhone = '+91 98765 43210',
    String businessEmail = '',
    String businessGst = '22AAAAA0000A1Z5',
    String paperFormat = 'a4',
  }) async {
    final pdf = pw.Document();

    // Standard PDF built-in fonts (Helvetica) do not support '₹' (Indian Rupee symbol) glyph.
    // Fallback to 'Rs. ' for reliable rendering in PDF previews and printing.
    final safeCurrencySymbol = currencySymbol == '₹' ? 'Rs. ' : currencySymbol;

    final supplierDisplayName = (supplier?.companyName?.trim().isNotEmpty == true)
        ? supplier!.companyName!
        : (supplier?.name ?? purchase.supplierName ?? 'Supplier #${purchase.supplierId}');
    final supplierPhone = supplier?.effectivePhone ?? '';
    final supplierAddressParts = [
      if (supplier?.address?.trim().isNotEmpty == true) supplier!.address!.trim(),
      if (supplier?.city?.trim().isNotEmpty == true) supplier!.city!.trim(),
      if (supplier?.state?.trim().isNotEmpty == true) supplier!.state!.trim(),
    ].join(', ');

    if (paperFormat.startsWith('thermal')) {
      final double widthMm = paperFormat == 'thermal_58' ? 58.0 : 80.0;
      final rollFormat = PdfPageFormat(widthMm * PdfPageFormat.mm, double.infinity);

      pdf.addPage(
        pw.Page(
          pageFormat: rollFormat,
          margin: const pw.EdgeInsets.all(2 * PdfPageFormat.mm),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(businessName, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.center),
                if (businessAddress.isNotEmpty) pw.Text(businessAddress, style: const pw.TextStyle(fontSize: 7), textAlign: pw.TextAlign.center),
                if (businessPhone.isNotEmpty) pw.Text('Tel: $businessPhone', style: const pw.TextStyle(fontSize: 7)),
                if (businessGst.isNotEmpty) pw.Text('GSTIN: $businessGst', style: const pw.TextStyle(fontSize: 7)),
                pw.Divider(thickness: 0.5),
                pw.Text('PURCHASE BILL', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('PO: ${purchase.purchaseNumber}', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                    pw.Text(purchase.purchaseDate.split('T').first, style: const pw.TextStyle(fontSize: 7)),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        'Supplier: $supplierDisplayName',
                        style: const pw.TextStyle(fontSize: 7),
                        maxLines: 1,
                      ),
                    ),
                    pw.Text(purchase.paymentStatus, style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                if (purchase.supplierInvoiceNumber != null && purchase.supplierInvoiceNumber!.isNotEmpty)
                  pw.Align(
                    alignment: pw.Alignment.centerLeft,
                    child: pw.Text('Bill Ref: ${purchase.supplierInvoiceNumber}', style: const pw.TextStyle(fontSize: 6.5)),
                  ),
                pw.Divider(thickness: 0.5),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(flex: 3, child: pw.Text('Item', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold))),
                    pw.Expanded(child: pw.Text('Qty', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.center)),
                    pw.Expanded(flex: 2, child: pw.Text('Total', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.right)),
                  ],
                ),
                pw.SizedBox(height: 2),
                ...purchase.items.map((item) {
                  return pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 2),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(item.productName ?? 'Product #${item.productId}', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              '${_fmtQty(item.quantityOrdered)} x $safeCurrencySymbol${item.purchasePrice.toStringAsFixed(2)}'
                              '${item.gstRate > 0 ? " + GST ${item.gstRate.toStringAsFixed(0)}%" : ""}',
                              style: const pw.TextStyle(fontSize: 6.5),
                            ),
                            pw.Text(
                              '$safeCurrencySymbol${item.totalAmount.toStringAsFixed(2)}',
                              style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
                              textAlign: pw.TextAlign.right,
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
                pw.Divider(thickness: 0.5),
                _thermalRow('Subtotal', '$safeCurrencySymbol${purchase.subtotal.toStringAsFixed(2)}'),
                if (purchase.discount > 0)
                  _thermalRow('Discount', '-$safeCurrencySymbol${purchase.discount.toStringAsFixed(2)}'),
                if (purchase.tax > 0)
                  _thermalRow('GST Tax', '$safeCurrencySymbol${purchase.tax.toStringAsFixed(2)}'),
                if (purchase.shippingCharges > 0)
                  _thermalRow('Shipping', '$safeCurrencySymbol${purchase.shippingCharges.toStringAsFixed(2)}'),
                if (purchase.additionalCharges > 0)
                  _thermalRow('Other Charges', '$safeCurrencySymbol${purchase.additionalCharges.toStringAsFixed(2)}'),
                pw.Divider(thickness: 0.5),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('GRAND TOTAL', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                    pw.Text('$safeCurrencySymbol${purchase.grandTotal.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                _thermalRow('Paid (${purchase.paymentMethod})', '$safeCurrencySymbol${purchase.paidAmount.toStringAsFixed(2)}'),
                if (purchase.dueAmount > 0.001)
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('Balance Due', style: pw.TextStyle(fontSize: 7, color: PdfColors.red800, fontWeight: pw.FontWeight.bold)),
                      pw.Text('$safeCurrencySymbol${purchase.dueAmount.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 7, color: PdfColors.red800, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                pw.SizedBox(height: 8),
                pw.Center(child: pw.Text('Status: ${purchase.purchaseStatus}', style: const pw.TextStyle(fontSize: 6.5))),
                pw.Center(child: pw.Text('*** Purchase Bill Record ***', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold))),
              ],
            );
          },
        ),
      );
      return pdf.save();
    }

    final PdfColor statusColor = purchase.isCancelled
        ? PdfColors.red800
        : purchase.isReceived
            ? PdfColors.green800
            : PdfColors.orange800;

    final PdfColor payStatusColor = purchase.paymentStatus == 'Paid'
        ? PdfColors.green800
        : purchase.paymentStatus == 'Partially Paid'
            ? PdfColors.orange800
            : PdfColors.red800;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (pw.Context context) => pw.Column(
          children: [
            pw.Divider(color: PdfColors.grey300),
            pw.SizedBox(height: 4),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Generated by $businessName', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                pw.Text('Page ${context.pageNumber} of ${context.pagesCount}  |  Authorized Signature: __________________', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
          ],
        ),
        build: (pw.Context context) {
          return [
            // Header
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        businessName,
                        style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                      ),
                      pw.SizedBox(height: 4),
                      if (businessAddress.isNotEmpty)
                        pw.Text(businessAddress, style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                      if (businessEmail.isNotEmpty)
                        pw.Text('Email: $businessEmail', style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                      if (businessPhone.isNotEmpty || businessGst.isNotEmpty)
                        pw.Text(
                          [
                            if (businessPhone.isNotEmpty) 'Phone: $businessPhone',
                            if (businessGst.isNotEmpty) 'GSTIN: $businessGst',
                          ].join('  |  '),
                          style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey800),
                        ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 16),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.indigo50,
                        borderRadius: pw.BorderRadius.circular(4),
                        border: pw.Border.all(color: PdfColors.indigo200),
                      ),
                      child: pw.Text(
                        'PURCHASE BILL',
                        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text('PO Number: ${purchase.purchaseNumber}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                    pw.Text('Bill / Inv Ref: ${purchase.supplierInvoiceNumber ?? purchase.invoiceNumber}', style: const pw.TextStyle(fontSize: 9.5)),
                    pw.Text('Date: ${purchase.purchaseDate.split('T').first}', style: const pw.TextStyle(fontSize: 9.5)),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        pw.Text('Order: ${purchase.purchaseStatus}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: statusColor)),
                        pw.Text('  |  ', style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey500)),
                        pw.Text('Payment: ${purchase.paymentStatus}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: payStatusColor)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 14),
            pw.Divider(thickness: 1, color: PdfColors.indigo900),
            pw.SizedBox(height: 8),

            // Supplier & Billing Details
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('SUPPLIER / VENDOR', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                        pw.SizedBox(height: 3),
                        pw.Text(supplierDisplayName, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                        if (supplier?.name != null && supplier!.name != supplierDisplayName)
                          pw.Text('Vendor: ${supplier.name}', style: const pw.TextStyle(fontSize: 9)),
                        if (supplier?.contactPerson != null && supplier!.contactPerson!.isNotEmpty)
                          pw.Text('Attn: ${supplier.contactPerson}', style: const pw.TextStyle(fontSize: 9)),
                        if (supplierPhone.isNotEmpty)
                          pw.Text('Phone: $supplierPhone', style: const pw.TextStyle(fontSize: 9)),
                        if (supplier?.email != null && supplier!.email!.isNotEmpty)
                          pw.Text('Email: ${supplier.email}', style: const pw.TextStyle(fontSize: 9)),
                        if (supplierAddressParts.isNotEmpty)
                          pw.Text('Address: $supplierAddressParts', style: const pw.TextStyle(fontSize: 9)),
                        if (supplier?.gstin != null && supplier!.gstin!.isNotEmpty)
                          pw.Text('GSTIN: ${supplier.gstin}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 16),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('DELIVERY & PAYMENT TERMS', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                        pw.SizedBox(height: 3),
                        pw.Text('$businessName Warehouse', style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
                        pw.Text('Payment Method: ${purchase.paymentMethod}', style: const pw.TextStyle(fontSize: 9)),
                        pw.Text('Payment Terms: ${supplier?.paymentTerms ?? "Standard"}', style: const pw.TextStyle(fontSize: 9)),
                        pw.Text('Expected Delivery: ${purchase.expectedDeliveryDate?.split('T').first ?? "Immediate"}', style: const pw.TextStyle(fontSize: 9)),
                        if (purchase.receivedDate != null)
                          pw.Text('Received Date: ${purchase.receivedDate!.split('T').first}', style: const pw.TextStyle(fontSize: 9)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // Items Table
            pw.TableHelper.fromTextArray(
              headers: ['#', 'Product Description', 'SKU', 'Ord', 'Recv', 'Rate', 'Disc', 'GST', 'Total'],
              data: List.generate(purchase.items.length, (index) {
                final item = purchase.items[index];
                return [
                  '${index + 1}',
                  item.productName ?? 'Product #${item.productId}',
                  item.productSku ?? '',
                  _fmtQty(item.quantityOrdered),
                  _fmtQty(item.quantityReceived),
                  '$safeCurrencySymbol${item.purchasePrice.toStringAsFixed(2)}',
                  item.discount > 0 ? '$safeCurrencySymbol${item.discount.toStringAsFixed(2)}' : '-',
                  item.gstRate > 0 ? '${item.gstRate.toStringAsFixed(0)}%' : '0%',
                  '$safeCurrencySymbol${item.totalAmount.toStringAsFixed(2)}',
                ];
              }),
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 8.5),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo800),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
              cellAlignments: {
                0: pw.Alignment.center,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerRight,
                4: pw.Alignment.centerRight,
                5: pw.Alignment.centerRight,
                6: pw.Alignment.centerRight,
                7: pw.Alignment.centerRight,
                8: pw.Alignment.centerRight,
              },
              columnWidths: {
                0: const pw.FixedColumnWidth(22),
                1: const pw.FlexColumnWidth(3.2),
                2: const pw.FlexColumnWidth(1.6),
                3: const pw.FixedColumnWidth(34),
                4: const pw.FixedColumnWidth(34),
                5: const pw.FixedColumnWidth(56),
                6: const pw.FixedColumnWidth(46),
                7: const pw.FixedColumnWidth(34),
                8: const pw.FixedColumnWidth(62),
              },
            ),
            pw.SizedBox(height: 16),

            // Summary Calculations
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (purchase.notes != null && purchase.notes!.isNotEmpty) ...[
                        pw.Text('Notes / Special Instructions:', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 3),
                        pw.Text(purchase.notes!, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(width: 24),
                pw.Container(
                  width: 220,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    children: [
                      _summaryRow('Subtotal:', '$safeCurrencySymbol${purchase.subtotal.toStringAsFixed(2)}'),
                      if (purchase.discount > 0)
                        _summaryRow('Discount:', '-$safeCurrencySymbol${purchase.discount.toStringAsFixed(2)}', color: PdfColors.green800),
                      _summaryRow('Taxable Amount:', '$safeCurrencySymbol${purchase.taxableAmount > 0 ? purchase.taxableAmount.toStringAsFixed(2) : (purchase.subtotal - purchase.discount).clamp(0.0, double.infinity).toStringAsFixed(2)}'),
                      _summaryRow('GST Tax:', '$safeCurrencySymbol${purchase.tax.toStringAsFixed(2)}'),
                      if (purchase.shippingCharges > 0)
                        _summaryRow('Shipping Charges:', '$safeCurrencySymbol${purchase.shippingCharges.toStringAsFixed(2)}'),
                      if (purchase.additionalCharges > 0)
                        _summaryRow('Additional Charges:', '$safeCurrencySymbol${purchase.additionalCharges.toStringAsFixed(2)}'),
                      pw.Divider(color: PdfColors.grey400),
                      _summaryRow('Grand Total:', '$safeCurrencySymbol${purchase.grandTotal.toStringAsFixed(2)}', isBold: true, fontSize: 11, color: PdfColors.indigo900),
                      pw.SizedBox(height: 2),
                      _summaryRow('Paid Amount:', '$safeCurrencySymbol${purchase.paidAmount.toStringAsFixed(2)}', color: PdfColors.green800),
                      _summaryRow(
                        'Balance Due:',
                        '$safeCurrencySymbol${purchase.dueAmount.toStringAsFixed(2)}',
                        isBold: true,
                        color: purchase.dueAmount > 0.001 ? PdfColors.red800 : PdfColors.green800,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static String _fmtQty(double qty) {
    return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toStringAsFixed(2);
  }

  static pw.Widget _thermalRow(String label, String value) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 7)),
        pw.Text(value, style: const pw.TextStyle(fontSize: 7)),
      ],
    );
  }

  /// Helper method to create a single row for financial summaries (Subtotal, Tax, Total, Due Amount, etc.).
  static pw.Widget _summaryRow(String label, String value, {bool isBold = false, double fontSize = 9, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: fontSize, fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(value, style: pw.TextStyle(fontSize: fontSize, fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color)),
        ],
      ),
    );
  }

  /// Generates the purchase PDF and immediately triggers the system print / share preview dialog.
  static Future<void> printPurchaseInvoice({
    required PurchaseModel purchase,
    SupplierModel? supplier,
    required String currencySymbol,
    String businessName = 'StockMaster Pro',
    String businessAddress = 'Main Commercial Complex, Store #102',
    String businessPhone = '+91 98765 43210',
    String businessEmail = '',
    String businessGst = '22AAAAA0000A1Z5',
    String paperFormat = 'a4',
  }) async {
    final bytes = await generatePurchasePdf(
      purchase: purchase,
      supplier: supplier,
      currencySymbol: currencySymbol,
      businessName: businessName,
      businessAddress: businessAddress,
      businessPhone: businessPhone,
      businessEmail: businessEmail,
      businessGst: businessGst,
      paperFormat: paperFormat,
    );
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
      name: 'Purchase_Bill_${purchase.purchaseNumber}.pdf',
    );
  }
}
