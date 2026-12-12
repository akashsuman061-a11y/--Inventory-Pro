import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/customer_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/customer_service.dart';
import '../../services/audit_service.dart';
import 'customer_profile_screen.dart';

/// Holds per-customer photo paths during the active app session.
class CustomerImageStore {
  static final Map<String, String> _imagesByKey = {};

  static String _keyFor(CustomerModel c) {
    if (c.id != null) return 'id_${c.id}';
    final cleanName = c.name.trim().toLowerCase();
    final cleanPhone = (c.phone ?? '').trim();
    return 'name_${cleanName}_$cleanPhone';
  }

  static String? getImage(CustomerModel c) {
    final direct = _imagesByKey[_keyFor(c)];
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();

    final cleanName = c.name.trim().toLowerCase();
    final cleanPhone = (c.phone ?? '').trim();
    return _imagesByKey['name_${cleanName}_$cleanPhone'];
  }

  static void setImage(CustomerModel c, String? path) {
    final cleanPath = path?.trim();
    final primaryKey = _keyFor(c);
    final cleanName = c.name.trim().toLowerCase();
    final cleanPhone = (c.phone ?? '').trim();
    final fallbackKey = 'name_${cleanName}_$cleanPhone';

    if (cleanPath == null || cleanPath.isEmpty) {
      _imagesByKey.remove(primaryKey);
      _imagesByKey.remove(fallbackKey);
    } else {
      _imagesByKey[primaryKey] = cleanPath;
      _imagesByKey[fallbackKey] = cleanPath;
    }
  }
}

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _balanceFilter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showCustomerDialog(BuildContext context, {CustomerModel? customer}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => CustomerFormDialog(customer: customer),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  void _showQuickCreditDialog(
      BuildContext context,
      CustomerModel customer,
      String symbol,
      ) {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.account_balance_wallet,
                  color: AppColors.warning,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Add Credit • ${customer.name}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Current Balance Due',
                          style: TextStyle(fontSize: 13),
                        ),
                        Text(
                          Formatters.currency(customer.balance, symbol: symbol),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (customer.creditLimit > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Credit Limit: ${Formatters.currency(customer.creditLimit, symbol: symbol)}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Credit Amount ($symbol) *',
                      prefixIcon: const Icon(Icons.payments_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Item / Bill Details (Optional)',
                      hintText: 'e.g., Grocery items, Bill #104...',
                      prefixIcon: const Icon(Icons.receipt_long_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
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
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: isSaving
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.add_circle_outline),
              label: Text(isSaving ? 'Saving...' : 'Save Credit'),
              onPressed: isSaving
                  ? null
                  : () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(
                        content: Text('Enter a valid credit amount'),
                        backgroundColor: AppColors.danger,
                      ),
                    );
                  }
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
                  final service = CustomerService();
                  final now = DateTime.now().toIso8601String();
                  final newBalance = customer.balance + amt;

                  final updatedCustomer = CustomerModel(
                    id: customer.id,
                    name: customer.name,
                    phone: customer.phone,
                    alternateMobile: customer.alternateMobile,
                    email: customer.email,
                    address: customer.address,
                    city: customer.city,
                    state: customer.state,
                    pincode: customer.pincode,
                    gstin: customer.gstin,
                    customerType: customer.customerType,
                    creditLimit: customer.creditLimit,
                    openingBalance: customer.openingBalance,
                    balance: newBalance,
                    notes: customer.notes,
                    createdAt: customer.createdAt,
                    updatedAt: now,
                  );

                  await customerProvider.updateCustomer(updatedCustomer);

                  if (customer.id != null) {
                    try {
                      await service.getCustomerLedger(customer.id!);
                      await customerProvider.collectPayment(
                        customerId: customer.id!,
                        amount: -amt,
                        paymentMethod: 'Credit',
                        reference: 'CREDIT',
                        notes: noteCtrl.text.trim().isEmpty
                            ? 'Credit Entry'
                            : noteCtrl.text.trim(),
                        userId: auth.currentUser?.id ?? 1,
                      );
                      await customerProvider.updateCustomer(
                        updatedCustomer,
                      );
                    } catch (_) {
                      // Balance update already succeeded
                    }
                  }

                  await customerProvider.loadCustomers(
                    query: _searchQuery,
                  );

                  if (auth.currentUser != null) {
                    AuditService.logActivity(
                      staffId: auth.currentUser!.id!,
                      staffName: auth.currentUser!.name,
                      activityType: 'customer_payment',
                      relatedId: customer.id,
                      details: 'Added credit of ${symbol}${amt.toStringAsFixed(2)} for customer "${customer.name}"',
                    );
                  }

                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${Formatters.currency(amt, symbol: symbol)} credit saved for ${customer.name}',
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

  void _confirmDelete(BuildContext context, CustomerModel customer) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Customer'),
        content: Text(
          'Are you sure you want to delete customer "${customer.name}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              if (customer.id != null && context.mounted) {
                await Provider.of<CustomerProvider>(
                  context,
                  listen: false,
                ).deleteCustomer(customer.id!);
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerAvatar(
      String? imagePath,
      String name, {
        double size = 40,
      }) {
    final clean = (imagePath ?? '').trim();
    if (clean.isNotEmpty) {
      if (clean.startsWith('http://') || clean.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.32),
          child: Image.network(
            clean,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _avatarInitials(name, size),
          ),
        );
      }
      final file = File(clean);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.32),
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _avatarInitials(name, size),
          ),
        );
      }
    }
    return _avatarInitials(name, size);
  }

  Widget _avatarInitials(String name, double size) {
    final letter = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'C';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
      ),
      child: Text(
        letter,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: size * 0.42,
          color: AppColors.primary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<CustomerProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final filteredCustomers = provider.customers.where((c) {
      if (_balanceFilter == 'due' && c.balance <= 0) return false;
      if (_balanceFilter == 'clear' && c.balance > 0) return false;
      final q = _searchQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          (c.phone ?? '').toLowerCase().contains(q) ||
          (c.email ?? '').toLowerCase().contains(q) ||
          (c.city ?? '').toLowerCase().contains(q) ||
          c.customerType.toLowerCase().contains(q);
    }).toList();

    final totalDue = filteredCustomers.fold<double>(
      0.0,
          (sum, c) => sum + (c.balance > 0 ? c.balance : 0.0),
    );
    final dueCustomersCount =
        filteredCustomers.where((c) => c.balance > 0).length;

    return AppLayout(
      currentRoute: AppRoutes.customers,
      title: 'Customers & Credit Ledger',
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _showCustomerDialog(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Customer'),
      ),
      body: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 700;
              final cards = [
                _summaryCard(
                  icon: Icons.people_alt_outlined,
                  label: 'Total Customers',
                  value: '${filteredCustomers.length}',
                  color: AppColors.primary,
                ),
                _summaryCard(
                  icon: Icons.credit_score_outlined,
                  label: 'Credit Accounts',
                  value: '$dueCustomersCount',
                  color: AppColors.warning,
                ),
                _summaryCard(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Total Balance Due',
                  value: Formatters.currency(totalDue, symbol: symbol),
                  color: totalDue > 0 ? AppColors.danger : AppColors.success,
                ),
              ];

              if (isWide) {
                return Row(
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 12),
                    Expanded(child: cards[1]),
                    const SizedBox(width: 12),
                    Expanded(child: cards[2]),
                  ],
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    SizedBox(width: 215, child: cards[0]),
                    const SizedBox(width: 10),
                    SizedBox(width: 215, child: cards[1]),
                    const SizedBox(width: 10),
                    SizedBox(width: 235, child: cards[2]),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.35),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 650;
                  final searchField = TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search by name, phone, city, or type...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                          provider.loadCustomers(query: '');
                        },
                      )
                          : null,
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.grey.shade50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: theme.dividerColor.withValues(alpha: 0.4),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: theme.dividerColor.withValues(alpha: 0.4),
                        ),
                      ),
                      isDense: true,
                    ),
                    onChanged: (val) {
                      setState(() => _searchQuery = val);
                      provider.loadCustomers(query: val);
                    },
                  );

                  final filterButtons = SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<String>(
                      style: ButtonStyle(
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      segments: const [
                        ButtonSegment(value: 'all', label: Text('All')),
                        ButtonSegment(value: 'due', label: Text('Due')),
                        ButtonSegment(value: 'clear', label: Text('Clear')),
                      ],
                      selected: {_balanceFilter},
                      onSelectionChanged: (sel) {
                        setState(() => _balanceFilter = sel.first);
                      },
                    ),
                  );

                  if (isWide) {
                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 14),
                        filterButtons,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      searchField,
                      const SizedBox(height: 12),
                      filterButtons,
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Card(
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.35),
                ),
              ),
              child: provider.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredCustomers.isEmpty
                  ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.primary
                              .withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_search_outlined,
                          size: 44,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'No customers found',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Try a different search or add a new customer.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _showCustomerDialog(context),
                        icon: const Icon(Icons.add),
                        label: const Text('Add First Customer'),
                      ),
                    ],
                  ),
                ),
              )
                  : SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 50,
                    headingRowColor: WidgetStatePropertyAll(
                      AppColors.primary.withValues(alpha: 0.06),
                    ),
                    dataRowMinHeight: 62,
                    dataRowMaxHeight: 72,
                    horizontalMargin: 18,
                    columnSpacing: 22,
                    columns: const [
                      DataColumn(label: Text('Customer')),
                      DataColumn(label: Text('Phone')),
                      DataColumn(label: Text('City')),
                      DataColumn(label: Text('Type')),
                      DataColumn(label: Text('Credit Limit')),
                      DataColumn(label: Text('Balance Due')),
                      DataColumn(label: Text('Actions')),
                    ],
                    rows: filteredCustomers.map((c) {
                      final imgPath = CustomerImageStore.getImage(c);
                      final phone = (c.phone ?? '').trim();
                      final city = (c.city ?? '').trim();
                      final isOverLimit = c.creditLimit > 0 &&
                          c.balance > c.creditLimit;

                      return DataRow(
                        cells: [
                          DataCell(
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        CustomerProfileScreen(
                                          customer: c,
                                        ),
                                  ),
                                ).then((_) {
                                  if (mounted) {
                                    provider.loadCustomers(
                                      query: _searchQuery,
                                    );
                                  }
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildCustomerAvatar(
                                      imgPath,
                                      c.name,
                                      size: 38,
                                    ),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                      MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          c.name,
                                          style: const TextStyle(
                                            fontWeight:
                                            FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                          maxLines: 1,
                                          overflow:
                                          TextOverflow.ellipsis,
                                        ),
                                        if (isOverLimit)
                                          const Text(
                                            'Credit Limit Exceeded',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: AppColors.danger,
                                              fontWeight:
                                              FontWeight.w600,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            Text(phone.isNotEmpty ? phone : '—'),
                          ),
                          DataCell(
                            Text(city.isNotEmpty ? city : '—'),
                          ),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary
                                    .withValues(alpha: 0.10),
                                borderRadius:
                                BorderRadius.circular(20),
                              ),
                              child: Text(
                                c.customerType,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              Formatters.currency(
                                c.creditLimit,
                                symbol: symbol,
                              ),
                            ),
                          ),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (c.balance > 0
                                    ? AppColors.warning
                                    : AppColors.success)
                                    .withValues(alpha: 0.12),
                                borderRadius:
                                BorderRadius.circular(10),
                              ),
                              child: Text(
                                Formatters.currency(
                                  c.balance,
                                  symbol: symbol,
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: c.balance > 0
                                      ? AppColors.warning
                                      : AppColors.success,
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(
                                    Icons.add_card,
                                    color: AppColors.warning,
                                    size: 20,
                                  ),
                                  tooltip: 'Add Credit Entry',
                                  onPressed: () =>
                                      _showQuickCreditDialog(
                                        context,
                                        c,
                                        symbol,
                                      ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.receipt_long,
                                    color: AppColors.info,
                                    size: 20,
                                  ),
                                  tooltip: 'Ledger & Profile',
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            CustomerProfileScreen(
                                              customer: c,
                                            ),
                                      ),
                                    ).then((_) {
                                      if (mounted) {
                                        provider.loadCustomers(
                                          query: _searchQuery,
                                        );
                                      }
                                    });
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    color: AppColors.primary,
                                    size: 20,
                                  ),
                                  tooltip: 'Edit Customer',
                                  onPressed: () =>
                                      _showCustomerDialog(
                                        context,
                                        customer: c,
                                      ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: AppColors.danger,
                                    size: 20,
                                  ),
                                  tooltip: 'Delete Customer',
                                  onPressed: () =>
                                      _confirmDelete(context, c),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: color.withValues(alpha: 0.25),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: isDark
              ? null
              : [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: color,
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
    );
  }
}

