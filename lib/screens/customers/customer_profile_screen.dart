import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ui_utils.dart';
import '../../models/customer_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/customer_service.dart';
import '../../services/audit_service.dart';
import 'customers_screen.dart';

class CustomerProfileScreen extends StatefulWidget {
  final CustomerModel customer;

  const CustomerProfileScreen({super.key, required this.customer});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final CustomerService _customerService = CustomerService();
  List<Map<String, dynamic>> _ledger = [];
  bool _isLoading = true;
  late double _currentBalance;

  @override
  void initState() {
    super.initState();
    _currentBalance = widget.customer.balance;
    _tabController = TabController(length: 3, vsync: this);
    _loadLedger();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadLedger() async {
    setState(() => _isLoading = true);
    try {
      final id = widget.customer.id;
      if (id == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      final items = await _customerService.getCustomerLedger(id);
      if (mounted) {
        setState(() {
          _ledger = items;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showAddCreditDialog(BuildContext context, String symbol) {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Add Credit - ${widget.customer.name}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Current Balance: ${Formatters.currency(_currentBalance, symbol: symbol)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Credit Amount ($symbol) *',
                      prefixIcon: const Icon(Icons.payments_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Item / Bill Details (Optional)',
                      prefixIcon: Icon(Icons.receipt_long_outlined),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.add),
              label: Text(isSaving ? 'Saving...' : 'Add Credit'),
              onPressed: isSaving
                  ? null
                  : () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) return;

                setDialogState(() => isSaving = true);
                try {
                  final customerProvider = Provider.of<CustomerProvider>(
                    ctx,
                    listen: false,
                  );
                  final newBal = _currentBalance + amt;
                  final now = DateTime.now().toIso8601String();

                  final updated = CustomerModel(
                    id: widget.customer.id,
                    name: widget.customer.name,
                    phone: widget.customer.phone,
                    alternateMobile: widget.customer.alternateMobile,
                    email: widget.customer.email,
                    address: widget.customer.address,
                    city: widget.customer.city,
                    state: widget.customer.state,
                    pincode: widget.customer.pincode,
                    gstin: widget.customer.gstin,
                    customerType: widget.customer.customerType,
                    creditLimit: widget.customer.creditLimit,
                    openingBalance: widget.customer.openingBalance,
                    balance: newBal,
                    notes: widget.customer.notes,
                    createdAt: widget.customer.createdAt,
                    updatedAt: now,
                  );

                  final ok = await customerProvider.updateCustomer(updated);
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  if (ok && ctx.mounted) {
                    setState(() => _currentBalance = newBal);
                    _loadLedger();
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${Formatters.currency(amt, symbol: symbol)} credit added!',
                        ),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  }
                } finally {
                  if (dialogCtx.mounted) {
                    setDialogState(() => isSaving = false);
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showPaymentDialog(BuildContext context, String symbol) {
    final amountCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String method = 'Cash';
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Collect Payment - ${widget.customer.name}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Outstanding Balance: ${Formatters.currency(_currentBalance, symbol: symbol)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Payment Received ($symbol) *',
                      prefixIcon: const Icon(Icons.payments_outlined),
                      suffixIcon: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () {
                          amountCtrl.text = _currentBalance.toStringAsFixed(2);
                          setDialogState(() {});
                        },
                        child: const Text('FULL', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                      helperText: (double.tryParse(amountCtrl.text.trim()) ?? 0.0) > 0
                          ? 'Formatted: ${Formatters.currency(double.tryParse(amountCtrl.text.trim()) ?? 0.0, symbol: symbol)}'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: method,
                    decoration: const InputDecoration(
                      labelText: 'Payment Method',
                      prefixIcon: Icon(Icons.payment),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                      DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                      DropdownMenuItem(value: 'Card', child: Text('Card')),
                      DropdownMenuItem(
                        value: 'Bank Transfer',
                        child: Text('Bank Transfer'),
                      ),
                    ],
                    onChanged: (val) =>
                        setDialogState(() => method = val ?? 'Cash'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: refCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Reference / Transaction ID (Optional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes / Remarks (Optional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) {
                  UiUtils.showTopMessage(ctx, 'Enter a valid payment amount greater than zero.', isError: true);
                  return;
                }
                if (amt > _currentBalance + 0.01) {
                  UiUtils.showTopMessage(
                    ctx,
                    'Payment amount cannot exceed outstanding balance (${Formatters.currency(_currentBalance, symbol: symbol)}).',
                    isError: true,
                  );
                  return;
                }

                setDialogState(() => isSaving = true);
                try {
                  final auth =
                  Provider.of<AuthProvider>(ctx, listen: false);
                  final customerProvider = Provider.of<CustomerProvider>(
                    ctx,
                    listen: false,
                  );

                  final customerId = widget.customer.id;
                  if (customerId == null) return;

                  final success = await customerProvider.collectPayment(
                    customerId: customerId,
                    amount: amt,
                    paymentMethod: method,
                    reference: refCtrl.text.trim().isEmpty
                        ? null
                        : refCtrl.text.trim(),
                    notes: notesCtrl.text.trim().isEmpty
                        ? null
                        : notesCtrl.text.trim(),
                    userId: auth.currentUser?.id ?? 1,
                  );

                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  if (success && ctx.mounted) {
                    if (auth.currentUser != null) {
                      AuditService.logActivity(
                        staffId: auth.currentUser!.id!,
                        staffName: auth.currentUser!.name,
                        activityType: 'customer_payment',
                        relatedId: widget.customer.id,
                        details: 'Collected payment of ${symbol}${amt.toStringAsFixed(2)} from "${widget.customer.name}" (${method})',
                      );
                    }
                    setState(() {
                      _currentBalance = (_currentBalance - amt) < 0
                          ? 0.0
                          : (_currentBalance - amt);
                    });
                    _loadLedger();
                    UiUtils.showTopMessage(ctx, 'Payment recorded successfully!', isError: false);
                  }
                } finally {
                  if (dialogCtx.mounted) {
                    setDialogState(() => isSaving = false);
                  }
                }
              },
              child: Text(isSaving ? 'Saving...' : 'Collect Payment'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileAvatar(String? imagePath, String name) {
    final clean = (imagePath ?? '').trim();
    if (clean.isNotEmpty && File(clean).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Image.file(
          File(clean),
          width: 60,
          height: 60,
          fit: BoxFit.cover,
        ),
      );
    }
    return CircleAvatar(
      radius: 30,
      backgroundColor: AppColors.primary,
      child: Text(
        name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'C',
        style: const TextStyle(
          fontSize: 24,
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final imgPath = CustomerImageStore.getImage(widget.customer);

    return AppLayout(
      currentRoute: AppRoutes.customers,
      title: 'Ledger: ${widget.customer.name}',
      actions: [
        IconButton(
          icon: const Icon(Icons.add_card, color: AppColors.warning),
          tooltip: 'Add Credit',
          onPressed: () => _showAddCreditDialog(context, symbol),
        ),
        IconButton(
          icon: const Icon(Icons.payments_outlined, color: AppColors.success),
          tooltip: 'Collect Payment',
          onPressed: () => _showPaymentDialog(context, symbol),
        ),
      ],
      body: Column(
        children: [
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Row(
                    children: [
                      _buildProfileAvatar(imgPath, widget.customer.name),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.customer.name,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Phone: ${widget.customer.phone ?? "N/A"} • ${widget.customer.customerType}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (widget.customer.city != null &&
                                widget.customer.city!.trim().isNotEmpty)
                              Text(
                                'City: ${widget.customer.city}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'Balance Due',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Text(
                            Formatters.currency(_currentBalance, symbol: symbol),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: _currentBalance > 0
                                  ? AppColors.warning
                                  : AppColors.success,
                            ),
                          ),
                          if (widget.customer.creditLimit > 0)
                            Text(
                              'Limit: ${Formatters.currency(widget.customer.creditLimit, symbol: symbol)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.warning,
                          ),
                          icon: const Icon(Icons.add_card, size: 18),
                          label: const Text('Add Credit'),
                          onPressed: () =>
                              _showAddCreditDialog(context, symbol),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.payment, size: 18),
                          label: const Text('Collect Payment'),
                          onPressed: () =>
                              _showPaymentDialog(context, symbol),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          TabBar(
            controller: _tabController,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            tabs: const [
              Tab(text: 'Overview', icon: Icon(Icons.info_outline)),
              Tab(text: 'Credit Ledger', icon: Icon(Icons.receipt_long)),
              Tab(text: 'Notes', icon: Icon(Icons.note)),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18.0),
                    child: ListView(
                      children: [
                        _detailRow('Customer Name', widget.customer.name),
                        _detailRow(
                          'Mobile Number',
                          widget.customer.phone ?? '—',
                        ),
                        _detailRow(
                          'Alternate Mobile',
                          widget.customer.alternateMobile ?? '—',
                        ),
                        _detailRow(
                          'Email Address',
                          widget.customer.email ?? '—',
                        ),
                        _detailRow('Address', widget.customer.address ?? '—'),
                        _detailRow('City', widget.customer.city ?? '—'),
                        _detailRow('State', widget.customer.state ?? '—'),
                        _detailRow(
                          'Zip Code',
                          widget.customer.pincode ?? '—',
                        ),
                        _detailRow(
                          'Tax / GST No.',
                          widget.customer.gstin ?? '—',
                        ),
                        _detailRow(
                          'Customer Type',
                          widget.customer.customerType,
                        ),
                        _detailRow(
                          'Credit Limit',
                          Formatters.currency(
                            widget.customer.creditLimit,
                            symbol: symbol,
                          ),
                        ),
                        _detailRow(
                          'Current Balance Due',
                          Formatters.currency(
                            _currentBalance,
                            symbol: symbol,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _ledger.isEmpty
                        ? const Center(
                      child: Text(
                        'No ledger transactions recorded yet.',
                      ),
                    )
                        : ListView.builder(
                      itemCount: _ledger.length,
                      itemBuilder: (context, index) {
                        final item = _ledger[index];
                        final type =
                            item['transaction_type'] as String? ?? '';
                        final amt =
                        (item['amount'] as num? ?? 0.0).toDouble();
                        final balanceAfter =
                        (item['balance_after'] as num? ?? 0.0)
                            .toDouble();
                        final date =
                            item['transaction_date'] as String? ?? '';

                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                            type == 'Payment Received'
                                ? AppColors.successBg
                                : AppColors.warningBg,
                            child: Icon(
                              type == 'Payment Received'
                                  ? Icons.arrow_downward
                                  : Icons.arrow_upward,
                              color: type == 'Payment Received'
                                  ? AppColors.success
                                  : AppColors.warning,
                            ),
                          ),
                          title: Text(
                            type,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            '${item['description'] ?? ''}\nDate: ${date.length >= 10 ? date.substring(0, 10) : date}',
                          ),
                          isThreeLine: true,
                          trailing: Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.end,
                            mainAxisAlignment:
                            MainAxisAlignment.center,
                            children: [
                              Text(
                                Formatters.currency(
                                  amt,
                                  symbol: symbol,
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: type == 'Payment Received'
                                      ? AppColors.success
                                      : AppColors.danger,
                                ),
                              ),
                              Text(
                                'Bal: ${Formatters.currency(balanceAfter, symbol: symbol)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Text(
                      widget.customer.notes?.isNotEmpty == true
                          ? widget.customer.notes!
                          : 'No notes recorded for this customer.',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}