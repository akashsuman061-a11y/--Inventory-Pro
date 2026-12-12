import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';

class GstCalculatorScreen extends StatefulWidget {
  const GstCalculatorScreen({super.key});

  @override
  State<GstCalculatorScreen> createState() => _GstCalculatorScreenState();
}

class _GstCalculatorScreenState extends State<GstCalculatorScreen> {
  final _amountController = TextEditingController(text: '1000');
  double _gstRate = 18.0;
  bool _isInclusive = false;
  String _gstType = 'CGST+SGST'; // 'CGST+SGST' or 'IGST'

  static const List<double> _gstSlabs = [0.0, 5.0, 12.0, 18.0, 28.0];

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  // ───────────────────────────── 2026 style helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;

  BoxDecoration _cardDeco(BuildContext c, {Color? borderAccent}) {
    final dark = _isDark(c);
    final primary = Theme.of(c).colorScheme.primary;
    return BoxDecoration(
      color: Theme.of(c).cardColor,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: borderAccent != null
            ? borderAccent.withValues(alpha: 0.35)
            : (dark ? Colors.white.withValues(alpha: 0.08) : AppColors.border),
      ),
      boxShadow: dark
          ? null
          : [
              BoxShadow(
                color: primary.withValues(alpha: 0.045),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
    );
  }

  InputDecoration _inputDeco(String label, IconData icon, {String? hint}) {
    final dark = _isDark(context);
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: AppColors.primary),
      filled: true,
      fillColor: dark ? Colors.white10 : Colors.grey.shade50,
      border: border(Colors.grey.shade300),
      enabledBorder: border(Colors.grey.shade300),
      focusedBorder: border(AppColors.primary),
    );
  }

  Widget _glow(double size, double alpha, {Color color = Colors.white}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: alpha),
        ),
      );

  Widget _heroDivider() => Container(
    width: 1,
    height: 36,
    color: Colors.white.withValues(alpha: 0.20),
  );

  Widget _heroStat(IconData icon, String label, String value) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 13, color: Colors.white70),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final inputVal = double.tryParse(_amountController.text) ?? 0.0;

    double taxableAmount = 0.0;
    double gstAmount = 0.0;
    double totalAmount = 0.0;

    if (_isInclusive) {
      totalAmount = inputVal;
      taxableAmount = totalAmount / (1 + (_gstRate / 100));
      gstAmount = totalAmount - taxableAmount;
    } else {
      taxableAmount = inputVal;
      gstAmount = taxableAmount * (_gstRate / 100);
      totalAmount = taxableAmount + gstAmount;
    }

    final cgst = _gstType == 'CGST+SGST' ? gstAmount / 2 : 0.0;
    final sgst = _gstType == 'CGST+SGST' ? gstAmount / 2 : 0.0;
    final igst = _gstType == 'IGST' ? gstAmount : 0.0;

    return AppLayout(
      currentRoute: AppRoutes.gstCalculator,
      title: 'Dedicated GST Calculator',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Reset Calculator',
          onPressed: () {
            setState(() {
              _amountController.text = '1000';
              _gstRate = 18.0;
              _isInclusive = false;
              _gstType = 'CGST+SGST';
            });
          },
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 44),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Reveal(
                  index: 0,
                  child: _buildRoyalHero(
                    taxableAmount: taxableAmount,
                    gstAmount: gstAmount,
                    totalAmount: totalAmount,
                    symbol: symbol,
                  ),
                ),
                const SizedBox(height: 14),
                _Reveal(
                  index: 1,
                  child: _buildInputCard(context, symbol),
                ),
                const SizedBox(height: 14),
                _Reveal(
                  index: 2,
                  child: _buildBreakdownCard(
                    context: context,
                    symbol: symbol,
                    taxableAmount: taxableAmount,
                    gstAmount: gstAmount,
                    cgst: cgst,
                    sgst: sgst,
                    igst: igst,
                    totalAmount: totalAmount,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── hero banner ─────────────────────────────

  Widget _buildRoyalHero({
    required double taxableAmount,
    required double gstAmount,
    required double totalAmount,
    required String symbol,
  }) {
    final modeText = _isInclusive ? 'TAX INCLUSIVE' : 'TAX EXCLUSIVE';
    final slabLabel =
    _gstRate == 0.0 ? '0% Exempt' : '${_gstRate.toStringAsFixed(0)}% Slab';

    final primary = Theme.of(context).colorScheme.primary;
    final accent = Theme.of(context).colorScheme.secondary;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primary,
              Color.lerp(primary, const Color(0xFF4F46E5), 0.45)!,
              Color.lerp(primary, accent, 0.55)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: primary.withValues(alpha: 0.28),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -55,
              top: -65,
              child: _glow(210, 0.14, color: Colors.white),
            ),
            Positioned(
              left: -45,
              bottom: -85,
              child: _glow(190, 0.08, color: Colors.white),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Icon(
                          Icons.calculate_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Primary GST & Tax Studio',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$modeText • $_gstType',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'FINAL GRAND TOTAL ($slabLabel)',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 11,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _CountUp(
                    value: totalAmount,
                    format: (v) => Formatters.currency(v, symbol: symbol),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Instant split across taxable value and GST components',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _heroStat(
                          Icons.receipt_long_rounded,
                          'Taxable',
                          Formatters.currency(taxableAmount, symbol: symbol),
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.percent_rounded,
                          'Total GST',
                          Formatters.currency(gstAmount, symbol: symbol),
                        ),
                        _heroDivider(),
                        _heroStat(
                          Icons.verified_rounded,
                          'Grand Total',
                          Formatters.currency(totalAmount, symbol: symbol),
                        ),
                      ],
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

  // ───────────────────────────── input & controls card ─────────────────────────────

  Widget _buildInputCard(BuildContext context, String symbol) {
    final dark = _isDark(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Advanced GST Calculator',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Enter base or inclusive amount and select tax slab & supply type.',
                      style: TextStyle(fontSize: 12, color: _muted(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 18),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            decoration: _inputDeco(
              _isInclusive
                  ? 'Total Amount (Inclusive)'
                  : 'Amount (Exclusive / Taxable)',
              Icons.attach_money_rounded,
              hint: 'e.g. 1000',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Text(
            'Quick GST Slab (%)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _muted(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final rate in _gstSlabs)
                ChoiceChip(
                  label: Text(
                    rate == 0.0 ? '0% (Exempt)' : '${rate.toStringAsFixed(0)}%',
                  ),
                  selected: _gstRate == rate,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  backgroundColor:
                  dark ? Colors.white10 : Colors.grey.shade100,
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(
                    color: _gstRate == rate ? Colors.white : _muted(context),
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                  onSelected: (_) => setState(() => _gstRate = rate),
                ),
            ],
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<double>(
            initialValue: _gstRate,
            decoration: _inputDeco('GST Rate (%)', Icons.percent_rounded),
            items: const [
              DropdownMenuItem(value: 0.0, child: Text('0% (Exempt)')),
              DropdownMenuItem(value: 5.0, child: Text('5%')),
              DropdownMenuItem(value: 12.0, child: Text('12%')),
              DropdownMenuItem(value: 18.0, child: Text('18%')),
              DropdownMenuItem(value: 28.0, child: Text('28%')),
            ],
            onChanged: (val) => setState(() => _gstRate = val ?? 18.0),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.16),
              ),
            ),
            child: SwitchListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              title: const Text(
                'Tax Inclusive Pricing Mode',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              subtitle: Text(
                _isInclusive
                    ? 'Input amount includes GST'
                    : 'Input amount is exclusive of GST',
                style: TextStyle(fontSize: 12, color: _muted(context)),
              ),
              value: _isInclusive,
              onChanged: (val) => setState(() => _isInclusive = val),
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _gstType,
            decoration: _inputDeco(
              'GST Transaction Type',
              Icons.swap_horiz_rounded,
            ),
            items: const [
              DropdownMenuItem(
                value: 'CGST+SGST',
                child: Text('Intra-State (CGST + SGST)'),
              ),
              DropdownMenuItem(
                value: 'IGST',
                child: Text('Inter-State (IGST)'),
              ),
            ],
            onChanged: (val) => setState(() => _gstType = val ?? 'CGST+SGST'),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── breakdown card ─────────────────────────────

  Widget _buildBreakdownCard({
    required BuildContext context,
    required String symbol,
    required double taxableAmount,
    required double gstAmount,
    required double cgst,
    required double sgst,
    required double igst,
    required double totalAmount,
  }) {
    final halfRate = _gstRate / 2;
    final halfRateStr = halfRate % 1 == 0
        ? halfRate.toStringAsFixed(0)
        : halfRate.toStringAsFixed(1);
    final rateStr = _gstRate % 1 == 0
        ? _gstRate.toStringAsFixed(0)
        : _gstRate.toStringAsFixed(1);

    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDeco(context, borderAccent: primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.receipt_rounded,
                  color: primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Tax Computation Breakdown',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.18),
              ),
            ),
            child: Column(
              children: [
                _calcRow(
                  context,
                  'Taxable Amount:',
                  Formatters.currency(taxableAmount, symbol: symbol),
                ),
                const SizedBox(height: 10),
                if (_gstType == 'CGST+SGST') ...[
                  _calcRow(
                    context,
                    'CGST ($halfRateStr%):',
                    Formatters.currency(cgst, symbol: symbol),
                    valueColor: AppColors.info,
                  ),
                  const SizedBox(height: 10),
                  _calcRow(
                    context,
                    'SGST ($halfRateStr%):',
                    Formatters.currency(sgst, symbol: symbol),
                    valueColor: AppColors.info,
                  ),
                ] else ...[
                  _calcRow(
                    context,
                    'IGST ($rateStr%):',
                    Formatters.currency(igst, symbol: symbol),
                    valueColor: AppColors.info,
                  ),
                ],
                const SizedBox(height: 10),
                _calcRow(
                  context,
                  'Total GST Amount:',
                  Formatters.currency(gstAmount, symbol: symbol),
                  bold: true,
                  valueColor: AppColors.primary,
                ),
                const Divider(height: 22),
                _calcRow(
                  context,
                  'Final Grand Total:',
                  Formatters.currency(totalAmount, symbol: symbol),
                  bold: true,
                  valueColor: AppColors.success,
                  fontSize: 18.5,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _calcRow(
      BuildContext context,
      String label,
      String value, {
        bool bold = false,
        Color? valueColor,
        double fontSize = 14,
      }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              color: _muted(context),
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            color: valueColor ?? Theme.of(context).textTheme.bodyLarge?.color,
          ),
        ),
      ],
    );
  }
}

class _Reveal extends StatelessWidget {
  final int index;
  final Widget child;
  const _Reveal({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 80),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 16),
          child: c,
        ),
      ),
      child: child,
    );
  }
}

class _CountUp extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle? style;
  const _CountUp({required this.value, required this.format, this.style});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(format(v), style: style, maxLines: 1),
    );
  }
}