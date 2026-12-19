import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../models/user_model.dart';
import '../../routes/app_routes.dart';
import '../../services/auth_service.dart';
import '../../services/staff_management_service.dart';

class StaffManagementScreen extends StatefulWidget {
  const StaffManagementScreen({super.key});

  @override
  State<StaffManagementScreen> createState() => _StaffManagementScreenState();
}

class _StaffManagementScreenState extends State<StaffManagementScreen> {
  final AuthService _authService = AuthService();
  final StaffManagementService _staffService = StaffManagementService();
  bool _isLoading = false;
  List<UserModel> _staffList = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final users = await _authService.getAllUsers();
      setState(() {
        _staffList = users;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showAddStaffDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add New Staff Account'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *', prefixIcon: Icon(Icons.person))),
                const SizedBox(height: 12),
                TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email Address *', prefixIcon: Icon(Icons.email))),
                const SizedBox(height: 12),
                TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Initial Password *', prefixIcon: Icon(Icons.lock))),
                const SizedBox(height: 12),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number', prefixIcon: Icon(Icons.phone))),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            onPressed: () async {
              if (nameCtrl.text.trim().isNotEmpty && emailCtrl.text.trim().isNotEmpty && passCtrl.text.isNotEmpty) {
                final scaffoldMessenger = ScaffoldMessenger.of(context);
                try {
                  await _authService.registerUser(
                    name: nameCtrl.text.trim(),
                    email: emailCtrl.text.trim(),
                    password: passCtrl.text,
                    roleId: 3, // Staff role ID
                    phone: phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadData();
                  if (!mounted) return;
                  scaffoldMessenger.showSnackBar(const SnackBar(content: Text('Staff account created successfully!'), backgroundColor: AppColors.success));
                } catch (e) {
                  if (!mounted) return;
                  scaffoldMessenger.showSnackBar(SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger));
                }
              }
            },
            child: const Text('Create Staff'),
          ),
        ],
      ),
    );
  }

  void _generateQrInvite(UserModel staff) {
    final qrData = 'STAFF_LOGIN:${staff.email}:staff123';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Staff Login QR: ${staff.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.qr_code_2_rounded, size: 140, color: AppColors.primary),
                  const SizedBox(height: 8),
                  Text(
                    staff.name,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  Text(
                    'Role: ${staff.roleName ?? "Staff"}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Staff can scan this QR code on the Stockly Login screen to sign in instantly without typing.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            SelectableText(
              'Login String: $qrData',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: qrData));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Staff QR Login data copied!'), backgroundColor: AppColors.success),
              );
            },
            child: const Text('Copy Data'),
          ),
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppLayout(
      currentRoute: AppRoutes.adminStaff,
      title: 'Staff Management & QR Invitations',
      actions: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
          icon: const Icon(Icons.person_add, size: 16),
          label: const Text('Add Staff'),
          onPressed: _showAddStaffDialog,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _staffList.isEmpty
              ? const Center(child: Text('No staff accounts found.'))
              : ListView.separated(
                  itemCount: _staffList.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, idx) {
                    final staff = _staffList[idx];
                    final isActive = staff.status == 'active';

                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                        child: Text(staff.name.isNotEmpty ? staff.name[0].toUpperCase() : 'S', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                      ),
                      title: Text(staff.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('Email: ${staff.email} | Role: ${staff.roleName ?? "Staff"} | Phone: ${staff.phone ?? "N/A"}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Chip(
                            label: Text(staff.status.toUpperCase(), style: const TextStyle(fontSize: 10, color: Colors.white)),
                            backgroundColor: isActive ? AppColors.success : AppColors.danger,
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.qr_code, color: AppColors.primary),
                            tooltip: 'Generate QR Invitation',
                            onPressed: () => _generateQrInvite(staff),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (val) async {
                              if (val == 'toggle') {
                                final newStatus = isActive ? 'inactive' : 'active';
                                await _staffService.updateStaffStatus(staff.id!, newStatus);
                                _loadData();
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'toggle',
                                child: Text(isActive ? 'Deactivate Account' : 'Activate Account'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
