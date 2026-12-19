import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/localization_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/cloud_sync_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _addressController;
  late TextEditingController _gstController;
  late TextEditingController _currencyController;

  bool _isSaving = false;
  bool _isResetting = false;
  bool _isBackingUp = false;
  bool _isCloudBackingUp = false;
  bool _isCloudRestoring = false;
  bool _hasUnsavedChanges = false;
  DateTime? _lastBackupAt;

  Future<void> _backupToCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in with Firebase first to backup data to cloud.'), backgroundColor: AppColors.warning),
      );
      return;
    }

    setState(() => _isCloudBackingUp = true);
    try {
      await CloudSyncService().backupDataToCloud(user.uid);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data successfully backed up to Firebase Cloud!'), backgroundColor: AppColors.success),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cloud backup failed: ${e.toString().replaceAll('Exception: ', '')}'), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _isCloudBackingUp = false);
    }
  }

  Future<void> _restoreFromCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in with Firebase first to restore data from cloud.'), backgroundColor: AppColors.warning),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Data from Cloud?'),
        content: const Text('This will overwrite current local data with the latest backup stored in Firebase Cloud. Continue?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (!mounted) return;
    final productProvider = Provider.of<ProductProvider>(context, listen: false);

    setState(() => _isCloudRestoring = true);
    try {
      await CloudSyncService().restoreDataFromCloud(user.uid);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data successfully restored from Firebase Cloud! Please refresh.'), backgroundColor: AppColors.success),
      );
      productProvider.loadProducts();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cloud restore failed: ${e.toString().replaceAll('Exception: ', '')}'), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _isCloudRestoring = false);
    }
  }

  static const List<String> _currencyPresets = ['₹', '\$', '€', '£', 'AED'];

  @override
  void initState() {
    super.initState();
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    _nameController = TextEditingController(text: settings.businessName);
    _emailController = TextEditingController(text: settings.businessEmail);
    _phoneController = TextEditingController(text: settings.businessPhone);
    _addressController = TextEditingController(text: settings.businessAddress);
    _gstController = TextEditingController(text: settings.businessGst);
    _currencyController = TextEditingController(text: settings.currencySymbol);

    for (final controller in [
      _nameController,
      _emailController,
      _phoneController,
      _addressController,
      _gstController,
      _currencyController,
    ]) {
      controller.addListener(_markDirty);
    }
  }

  void _markDirty() {
    if (!_hasUnsavedChanges && mounted) {
      setState(() => _hasUnsavedChanges = true);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _nameController,
      _emailController,
      _phoneController,
      _addressController,
      _gstController,
      _currencyController,
    ]) {
      controller.removeListener(_markDirty);
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _saveBusinessInfo() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSaving) return;

    setState(() => _isSaving = true);
    try {
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final success = await settings.updateBusinessInfo(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        address: _addressController.text.trim(),
        gst: _gstController.text.trim(),
        currency: _currencyController.text.trim(),
      );

      if (!mounted) return;
      if (success) {
        setState(() => _hasUnsavedChanges = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Business settings saved successfully.'),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update business settings. Please try again.'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _revertBusinessInfo() {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    _nameController.text = settings.businessName;
    _emailController.text = settings.businessEmail;
    _phoneController.text = settings.businessPhone;
    _addressController.text = settings.businessAddress;
    _gstController.text = settings.businessGst;
    _currencyController.text = settings.currencySymbol;
    setState(() => _hasUnsavedChanges = false);
  }

  Future<void> _createLocalBackup() async {
    if (_isBackingUp) return;

    final pathController = TextEditingController(
      text: 'C:\\StockMaster\\Backups\\stockmaster_backup.db',
    );
    final destination = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create Database Backup'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter the full destination file path for your database backup.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: pathController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Backup file path',
                  hintText: r'C:\Backups\stockmaster_backup.db',
                  prefixIcon: Icon(Icons.folder_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Choose a folder that exists and where the app has write permission.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () {
              final value = pathController.text.trim();
              if (value.isNotEmpty) Navigator.pop(dialogContext, value);
            },
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Create Backup'),
          ),
        ],
      ),
    );
    pathController.dispose();

    if (!mounted || destination == null || destination.trim().isEmpty) return;

    setState(() => _isBackingUp = true);
    try {
      final success = await context
          .read<SettingsProvider>()
          .backupDatabase(destination.trim());

      if (!mounted) return;
      if (success) {
        setState(() => _lastBackupAt = DateTime.now());
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? 'Database backup created successfully.'
                : context.read<SettingsProvider>().errorMessage ??
                'Could not create database backup.',
          ),
          backgroundColor: success ? AppColors.success : AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBackingUp = false);
    }
  }

  void _confirmResetApp() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const ResetConfirmDialog(),
    );

    if (confirmed == true) {
      if (!mounted) return;
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final productProvider = Provider.of<ProductProvider>(context, listen: false);
      final reportProvider = Provider.of<ReportProvider>(context, listen: false);
      final scaffoldMessenger = ScaffoldMessenger.of(context);
      setState(() => _isResetting = true);
      try {
        final success = await settings.resetApplication();
        if (!mounted) return;
        if (success) {
          productProvider.loadProducts();
          reportProvider.loadDashboardData();
          _revertBusinessInfo();
          scaffoldMessenger.showSnackBar(
            const SnackBar(
              content: Text('Application data reset completed.'),
              backgroundColor: AppColors.success,
            ),
          );
        } else {
          scaffoldMessenger.showSnackBar(
            const SnackBar(
              content: Text('Failed to reset application data.'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isResetting = false);
      }
    }
  }

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? badge,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppColors.primary, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 10),
                    badge,
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBusinessProfileCard() {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionHeader(
                icon: Icons.storefront_outlined,
                title: 'Business & Store Profile',
                subtitle:
                'Used on printed barcode labels, invoices, and inventory reports',
                badge: _hasUnsavedChanges
                    ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Unsaved Changes',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warning,
                    ),
                  ),
                )
                    : null,
              ),
              const Divider(height: 24),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 600;
                  final nameField = TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Business / Store Name *',
                      prefixIcon: Icon(Icons.business_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Please enter a business name'
                        : null,
                  );
                  final currencyField = TextFormField(
                    controller: _currencyController,
                    decoration: const InputDecoration(
                      labelText: 'Currency Symbol *',
                      prefixIcon: Icon(Icons.payments_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Enter currency symbol'
                        : null,
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: nameField),
                        const SizedBox(width: 16),
                        Expanded(flex: 1, child: currencyField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      nameField,
                      const SizedBox(height: 14),
                      currencyField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Quick currency:',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  ..._currencyPresets.map(
                        (symbol) => ChoiceChip(
                      label: Text(symbol),
                      selected: _currencyController.text.trim() == symbol,
                      onSelected: (_) {
                        setState(() {
                          _currencyController.text = symbol;
                          _hasUnsavedChanges = true;
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 600;
                  final emailField = TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Business Email',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                      return emailRegex.hasMatch(trimmed)
                          ? null
                          : 'Enter a valid email address';
                    },
                  );
                  final phoneField = TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Business Phone',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                  );

                  if (isWide) {
                    return Row(
                      children: [
                        Expanded(child: emailField),
                        const SizedBox(width: 16),
                        Expanded(child: phoneField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      emailField,
                      const SizedBox(height: 14),
                      phoneField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 600;
                  final addressField = TextFormField(
                    controller: _addressController,
                    decoration: const InputDecoration(
                      labelText: 'Store Address',
                      prefixIcon: Icon(Icons.location_on_outlined),
                      border: OutlineInputBorder(),
                    ),
                  );
                  final gstField = TextFormField(
                    controller: _gstController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'GST / Tax ID Number',
                      prefixIcon: Icon(Icons.receipt_long_outlined),
                      border: OutlineInputBorder(),
                    ),
                  );

                  if (isWide) {
                    return Row(
                      children: [
                        Expanded(flex: 2, child: addressField),
                        const SizedBox(width: 16),
                        Expanded(flex: 1, child: gstField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      addressField,
                      const SizedBox(height: 14),
                      gstField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              // Live Label & Header Preview
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).dividerColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'LIVE HEADER & LABEL PREVIEW',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _nameController.text.trim().isEmpty
                          ? 'Your Store Name'
                          : _nameController.text.trim(),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    if (_addressController.text.trim().isNotEmpty)
                      Text(
                        _addressController.text.trim(),
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Sample Price: ${_currencyController.text.trim().isEmpty ? '₹' : _currencyController.text.trim()}499.00${_gstController.text.trim().isNotEmpty ? '  •  GSTIN: ${_gstController.text.trim()}' : ''}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveBusinessInfo,
                    icon: _isSaving
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _isSaving ? 'Saving...' : 'Save Business Settings',
                    ),
                  ),
                  if (_hasUnsavedChanges)
                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _revertBusinessInfo,
                      icon: const Icon(Icons.undo),
                      label: const Text('Discard Changes'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _colorOption(ThemeProvider themeProvider, Color color, String label) {
    final isSelected = themeProvider.primaryColor.toARGB32() == color.toARGB32();
    return InkWell(
      onTap: () => themeProvider.setPrimaryColor(color),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isSelected ? 0.2 : 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? color : Colors.grey.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? color : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppearanceCard(ThemeProvider themeProvider) {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              icon: Icons.palette_outlined,
              title: 'Appearance & Theme',
              subtitle: 'Customize light, dark, or system-matched interface',
            ),
            const Divider(height: 24),
            LayoutBuilder(
              builder: (context, constraints) {
                final segmented = SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined, size: 16),
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined, size: 16),
                      label: Text('Dark'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.settings_brightness_outlined, size: 16),
                      label: Text('System'),
                    ),
                  ],
                  selected: {themeProvider.themeMode},
                  onSelectionChanged: (Set<ThemeMode> newSelection) {
                    themeProvider.setThemeMode(newSelection.first);
                  },
                );

                if (constraints.maxWidth < 640) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Theme Mode',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: segmented,
                      ),
                    ],
                  );
                }

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Theme Mode',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            'Switch immediately across all screens and dialogs',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    segmented,
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            const Text(
              'Accent Color Theme',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Select primary brand accent color for buttons, highlights, and headers',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _colorOption(themeProvider, const Color(0xFF2563EB), '2026 Primary Blue'),
                _colorOption(themeProvider, const Color(0xFF4F46E5), 'Electric Indigo'),
                _colorOption(themeProvider, const Color(0xFF0EA5E9), 'Sky Cyan'),
                _colorOption(themeProvider, const Color(0xFF10B981), 'Emerald Green'),
                _colorOption(themeProvider, const Color(0xFF8B5CF6), 'Violet'),
                _colorOption(themeProvider, const Color(0xFFF59E0B), 'Amber'),
                _colorOption(themeProvider, const Color(0xFF14B8A6), 'Teal'),
              ],
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),
            Builder(
              builder: (context) {
                final locProvider = Provider.of<LocalizationProvider>(context);
                final langSegmented = SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'en', label: Text('English')),
                    ButtonSegment(value: 'hi', label: Text('हिंदी (Hindi)')),
                  ],
                  selected: {locProvider.locale.languageCode},
                  onSelectionChanged: (Set<String> newSelection) {
                    locProvider.setLocale(Locale(newSelection.first));
                  },
                );

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('App Language / भाषा', style: TextStyle(fontWeight: FontWeight.w600)),
                          Text('Switch between English and Hindi interface', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),
                    langSegmented,
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Shake to Flashlight',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Turn device flashlight ON/OFF by shaking phone',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: Provider.of<SettingsProvider>(context).shakeToFlashlight,
                  onChanged: (val) async {
                    await Provider.of<SettingsProvider>(context, listen: false).updateShakeToFlashlight(val);
                    setState(() {});
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataAndDangerCard() {
    final backupStatusText = _lastBackupAt == null
        ? 'No snapshot recorded in current session'
        : 'Last snapshot: ${_lastBackupAt!.hour.toString().padLeft(2, '0')}:${_lastBackupAt!.minute.toString().padLeft(2, '0')}:${_lastBackupAt!.second.toString().padLeft(2, '0')}';

    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              icon: Icons.storage_outlined,
              title: 'Data Management & Danger Zone',
              subtitle:
              'Create a local backup snapshot or perform a full factory reset',
            ),
            const Divider(height: 24),
            Text(
              backupStatusText,
              style: const TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                ElevatedButton.icon(
                  onPressed: _isBackingUp ? null : _createLocalBackup,
                  icon: _isBackingUp
                      ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                      : const Icon(Icons.backup_outlined),
                  label: Text(
                    _isBackingUp ? 'Creating Backup...' : 'Create Local Backup',
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
                  onPressed: _isCloudBackingUp ? null : _backupToCloud,
                  icon: _isCloudBackingUp
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.cloud_upload_outlined),
                  label: Text(_isCloudBackingUp ? 'Syncing...' : 'Backup to Cloud'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.indigo, side: const BorderSide(color: Colors.indigo)),
                  onPressed: _isCloudRestoring ? null : _restoreFromCloud,
                  icon: _isCloudRestoring
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.indigo))
                      : const Icon(Icons.cloud_download_outlined),
                  label: Text(_isCloudRestoring ? 'Restoring...' : 'Restore from Cloud'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  onPressed: _isResetting ? null : _confirmResetApp,
                  icon: _isResetting
                      ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.danger,
                    ),
                  )
                      : const Icon(Icons.delete_forever_outlined),
                  label: Text(
                    _isResetting
                        ? 'Resetting...'
                        : 'Reset Application Data',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAboutCard() {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              icon: Icons.info_outline_rounded,
              title: 'About Stockly',
              subtitle: 'Application information and support',
            ),
            const Divider(height: 24),
            const _InfoRow(
              icon: Icons.person_outline_rounded,
              label: 'Developer',
              value: 'AKASH SUMAN',
            ),
            const SizedBox(height: 12),
            const _InfoRow(
              icon: Icons.inventory_2_outlined,
              label: 'Product',
              value: 'Stockly Inventory Management',
            ),
            const SizedBox(height: 12),
            const _InfoRow(
              icon: Icons.verified_user_outlined,
              label: 'Data storage',
              value: 'Local database',
            ),
            const SizedBox(height: 12),
            const _InfoRow(
              icon: Icons.backup_outlined,
              label: 'Backup',
              value: 'Manual database backup',
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Tip: Create a database backup before resetting application data or making major changes.',
                style: TextStyle(fontSize: 12.5, height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStaffManagementCard() {
    final isAdmin = Provider.of<AuthProvider>(context, listen: false).isAdmin;
    if (!isAdmin) return const SizedBox.shrink();

    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              icon: Icons.people_alt_outlined,
              title: 'Staff Accounts & Access',
              subtitle: 'Create staff accounts and manage permissions',
            ),
            const SizedBox(height: 12),
            const Text(
              'Create new Staff accounts with custom passwords, manage active staff members, and assign role access.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey, height: 1.4),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
              onPressed: () => Navigator.pushNamed(context, AppRoutes.adminStaff),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Manage & Create Staff Accounts'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return AppLayout(
      currentRoute: AppRoutes.settings,
      title: 'Application Settings',
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 1000;

            if (isDesktop) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 7,
                    child: Column(
                      children: [
                        _buildBusinessProfileCard(),
                        const SizedBox(height: 20),
                        _buildStaffManagementCard(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        _buildAppearanceCard(themeProvider),
                        const SizedBox(height: 20),
                        _buildDataAndDangerCard(),
                        const SizedBox(height: 20),
                        _buildAboutCard(),
                      ],
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: [
                _buildBusinessProfileCard(),
                const SizedBox(height: 20),
                _buildStaffManagementCard(),
                const SizedBox(height: 20),
                _buildAppearanceCard(themeProvider),
                const SizedBox(height: 20),
                _buildDataAndDangerCard(),
                const SizedBox(height: 20),
                _buildAboutCard(),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: Colors.grey),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class ResetConfirmDialog extends StatefulWidget {
  const ResetConfirmDialog({super.key});

  @override
  State<ResetConfirmDialog> createState() => _ResetConfirmDialogState();
}

class _ResetConfirmDialogState extends State<ResetConfirmDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _controller.text.trim().toUpperCase();
    final isConfirmed = text == 'RESET' || text == 'WIPE' || text == 'DELETE' || text == 'YES';

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 28),
          SizedBox(width: 10),
          Expanded(child: Text('Reset Application Data')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dangerBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'This permanently deletes local products, batches, stock adjustments, sales, purchases, and user accounts. This action cannot be undone. Create a database backup before continuing.',
                style: TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Type RESET to confirm:',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'RESET',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
          ),
          onPressed: isConfirmed ? () => Navigator.pop(context, true) : null,
          child: const Text('Wipe & Reset'),
        ),
      ],
    );
  }
}
