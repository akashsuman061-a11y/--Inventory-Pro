import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../providers/auth_provider.dart';
import '../../routes/app_routes.dart';
import '../../core/widgets/login_entrance_animation.dart';
import '../inventory/barcode_scanner_screen.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;

const Duration _introDuration = Duration(milliseconds: 3600);

class _Flyer {
  final IconData icon;
  final Color color;
  final double size;
  final double angle;
  final double extra;
  final double curve;
  final double begin;
  final double span;
  final double rot0;
  final double spins;

  const _Flyer({
    required this.icon,
    required this.color,
    required this.size,
    required this.angle,
    required this.extra,
    required this.curve,
    required this.begin,
    required this.span,
    required this.rot0,
    required this.spins,
  });
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  late final AnimationController _intro;
  late final AnimationController _idle;
  late final AnimationController _shake;
  final GlobalKey _logoKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();
  Offset? _target;
  late final List<_Flyer> _flyers;

  static const List<IconData> _icons = [
    Icons.inventory_2_rounded,
    Icons.shopping_cart_rounded,
    Icons.qr_code_2_rounded,
    Icons.local_shipping_rounded,
    Icons.receipt_long_rounded,
    Icons.category_rounded,
    Icons.sell_rounded,
    Icons.shopping_bag_rounded,
    Icons.label_rounded,
    Icons.store_rounded,
    Icons.payments_rounded,
    Icons.barcode_reader,
    Icons.local_offer_rounded,
    Icons.add_business_rounded,
  ];

