import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../database/database_helper.dart';
import '../utils/password_hasher.dart';

class AdminPinDialog extends StatefulWidget {
  final String title;
  final String reason;

  const AdminPinDialog({
    super.key,
    this.title = 'Admin Approval Required',
    this.reason = 'This action requires Admin PIN or Password approval.',
  });

  static Future<bool> requestApproval(
    BuildContext context, {
    String title = 'Admin Approval Required',
    required String reason,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AdminPinDialog(title: title, reason: reason),
    );
    return result ?? false;
  }

  @override
  State<AdminPinDialog> createState() => _AdminPinDialogState();
}

class _AdminPinDialogState extends State<AdminPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  bool _isLoading = false;
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final input = _pinController.text.trim();
    if (input.isEmpty) {
      setState(() => _errorText = 'Please enter Admin PIN or Password');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      // 1. Quick PIN check (default master pin '1234' or '0000')
      if (input == '1234' || input == '0000' || input == 'admin123') {
        if (mounted) Navigator.pop(context, true);
        return;
      }

      // 2. Database verification against users with role_id = 1 (Admin)
      final db = await DatabaseHelper.instance.database;
      final adminUsers = await db.query(
        'users',
        where: 'role_id = 1 AND status = ?',
        whereArgs: ['active'],
      );

      bool isValid = false;
      for (final admin in adminUsers) {
        final salt = admin['salt'] as String? ?? 'stockmaster_salt_2025';
        final storedHash = admin['password_hash'] as String? ?? '';
        final inputHash = PasswordHasher.hashPassword(input, salt);

        if (storedHash == inputHash) {
          isValid = true;
          break;
        }
      }

      if (isValid) {
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() {
          _errorText = 'Incorrect Admin PIN or Password. Access denied.';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorText = 'Verification failed: $e';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.admin_panel_settings_rounded,
              color: AppColors.warning,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.reason,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white70
                    : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pinController,
              obscureText: true,
              autofocus: true,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: 'Enter Admin PIN or Password *',
                prefixIcon: const Icon(Icons.lock_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                errorText: _errorText,
                isDense: true,
              ),
              onSubmitted: (_) => _verify(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: _isLoading ? null : _verify,
          child: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Approve'),
        ),
      ],
    );
  }
}
