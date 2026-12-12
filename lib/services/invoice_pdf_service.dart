import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/sale_model.dart';

class BusinessProfileInfo {
  final String name;
  final String email;
  final String phone;
  final String address;
  final String gstin;

  BusinessProfileInfo({
    required this.name,
    required this.email,
    required this.phone,
    required this.address,
    required this.gstin,
  });
}

class InvoicePdfService {
  static Future<Uint8List> generateInvoicePdf({
    required SaleModel sale,
    required BusinessProfileInfo business,
    required String currencySymbol,
    String paperFormat = 'a4',
  }) async {
    final pdf = pw.Document();

    final dueAmount = sale.grandTotal - sale.paidAmount;

    // Standard PDF built-in fonts (Helvetica) do not support '₹' (Indian Rupee symbol) glyph.
    // Fallback to 'Rs. ' for reliable rendering in PDF previews and printing.
    final safeCurrencySymbol = currencySymbol == '₹' ? 'Rs. ' : currencySymbol;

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
                pw.Text(business.name, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                if (business.address.isNotEmpty) pw.Text(business.address, style: const pw.TextStyle(fontSize: 7), textAlign: pw.TextAlign.center),
                if (business.phone.isNotEmpty) pw.Text('Tel: ${business.phone}', style: const pw.TextStyle(fontSize: 7)),
                if (business.gstin.isNotEmpty) pw.Text('GSTIN: ${business.gstin}', style: const pw.TextStyle(fontSize: 7)),
                pw.Divider(thickness: 0.5),
                pw.Text('TAX INVOICE', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Inv: ${sale.invoiceNumber}', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                    pw.Text(sale.saleDate.length >= 10 ? sale.saleDate.substring(0, 10) : sale.saleDate, style: const pw.TextStyle(fontSize: 7)),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Cust: ${sale.customerName ?? "Walk-in"}', style: const pw.TextStyle(fontSize: 7)),
                    pw.Text('Type: ${sale.pricingType}', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Mode: ${sale.paymentMethod}', style: const pw.TextStyle(fontSize: 7)),
                  ],
                ),
                pw.Divider(thickness: 0.5),
                // Table header for thermal receipt
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(flex: 3, child: pw.Text('Item', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold))),
                    pw.Expanded(child: pw.Text('Qty', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.center)),
                    pw.Expanded(flex: 2, child: pw.Text('Total', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.right)),
                  ],
                ),
                pw.SizedBox(height: 2),
                ...sale.items.map((item) {
                  return pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 2),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(item.productName ?? 'Item', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('${item.quantity.toStringAsFixed(0)} x $safeCurrencySymbol${item.unitPrice.toStringAsFixed(2)} + Tax: $safeCurrencySymbol${item.gstAmount.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 6.5)),
                            pw.Text('$safeCurrencySymbol${item.totalPrice.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.right),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
                pw.Divider(thickness: 0.5),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                  pw.Text('Subtotal', style: const pw.TextStyle(fontSize: 7)),
                  pw.Text('$safeCurrencySymbol${sale.totalAmount.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 7)),
                ]),
                if (sale.discount > 0)
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Discount', style: const pw.TextStyle(fontSize: 7)),
                    pw.Text('-$safeCurrencySymbol${sale.discount.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 7)),
                  ]),
                if (sale.tax > 0)
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('GST Tax', style: const pw.TextStyle(fontSize: 7)),
                    pw.Text('$safeCurrencySymbol${sale.tax.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 7)),
                  ]),
                if (sale.roundOff != 0)
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Round Off', style: const pw.TextStyle(fontSize: 7)),
                    pw.Text('$safeCurrencySymbol${sale.roundOff.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 7)),
                  ]),
                pw.Divider(thickness: 0.5),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                  pw.Text('GRAND TOTAL', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                  pw.Text('$safeCurrencySymbol${sale.grandTotal.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                ]),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                  pw.Text('Paid Amount', style: const pw.TextStyle(fontSize: 7)),
                  pw.Text('$safeCurrencySymbol${sale.paidAmount.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 7)),
                ]),
                if (dueAmount > 0)
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Due Balance', style: const pw.TextStyle(fontSize: 7, color: PdfColors.red800)),
                    pw.Text('$safeCurrencySymbol${dueAmount.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 7, color: PdfColors.red800, fontWeight: pw.FontWeight.bold)),
                  ]),
                pw.SizedBox(height: 6),
                pw.Center(child: pw.Text('Billed By: ${sale.createdByName ?? "Staff"} (ID: ${sale.createdBy})', style: const pw.TextStyle(fontSize: 6.5))),
                pw.SizedBox(height: 4),
                pw.Center(child: pw.Text('*** Thank You For Shopping! ***', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold))),
              ],
            );
          },
        ),
      );
    } else {
      final bool isPaid = sale.paymentStatus == 'Paid';
      final PdfColor statusColor = isPaid ? PdfColors.green800 : PdfColors.red800;

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (pw.Context context) {
            return [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(business.name, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900)),
                      if (business.address.isNotEmpty) pw.Text(business.address, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      if (business.email.isNotEmpty) pw.Text('Email: ${business.email}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      if (business.phone.isNotEmpty) pw.Text('Phone: ${business.phone}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      if (business.gstin.isNotEmpty) pw.Text('GSTIN: ${business.gstin}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('TAX INVOICE (${sale.pricingType.toUpperCase()})', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo800)),
                      pw.SizedBox(height: 4),
                      pw.Text('Invoice #: ${sale.invoiceNumber}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                      pw.Text('Date: ${sale.saleDate}', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('Pricing: ${sale.pricingType}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.purple800)),
                      pw.Text('Payment Mode: ${sale.paymentMethod}', style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 16),
              pw.Divider(thickness: 1, color: PdfColors.indigo900),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: pw.BorderRadius.circular(6)),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Billed To: ${sale.customerName ?? "Walk-In Customer"}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
                    pw.Text('Status: ${sale.paymentStatus}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: statusColor)),
                  ],
                ),
              ),
              pw.SizedBox(height: 16),
              pw.TableHelper.fromTextArray(
                headers: ['S.No', 'Item Description', 'Qty', 'Price', 'Tax (GST)', 'Total'],
                data: sale.items.asMap().entries.map((e) {
                  final idx = e.key + 1;
                  final item = e.value;
                  return [
                    '$idx',
                    item.productName ?? 'Product Item',
                    item.quantity.toStringAsFixed(0),
                    '$safeCurrencySymbol${item.unitPrice.toStringAsFixed(2)}',
                    '$safeCurrencySymbol${item.gstAmount.toStringAsFixed(2)} (${item.gstRate.toStringAsFixed(0)}%)',
                    '$safeCurrencySymbol${item.totalPrice.toStringAsFixed(2)}',
                  ];
                }).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(color: PdfColors.indigo800),
                cellAlignment: pw.Alignment.centerLeft,
              ),
              pw.SizedBox(height: 16),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.SizedBox(
                    width: 220,
                    child: pw.Column(
                      children: [
                        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                          pw.Text('Subtotal:'),
                          pw.Text('$safeCurrencySymbol${sale.totalAmount.toStringAsFixed(2)}'),
                        ]),
                        if (sale.discount > 0)
                          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                            pw.Text('Discount:'),
                            pw.Text('-$safeCurrencySymbol${sale.discount.toStringAsFixed(2)}'),
                          ]),
                        if (sale.tax > 0)
                          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                            pw.Text('GST Tax:'),
                            pw.Text('$safeCurrencySymbol${sale.tax.toStringAsFixed(2)}'),
                          ]),
                        if (sale.roundOff != 0)
                          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                            pw.Text('Round Off:'),
                            pw.Text('$safeCurrencySymbol${sale.roundOff.toStringAsFixed(2)}'),
                          ]),
                        pw.Divider(),
                        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                          pw.Text('Grand Total:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
                          pw.Text('$safeCurrencySymbol${sale.grandTotal.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14, color: PdfColors.indigo900)),
                        ]),
                        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                          pw.Text('Paid Amount:'),
                          pw.Text('$safeCurrencySymbol${sale.paidAmount.toStringAsFixed(2)}'),
                        ]),
                        if (dueAmount > 0)
                          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                            pw.Text('Due Balance:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.red800)),
                            pw.Text('$safeCurrencySymbol${dueAmount.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.red800)),
                          ]),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 24),
              pw.Divider(),
              pw.Center(
                child: pw.Text('Thank you for your business! For queries, contact ${business.phone.isNotEmpty ? business.phone : business.email}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
              ),
            ];
          },
        ),
      );
    }

    return await pdf.save();
  }
}
