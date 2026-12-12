import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:math' as math;
import '../../core/constants/app_colors.dart';
import '../../models/supplier_model.dart';
import '../../providers/supplier_provider.dart';

class SupplierFormDialog extends StatefulWidget {
  final SupplierModel? supplier;

  const SupplierFormDialog({super.key, this.supplier});

  @override
  State<SupplierFormDialog> createState() => _SupplierFormDialogState();
}

class _SupplierFormDialogState extends State<SupplierFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _codeController;
  late TextEditingController _nameController;
  late TextEditingController _companyController;
  late TextEditingController _contactPersonController;
  late TextEditingController _phoneController;
  late TextEditingController _whatsappController;
  late TextEditingController _emailController;
  late TextEditingController _gstinController;
  late TextEditingController _panController;
  late TextEditingController _addressController;
  late TextEditingController _cityController;
  late TextEditingController _stateController;
  late TextEditingController _pinController;
  late TextEditingController _openingBalanceController;
  late TextEditingController _notesController;

  String _paymentTerms = 'Net 30';
  String _status = 'active';
  bool _isSaving = false;

  final List<String> _paymentTermOptions = [
    'Due on Receipt',
    'Net 15',
    'Net 30',
    'Net 60',
    'Advance Payment',
  ];

  @override
  void initState() {
    super.initState();
    final s = widget.supplier;
    _codeController = TextEditingController(text: s?.supplierCode ?? '');
    _nameController = TextEditingController(text: s?.name ?? '');
    _companyController = TextEditingController(text: s?.companyName ?? '');
    _contactPersonController =
        TextEditingController(text: s?.contactPerson ?? '');
    _phoneController = TextEditingController(text: s?.effectivePhone ?? '');
    _whatsappController = TextEditingController(text: s?.whatsappNumber ?? '');
    _emailController = TextEditingController(text: s?.email ?? '');
    _gstinController = TextEditingController(text: s?.gstin ?? '');
    _panController = TextEditingController(text: s?.panNumber ?? '');
    _addressController = TextEditingController(text: s?.address ?? '');
    _cityController = TextEditingController(text: s?.city ?? '');
    _stateController = TextEditingController(text: s?.state ?? '');
    _pinController = TextEditingController(text: s?.pinCode ?? '');
    _openingBalanceController = TextEditingController(
      text: s != null && s.openingBalance != 0
          ? s.openingBalance.toString()
          : '',
    );
    _notesController = TextEditingController(text: s?.notes ?? '');

    if (s?.paymentTerms != null &&
        _paymentTermOptions.contains(s!.paymentTerms)) {
      _paymentTerms = s.paymentTerms!;
    }
    if (s?.status != null) {
      _status = s!.status;
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _companyController.dispose();
    _contactPersonController.dispose();
    _phoneController.dispose();
    _whatsappController.dispose();
    _emailController.dispose();
    _gstinController.dispose();
    _panController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pinController.dispose();
    _openingBalanceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _saveSupplier() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final provider = Provider.of<SupplierProvider>(context, listen: false);
    final now = DateTime.now().toIso8601String();
    final openingBal =
        double.tryParse(_openingBalanceController.text.trim()) ?? 0.0;

    final supplier = SupplierModel(
      id: widget.supplier?.id,
      supplierCode: _codeController.text.trim().isEmpty
          ? null
          : _codeController.text.trim(),
      name: _nameController.text.trim(),
      companyName: _companyController.text.trim().isEmpty
          ? null
          : _companyController.text.trim(),
      contactPerson: _contactPersonController.text.trim().isEmpty
          ? null
          : _contactPersonController.text.trim(),
      phone: _phoneController.text.trim().isEmpty
          ? null
          : _phoneController.text.trim(),
      mobileNumber: _phoneController.text.trim().isEmpty
          ? null
          : _phoneController.text.trim(),
      whatsappNumber: _whatsappController.text.trim().isEmpty
          ? null
          : _whatsappController.text.trim(),
      email: _emailController.text.trim().isEmpty
          ? null
          : _emailController.text.trim(),
      gstin: _gstinController.text.trim().isEmpty
          ? null
          : _gstinController.text.trim().toUpperCase(),
      panNumber: _panController.text.trim().isEmpty
          ? null
          : _panController.text.trim().toUpperCase(),
      address: _addressController.text.trim().isEmpty
          ? null
          : _addressController.text.trim(),
      city: _cityController.text.trim().isEmpty
          ? null
          : _cityController.text.trim(),
      state: _stateController.text.trim().isEmpty
          ? null
          : _stateController.text.trim(),
      pinCode: _pinController.text.trim().isEmpty
          ? null
          : _pinController.text.trim(),
      openingBalance: openingBal,
      paymentTerms: _paymentTerms,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      status: _status,
      balance: widget.supplier?.balance ?? openingBal,
      createdAt: widget.supplier?.createdAt ?? now,
      updatedAt: now,
    );

    final bool success = widget.supplier != null
        ? await provider.updateSupplier(supplier)
        : await provider.addSupplier(supplier);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.supplier == null
                ? 'Supplier added successfully'
                : 'Supplier updated successfully',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (provider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.errorMessage!),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  InputDecoration _deco({
    required String labelText,
    Widget? prefixIcon,
    String? hintText,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: dark ? Colors.grey.shade900 : Colors.grey.shade50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border(Colors.grey.shade300),
      enabledBorder: border(Colors.grey.shade300),
      focusedBorder: border(AppColors.primary, 2),
    );
  }

  Widget _fields(List<Widget> children, {required int cols}) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += cols) {
      final chunk = children.sublist(i, math.min(i + cols, children.length));
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var j = 0; j < chunk.length; j++) ...[
                if (j > 0) const SizedBox(width: 12),
                Expanded(child: chunk[j]),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _section(IconData icon, String title, Widget child) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        color: dark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark
              ? Colors.white10
              : Colors.black.withValues(alpha: 0.07),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey,
                    letterSpacing: 0.9,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final isMobile = mediaQuery.size.width < 560;
    final isEdit = widget.supplier != null;
    final availableHeight =
    (mediaQuery.size.height - mediaQuery.viewInsets.bottom - 48)
        .clamp(280.0, mediaQuery.size.height * 0.9);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 700,
          maxHeight: availableHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary,
                    Color.lerp(
                      AppColors.primary,
                      const Color(0xFF0F172A),
                      0.5,
                    )!,
                  ],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isEdit
                          ? Icons.edit_note_rounded
                          : Icons.person_add_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEdit
                              ? 'Edit Supplier Information'
                              : 'Add New Supplier',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          isEdit
                              ? 'Update supplier contact, payment & tax details'
                              : 'Register a new vendor with contact & ledger info',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _section(
                        Icons.business_outlined,
                        'BASIC VENDOR DETAILS',
                        _fields(
                          [
                            TextFormField(
                              controller: _codeController,
                              decoration: _deco(
                                labelText: 'Supplier Code',
                                hintText: 'Auto if empty',
                                prefixIcon: const Icon(Icons.qr_code, size: 18),
                              ),
                            ),
                            DropdownButtonFormField<String>(
                              initialValue: _status,
                              decoration: _deco(
                                labelText: 'Status',
                                prefixIcon: const Icon(
                                  Icons.toggle_on_outlined,
                                  size: 18,
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'active',
                                  child: Text('Active'),
                                ),
                                DropdownMenuItem(
                                  value: 'inactive',
                                  child: Text('Inactive'),
                                ),
                                DropdownMenuItem(
                                  value: 'archived',
                                  child: Text('Archived'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) setState(() => _status = val);
                              },
                            ),
                            TextFormField(
                              controller: _nameController,
                              decoration: _deco(
                                labelText: 'Supplier Name *',
                                hintText: 'Vendor / Supplier Name',
                                prefixIcon: const Icon(Icons.person, size: 18),
                              ),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'Enter supplier name'
                                  : null,
                            ),
                            TextFormField(
                              controller: _companyController,
                              decoration: _deco(
                                labelText: 'Company / Firm Name',
                                hintText: 'Registered business name',
                                prefixIcon: const Icon(Icons.store, size: 18),
                              ),
                            ),
                          ],
                          cols: isMobile ? 1 : 2,
                        ),
                      ),
                      _section(
                        Icons.contacts_outlined,
                        'CONTACT INFORMATION',
                        _fields(
                          [
                            TextFormField(
                              controller: _contactPersonController,
                              decoration: _deco(
                                labelText: 'Contact Person',
                                hintText: 'Primary contact person',
                                prefixIcon: const Icon(Icons.badge, size: 18),
                              ),
                            ),
                            TextFormField(
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              decoration: _deco(
                                labelText: 'Mobile Number *',
                                hintText: '10-digit mobile number',
                                prefixIcon: const Icon(Icons.phone, size: 18),
                              ),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'Enter mobile number'
                                  : null,
                            ),
                            TextFormField(
                              controller: _whatsappController,
                              keyboardType: TextInputType.phone,
                              decoration: _deco(
                                labelText: 'WhatsApp Number',
                                hintText: 'WhatsApp contact',
                                prefixIcon: const Icon(Icons.chat, size: 18),
                              ),
                            ),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: _deco(
                                labelText: 'Email Address',
                                hintText: 'vendor@domain.com',
                                prefixIcon: const Icon(Icons.email, size: 18),
                              ),
                            ),
                          ],
                          cols: isMobile ? 1 : 2,
                        ),
                      ),
                      _section(
                        Icons.receipt_long_outlined,
                        'TAX & LOCATION',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fields(
                              [
                                TextFormField(
                                  controller: _gstinController,
                                  textCapitalization:
                                  TextCapitalization.characters,
                                  decoration: _deco(
                                    labelText: 'GSTIN (Tax ID)',
                                    hintText: '15-char GST number',
                                    prefixIcon:
                                    const Icon(Icons.receipt, size: 18),
                                  ),
                                ),
                                TextFormField(
                                  controller: _panController,
                                  textCapitalization:
                                  TextCapitalization.characters,
                                  decoration: _deco(
                                    labelText: 'PAN Number',
                                    hintText: '10-char PAN',
                                    prefixIcon: const Icon(
                                      Icons.credit_card,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ],
                              cols: isMobile ? 1 : 2,
                            ),
                            TextFormField(
                              controller: _addressController,
                              maxLines: 2,
                              decoration: _deco(
                                labelText: 'Address',
                                hintText: 'Street address, warehouse location',
                                prefixIcon:
                                const Icon(Icons.location_on, size: 18),
                              ),
                            ),
                            const SizedBox(height: 12),
                            _fields(
                              [
                                TextFormField(
                                  controller: _cityController,
                                  decoration: _deco(
                                    labelText: 'City',
                                    hintText: 'City',
                                  ),
                                ),
                                TextFormField(
                                  controller: _stateController,
                                  decoration: _deco(
                                    labelText: 'State',
                                    hintText: 'State',
                                  ),
                                ),
                                TextFormField(
                                  controller: _pinController,
                                  keyboardType: TextInputType.number,
                                  decoration: _deco(
                                    labelText: 'PIN Code',
                                    hintText: 'Postal / PIN code',
                                  ),
                                ),
                              ],
                              cols: isMobile ? 1 : 3,
                            ),
                          ],
                        ),
                      ),
                      _section(
                        Icons.account_balance_wallet_outlined,
                        'FINANCIALS & NOTES',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fields(
                              [
                                DropdownButtonFormField<String>(
                                  initialValue: _paymentTerms,
                                  decoration: _deco(
                                    labelText: 'Payment Terms',
                                    prefixIcon:
                                    const Icon(Icons.payment, size: 18),
                                  ),
                                  items: _paymentTermOptions
                                      .map(
                                        (term) => DropdownMenuItem(
                                      value: term,
                                      child: Text(term),
                                    ),
                                  )
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _paymentTerms = val);
                                    }
                                  },
                                ),
                                TextFormField(
                                  controller: _openingBalanceController,
                                  keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  enabled: !isEdit,
                                  decoration: _deco(
                                    labelText: isEdit
                                        ? 'Opening Balance (Read-only)'
                                        : 'Opening Balance (Payable)',
                                    hintText: '0.00',
                                    prefixIcon: const Icon(
                                      Icons.account_balance,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ],
                              cols: isMobile ? 1 : 2,
                            ),
                            TextFormField(
                              controller: _notesController,
                              maxLines: 2,
                              decoration: _deco(
                                labelText: 'Notes / Bank Details',
                                hintText:
                                'Bank Account #, IFSC code, or notes...',
                                prefixIcon: const Icon(Icons.notes, size: 18),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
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
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                        : Icon(isEdit ? Icons.save : Icons.add),
                    label: Text(
                      _isSaving
                          ? 'Saving...'
                          : (isEdit ? 'Save Changes' : 'Add Supplier'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: _isSaving ? null : _saveSupplier,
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