  static const List<Color> _colors = [
    Color(0xFF2563EB),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFF6366F1),
    Color(0xFF3B82F6),
    Color(0xFF14B8A6),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
  ];

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(vsync: this, duration: _introDuration);
    _idle = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2400))
      ..repeat(reverse: true);
    _shake = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 520));

    final rnd = math.Random(11);
    _flyers = List.generate(_icons.length, (i) {
      return _Flyer(
        icon: _icons[i],
        color: _colors[i % _colors.length],
        size: 40 + rnd.nextDouble() * 18,
        angle: i * (2 * math.pi / _icons.length) + rnd.nextDouble() * 0.3,
        extra: rnd.nextDouble() * 60,
        curve: (i.isEven ? 1 : -1) * (0.25 + rnd.nextDouble() * 0.25),
        begin: 0.02 + i * 0.02,
        span: 0.32 + rnd.nextDouble() * 0.06,
        rot0: (rnd.nextDouble() - 0.5) * 2.2,
        spins: (i.isEven ? 1 : -1) * (0.5 + rnd.nextDouble() * 0.5),
      );
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureTarget();
      if (MediaQuery.of(context).disableAnimations) {
        _intro.value = 1;
      } else {
        _intro.forward();
      }
    });
  }

  void _measureTarget() {
    final logoCtx = _logoKey.currentContext;
    final stackCtx = _stackKey.currentContext;
    if (logoCtx == null || stackCtx == null) return;
    final logoBox = logoCtx.findRenderObject() as RenderBox;
    final stackBox = stackCtx.findRenderObject() as RenderBox;
    final global = logoBox.localToGlobal(logoBox.size.center(Offset.zero));
    setState(() => _target = stackBox.globalToLocal(global));
  }

  void _skipIntro() {
    if (_intro.isAnimating) {
      _intro.animateTo(1,
          duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _idle.dispose();
    _shake.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.login(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (success && mounted) {
      Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
    } else if (mounted) {
      HapticFeedback.lightImpact();
      _shake.forward(from: 0);
    }
  }

  Future<void> _handleQrLoginScan() async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen(mode: 'add_product')),
    );
    if (!mounted || scanned == null || scanned.trim().isEmpty) return;

    final code = scanned.trim();
    String? email;
    String? password;

    if (code.startsWith('STAFF_LOGIN:')) {
      final parts = code.split(':');
      if (parts.length >= 3) {
        email = parts[1];
        password = parts[2];
      }
    } else if (code.contains('@')) {
      final parts = code.split(':');
      email = parts[0];
      if (parts.length > 1) password = parts[1];
    }

    if (email != null) {
      _emailController.text = email;
      _passwordController.text = password ?? 'staff123';
      HapticFeedback.mediumImpact();
      _handleLogin();
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid Staff QR Code format.'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  void _showForgotPasswordDialog() {
    final emailCtrl = TextEditingController(text: _emailController.text);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Reset Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter your registered email address and we will send you a password reset link.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email Address',
                prefixIcon: Icon(Icons.email_outlined),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            onPressed: () async {
              final email = emailCtrl.text.trim();
              if (email.isEmpty) return;
              try {
                await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Password reset email sent! Check your inbox.'), backgroundColor: AppColors.success),
                  );
                }
              } catch (e) {
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to send reset email: ${e.toString().replaceAll('Exception: ', '')}'), backgroundColor: AppColors.danger),
                  );
                }
              }
            },
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleGoogleLogin() async {
    try {
      final googleProvider = GoogleAuthProvider();
      final userCredential = await FirebaseAuth.instance.signInWithPopup(googleProvider);
      if (userCredential.user != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully signed in with Google: ${userCredential.user!.email}'), backgroundColor: AppColors.success),
        );
        Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
      }
    } catch (e) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Google Sign-In'),
            content: Text('Google Sign-In note: ${e.toString().replaceAll('Exception: ', '')}\nPlease ensure Google Auth is enabled in your Firebase Console authentication providers.'),
            actions: [
              ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
            ],
          ),
        );
      }
    }
  }

  Offset _bezier(Offset start, Offset end, double bend, double t) {
    final dir = end - start;
    final dist = dir.distance == 0 ? 1.0 : dir.distance;
    final perp = Offset(-dir.dy, dir.dx) / dist;
    final control = Offset.lerp(start, end, 0.5)! + perp * (bend * dist * 0.35);
    final a = Offset.lerp(start, control, t)!;
    final b = Offset.lerp(control, end, t)!;
    return Offset.lerp(a, b, t)!;
  }

  Widget _tile(_Flyer f) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [f.color, Color.lerp(f.color, Colors.black, 0.28)!],
        ),
        borderRadius: BorderRadius.circular(f.size * 0.32),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        boxShadow: [
          BoxShadow(
              color: f.color.withValues(alpha: 0.65),
              blurRadius: 18,
              spreadRadius: 1),
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 8,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Center(
          child: Icon(f.icon, color: Colors.white, size: f.size * 0.52)),
    );
  }

  Widget? _flyerAt(
      _Flyer f, double v, Size size, double lag, double opacityMul) {
    final p = ((v - f.begin) / f.span - lag).clamp(0.0, 1.0);
    if (p <= 0 || p >= 1) return null;

    final target = _target ?? size.center(Offset.zero);
    final center = size.center(Offset.zero);
    final radius = size.longestSide * 0.65 + f.extra;
    final start = center + Offset(math.cos(f.angle), math.sin(f.angle)) * radius;

    final e = Curves.easeInOutCubic.transform(p);
    final pos = _bezier(start, target, f.curve, e);
    final scale = 1.0 - 0.75 * e * e;
    final fade =
        (p < 0.1 ? p / 0.1 : (p > 0.9 ? (1 - p) / 0.1 : 1.0)) * opacityMul;
    final rot = f.rot0 * (1 - e) + f.spins * 2 * math.pi * e;

    return Positioned(
      left: pos.dx - f.size / 2,
      top: pos.dy - f.size / 2,
      width: f.size,
      height: f.size,
      child: Opacity(
        opacity: fade.clamp(0.0, 1.0),
        child: Transform(
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateX(e * 0.25)
            ..rotateY(e * 0.25),
          alignment: Alignment.center,
          child: Transform.rotate(
            angle: rot,
            child: Transform.scale(
              scale: scale,
              child: _tile(f),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildFlight(Size size, double v, Color primary) {
    final out = <Widget>[];
    final target = _target ?? size.center(Offset.zero);

    for (final f in _flyers) {
      for (final ghost in const [(0.10, 0.18), (0.05, 0.32)]) {
        final w = _flyerAt(f, v, size, ghost.$1, ghost.$2);
        if (w != null) out.add(w);
      }
    }
    for (final f in _flyers) {
      final w = _flyerAt(f, v, size, 0, 1);
      if (w != null) out.add(w);
    }

    final grow = const Interval(0.10, 0.62, curve: Curves.easeOut).transform(v);
    final logoP = const Interval(0.62, 0.80).transform(v);
    if (grow > 0 && logoP < 1) {
      final r = (14 + 46 * grow) * (1 + 0.06 * math.sin(v * 70));
      out.add(Positioned(
        left: target.dx - r,
        top: target.dy - r,
        width: 2 * r,
        height: 2 * r,
        child: Opacity(
          opacity: (1 - logoP).clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  Colors.white.withValues(alpha: 0.95),
                  primary.withValues(alpha: 0.7),
                  primary.withValues(alpha: 0.0),
                ],
                stops: const [0, 0.45, 1],
              ),
            ),
          ),
        ),
      ));
    }

    if (logoP > 0 && logoP < 1) {
      const base = 92.0;
      final s = 0.5 + logoP * 2.6;
      out.add(Positioned(
        left: target.dx - base / 2,
        top: target.dy - base / 2,
        width: base,
        height: base,
        child: Opacity(
          opacity: ((1 - logoP) * 0.7).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
              ),
            ),
          ),
        ),
      ));
    }
    return out;
  }

  Widget _logoBadge(Color primary, Color accent) {
    return Container(
      width: 82,
      height: 82,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [primary, accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.55),
            blurRadius: 30,
            spreadRadius: 2,
          ),
        ],
      ),
      child: const Icon(
        Icons.inventory_rounded,
        size: 40,
        color: Colors.white,
      ),
    );
  }

  Widget _blob(double size, Color color, double alpha) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
        ),
      ),
    ),
  );

  Widget _buildFormCard(AuthProvider auth, Color primary, Color accent) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F172A).withValues(alpha: 0.88)
                  : Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: Colors.white.withValues(alpha: isDark ? 0.14 : 0.65),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome back',
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.4,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Sign in to your workspace',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '2026 PRO',
                          style: TextStyle(
                            color: primary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  if (auth.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.dangerBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: AppColors.danger.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              color: AppColors.danger, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              auth.errorMessage!,
                              style: const TextStyle(
                                color: AppColors.danger,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  // Dedicated Staff Quick Login Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.qr_code_scanner_rounded, color: AppColors.success, size: 24),
                            SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Staff Quick Login',
                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: AppColors.success),
                                  ),
                                  Text(
                                    'Scan your staff QR code for instant entry',
                                    style: TextStyle(fontSize: 11.5, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.success,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.camera_alt_rounded, size: 18),
                            label: const Text(
                              'Scan Staff QR Code Now',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                            onPressed: _handleQrLoginScan,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text('OR ADMIN SIGN IN', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.grey)),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                    decoration: const InputDecoration(
                      labelText: 'Email Address',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Please enter email address';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) {
                      if (!auth.isLoading) _handleLogin();
                    },
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'Please enter password';
                      }
                      return null;
                    },
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _showForgotPasswordDialog,
                      child: const Text('Forgot Password?', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    width: double.infinity,
                    height: 50,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [primary, accent]),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: primary.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: auth.isLoading ? null : _handleLogin,
                      child: auth.isLoading
                          ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                          : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Sign In',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded,
                              size: 18, color: Colors.white),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: Colors.grey.shade300, width: 1.5),
                        backgroundColor: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
                        foregroundColor: isDark ? Colors.white : Colors.black87,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.g_mobiledata_rounded, size: 28, color: Colors.red),
                      label: const Text(
                        'Sign in with Google',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                      onPressed: _handleGoogleLogin,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text("Don't have an admin account? ",
                            style: TextStyle(fontSize: 13)),
                        TextButton(
                          onPressed: () {
                            Navigator.pushNamed(context, AppRoutes.register);
                          },
                          child: const Text('Register Admin',
                              style: TextStyle(fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ActionChip(
                        avatar: Icon(Icons.admin_panel_settings_rounded,
                            size: 15, color: primary),
                        label: const Text('Admin Demo',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700)),
                        onPressed: () {
                          setState(() {
                            _emailController.text = 'admin@stockmaster.com';
                            _passwordController.text = 'admin123';
                          });
                        },
                      ),
                      const SizedBox(width: 10),
                      ActionChip(
                        avatar: const Icon(Icons.person_rounded,
                            size: 15, color: AppColors.success),
                        label: const Text('Staff Demo',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700)),
                        onPressed: () {
                          setState(() {
                            _emailController.text = 'staff@stockmaster.com';
                            _passwordController.text = 'staff123';
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final primary = Theme.of(context).colorScheme.primary;
    final accent = Theme.of(context).colorScheme.secondary;
    final formCard = LoginEntranceAnimation(child: _buildFormCard(auth, primary, accent));

    return Scaffold(
      backgroundColor: const Color(0xFF060B19),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _skipIntro,
        child: LayoutBuilder(builder: (context, c) {
          final size = Size(c.maxWidth, c.maxHeight);

          return Stack(
            key: _stackKey,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF050814),
                        Color.lerp(const Color(0xFF0A1433), primary, 0.32)!,
                        Color.lerp(const Color(0xFF0E1B42), accent, 0.25)!,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                  top: -140, right: -100, child: _blob(380, primary, 0.35)),
              Positioned(
                  bottom: -160,
                  left: -120,
                  child: _blob(400, const Color(0xFF0EA5E9), 0.22)),

              Positioned.fill(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_intro, _idle, _shake]),
                      child: formCard,
                      builder: (context, card) {
                        final v = _intro.value;
                        final logoP =
                        const Interval(0.62, 0.80).transform(v);
                        final breathe = v >= 1
                            ? 1 +
                            0.03 * Curves.easeInOut.transform(_idle.value)
                            : 1.0;
                        final logoScale =
                            Curves.elasticOut.transform(logoP) * breathe;
                        final textP = Curves.easeOutCubic.transform(
                            const Interval(0.76, 0.90).transform(v));
                        final cardP = Curves.easeOutCubic.transform(
                            const Interval(0.82, 1.0).transform(v));
                        final shakeX = math.sin(_shake.value * math.pi * 6) *
                            10 *
                            (1 - _shake.value);

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              key: _logoKey,
                              width: 92,
                              height: 92,
                              child: Center(
                                child: Transform.scale(
                                  scale: logoScale,
                                  child: _logoBadge(primary, accent),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Opacity(
                              opacity: textP,
                              child: Transform.translate(
                                offset: Offset(0, (1 - textP) * 14),
                                child: const Column(
                                  children: [
                                    Text(
                                      AppConstants.appName,
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        letterSpacing: -0.4,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      'Next-Gen Inventory & POS Suite',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            IgnorePointer(
                              ignoring: cardP < 0.98,
                              child: Opacity(
                                opacity: cardP,
                                child: Transform.translate(
                                  offset: Offset(shakeX, (1 - cardP) * 30),
                                  child: card,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),

              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _intro,
                    builder: (context, _) => Stack(
                      clipBehavior: Clip.hardEdge,
                      children: _buildFlight(size, _intro.value, primary),
                    ),
                  ),
                ),
              ),

              Positioned(
                left: 0,
                right: 0,
                bottom: 20,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _intro,
                    builder: (context, _) {
                      final o = (1 -
                          const Interval(0.55, 0.75)
                              .transform(_intro.value))
                          .clamp(0.0, 1.0);
                      return Opacity(
                        opacity: o * 0.7,
                        child: const Text(
                          'Tap anywhere to skip intro',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}