class CustomerFormDialog extends StatefulWidget {
  final CustomerModel? customer;

  const CustomerFormDialog({super.key, this.customer});

  @override
  State<CustomerFormDialog> createState() => _CustomerFormDialogState();
}

class _CustomerFormDialogState extends State<CustomerFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _altPhoneController;
  late TextEditingController _emailController;
  late TextEditingController _addressController;
  late TextEditingController _cityController;
  late TextEditingController _stateController;
  late TextEditingController _zipController;
  late TextEditingController _taxIdController;
  late TextEditingController _creditLimitController;
  late TextEditingController _openingBalanceController;
  late TextEditingController _notesController;
  late String _customerType;

  String? _imagePath;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.customer;
    _nameController = TextEditingController(text: c?.name ?? '');
    _phoneController = TextEditingController(text: c?.phone ?? '');
    _altPhoneController = TextEditingController(text: c?.alternateMobile ?? '');
    _emailController = TextEditingController(text: c?.email ?? '');
    _addressController = TextEditingController(text: c?.address ?? '');
    _cityController = TextEditingController(text: c?.city ?? '');
    _stateController = TextEditingController(text: c?.state ?? '');
    _zipController = TextEditingController(text: c?.pincode ?? '');
    _taxIdController = TextEditingController(text: c?.gstin ?? '');
    _creditLimitController = TextEditingController(
      text: c != null && c.creditLimit > 0 ? c.creditLimit.toString() : '',
    );
    _openingBalanceController = TextEditingController(
      text: c != null && c.balance > 0 ? c.balance.toString() : '',
    );
    _notesController = TextEditingController(text: c?.notes ?? '');
    _customerType = c?.customerType ?? 'Regular';
    _imagePath = c != null ? CustomerImageStore.getImage(c) : null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _altPhoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _zipController.dispose();
    _taxIdController.dispose();
    _creditLimitController.dispose();
    _openingBalanceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source, imageQuality: 80);
      if (picked != null && mounted) {
        setState(() => _imagePath = picked.path);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not pick photo: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _saveCustomer() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final provider = Provider.of<CustomerProvider>(context, listen: false);
      final now = DateTime.now().toIso8601String();
      final openingBalance =
          double.tryParse(_openingBalanceController.text.trim()) ?? 0.0;

      final customer = CustomerModel(
        id: widget.customer?.id,
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        alternateMobile: _altPhoneController.text.trim().isEmpty
            ? null
            : _altPhoneController.text.trim(),
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        address: _addressController.text.trim().isEmpty
            ? null
            : _addressController.text.trim(),
        city: _cityController.text.trim().isEmpty
            ? null
            : _cityController.text.trim(),
        state: _stateController.text.trim().isEmpty
            ? null
            : _stateController.text.trim(),
        pincode: _zipController.text.trim().isEmpty
            ? null
            : _zipController.text.trim(),
        gstin: _taxIdController.text.trim().isEmpty
            ? null
            : _taxIdController.text.trim(),
        customerType: _customerType,
        creditLimit:
        double.tryParse(_creditLimitController.text.trim()) ?? 0.0,
        openingBalance: widget.customer?.openingBalance ?? openingBalance,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        balance: openingBalance,
        createdAt: widget.customer?.createdAt ?? now,
        updatedAt: now,
      );

      bool success;
      if (widget.customer != null) {
        success = await provider.updateCustomer(customer);
      } else {
        success = await provider.addCustomer(customer);
      }

      if (!mounted) return;
      if (success) {
        CustomerImageStore.setImage(customer, _imagePath);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.customer == null
                  ? 'Customer registered successfully!'
                  : 'Customer updated successfully!',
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
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _inputDeco({
    required String labelText,
    Widget? prefixIcon,
    String? hintText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      isDense: true,
    );
  }

  Widget _buildPhotoBox() {
    final clean = (_imagePath ?? '').trim();
    if (clean.isNotEmpty && File(clean).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          File(clean),
          width: 72,
          height: 72,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: const Icon(
        Icons.person_add_alt_1,
        color: AppColors.primary,
        size: 30,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: mediaQuery.size.height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.person_outline, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.customer == null
                          ? 'Register Customer & Credit'
                          : 'Edit Customer',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  mediaQuery.viewInsets.bottom + 16,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          InkWell(
                            onTap: () => _pickPhoto(ImageSource.gallery),
                            borderRadius: BorderRadius.circular(14),
                            child: _buildPhotoBox(),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Customer Photo (Optional)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _pickPhoto(ImageSource.gallery),
                                      icon: const Icon(
                                        Icons.photo_library_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Gallery'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _pickPhoto(ImageSource.camera),
                                      icon: const Icon(
                                        Icons.camera_alt_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Camera'),
                                    ),
                                    if (_imagePath != null &&
                                        _imagePath!.trim().isNotEmpty)
                                      TextButton(
                                        onPressed: () =>
                                            setState(() => _imagePath = null),
                                        child: const Text(
                                          'Remove',
                                          style: TextStyle(
                                            color: AppColors.danger,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _nameController,
                        decoration: _inputDeco(
                          labelText: 'Customer Name *',
                          prefixIcon: const Icon(Icons.person_outline),
                          hintText: 'e.g., Suresh Sharma',
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Enter customer name'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 440;
                          final phoneField = TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: _inputDeco(
                              labelText: 'Phone Number',
                              prefixIcon: const Icon(Icons.phone_outlined),
                            ),
                          );
                          final altPhoneField = TextFormField(
                            controller: _altPhoneController,
                            keyboardType: TextInputType.phone,
                            decoration: _inputDeco(
                              labelText: 'Alternate Phone',
                              prefixIcon:
                              const Icon(Icons.phone_android_outlined),
                            ),
                          );
                          if (isWide) {
                            return Row(
                              children: [
                                Expanded(child: phoneField),
                                const SizedBox(width: 12),
                                Expanded(child: altPhoneField),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              phoneField,
                              const SizedBox(height: 12),
                              altPhoneField,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Credit & Balance Settings',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppColors.warning,
                              ),
                            ),
                            const SizedBox(height: 10),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final isWide = constraints.maxWidth >= 420;
                                final balanceField = TextFormField(
                                  controller: _openingBalanceController,
                                  keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  decoration: _inputDeco(
                                    labelText:
                                    'Opening / Due Balance ($symbol)',
                                    prefixIcon:
                                    const Icon(Icons.payments_outlined),
                                    hintText: '0.0',
                                  ),
                                );
                                final limitField = TextFormField(
                                  controller: _creditLimitController,
                                  keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  decoration: _inputDeco(
                                    labelText: 'Max Credit Limit ($symbol)',
                                    prefixIcon:
                                    const Icon(Icons.shield_outlined),
                                    hintText: '0 = No limit',
                                  ),
                                );
                                if (isWide) {
                                  return Row(
                                    children: [
                                      Expanded(child: balanceField),
                                      const SizedBox(width: 12),
                                      Expanded(child: limitField),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    balanceField,
                                    const SizedBox(height: 10),
                                    limitField,
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 440;
                          final typeField = DropdownButtonFormField<String>(
                            initialValue: _customerType,
                            isExpanded: true,
                            decoration: _inputDeco(
                              labelText: 'Customer Type',
                              prefixIcon: const Icon(Icons.badge_outlined),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'Regular',
                                child: Text('Regular'),
                              ),
                              DropdownMenuItem(
                                value: 'VIP',
                                child: Text('VIP'),
                              ),
                              DropdownMenuItem(
                                value: 'Wholesale',
                                child: Text('Wholesale'),
                              ),
                              DropdownMenuItem(
                                value: 'Corporate',
                                child: Text('Corporate'),
                              ),
                            ],
                            onChanged: (val) => setState(
                                  () => _customerType = val ?? 'Regular',
                            ),
                          );
                          final emailField = TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: _inputDeco(
                              labelText: 'Email Address',
                              prefixIcon: const Icon(Icons.email_outlined),
                            ),
                          );
                          if (isWide) {
                            return Row(
                              children: [
                                Expanded(child: typeField),
                                const SizedBox(width: 12),
                                Expanded(child: emailField),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              typeField,
                              const SizedBox(height: 12),
                              emailField,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _addressController,
                        decoration: _inputDeco(
                          labelText: 'Street Address',
                          prefixIcon: const Icon(Icons.location_on_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 440;
                          final cityField = TextFormField(
                            controller: _cityController,
                            decoration: _inputDeco(labelText: 'City'),
                          );
                          final stateField = TextFormField(
                            controller: _stateController,
                            decoration: _inputDeco(labelText: 'State'),
                          );
                          final zipField = TextFormField(
                            controller: _zipController,
                            keyboardType: TextInputType.number,
                            decoration: _inputDeco(labelText: 'Zip Code'),
                          );
                          if (isWide) {
                            return Row(
                              children: [
                                Expanded(child: cityField),
                                const SizedBox(width: 10),
                                Expanded(child: stateField),
                                const SizedBox(width: 10),
                                Expanded(child: zipField),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(child: cityField),
                                  const SizedBox(width: 10),
                                  Expanded(child: stateField),
                                ],
                              ),
                              const SizedBox(height: 10),
                              zipField,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _taxIdController,
                        decoration: _inputDeco(
                          labelText: 'Tax / GST Number (Optional)',
                          prefixIcon: const Icon(Icons.receipt_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _notesController,
                        maxLines: 2,
                        decoration: _inputDeco(
                          labelText: 'Notes / Remarks',
                          prefixIcon: const Icon(Icons.note_outlined),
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
                  TextButton(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isSaving ? null : _saveCustomer,
                    icon: _isSaving
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _isSaving ? 'Saving...' : 'Save Customer',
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
}
