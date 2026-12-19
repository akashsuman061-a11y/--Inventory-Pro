import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';

class AppTextField extends StatefulWidget {
  final String label;
  final String? hint;
  final TextEditingController? controller;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;
  final void Function(String)? onChanged;
  final int maxLines;
  final bool readOnly;

  // New, all optional
  final String? helperText;
  final int? maxLength;
  final bool enabled;
  final bool autofocus;
  final bool isRequired;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final void Function(String)? onSubmitted;

  const AppTextField({
    super.key,
    required this.label,
    this.hint,
    this.controller,
    this.keyboardType,
    this.obscureText = false,
    this.prefixIcon,
    this.suffixIcon,
    this.validator,
    this.onChanged,
    this.maxLines = 1,
    this.readOnly = false,
    this.helperText,
    this.maxLength,
    this.enabled = true,
    this.autofocus = false,
    this.isRequired = false,
    this.focusNode,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onSubmitted,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  FocusNode? _ownNode;
  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _ownNode?.dispose();
    super.dispose();
  }

  OutlineInputBorder _border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: color == Colors.transparent
        ? BorderSide.none
        : BorderSide(color: color, width: width),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final error = theme.colorScheme.error;
    final focused = _node.hasFocus;
    final textColor = isDark ? Colors.white : AppColors.textPrimary;

    final fill = !widget.enabled || widget.readOnly
        ? (isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.shade100)
        : (focused
        ? primary.withValues(alpha: isDark ? 0.12 : 0.06)
        : (isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
              letterSpacing: 0.3,
              color: focused ? primary : (isDark ? Colors.white70 : AppColors.textPrimary),
            ),
            child: Text.rich(
              TextSpan(
                text: widget.label,
                children: [
                  if (widget.isRequired)
                    TextSpan(text: ' *', style: TextStyle(color: error)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        TextFormField(
          controller: widget.controller,
          focusNode: _node,
          keyboardType: widget.keyboardType,
          obscureText: widget.obscureText,
          maxLines: widget.obscureText ? 1 : widget.maxLines,
          maxLength: widget.maxLength,
          readOnly: widget.readOnly,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          textInputAction: widget.textInputAction,
          textCapitalization: widget.textCapitalization,
          inputFormatters: widget.inputFormatters,
          validator: widget.validator,
          onChanged: widget.onChanged,
          onFieldSubmitted: widget.onSubmitted,
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: textColor),
          decoration: InputDecoration(
            hintText: widget.hint,
            helperText: widget.helperText,
            helperStyle: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : AppColors.textMuted),
            errorStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            counterStyle: TextStyle(fontSize: 10.5, color: isDark ? Colors.white54 : AppColors.textMuted),
            hintStyle: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              color: isDark ? Colors.white38 : AppColors.textMuted,
            ),
            prefixIcon: widget.prefixIcon != null
                ? IconTheme(
              data: IconThemeData(size: 20, color: focused ? primary : primary.withValues(alpha: 0.7)),
              child: widget.prefixIcon!,
            )
                : null,
            suffixIcon: widget.suffixIcon,
            filled: true,
            fillColor: fill,
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            // No outline at rest, a clear ring when focused
            border: _border(Colors.transparent),
            enabledBorder: _border(Colors.transparent),
            disabledBorder: _border(Colors.transparent),
            focusedBorder: _border(primary, 2),
            errorBorder: _border(error.withValues(alpha: 0.7)),
            focusedErrorBorder: _border(error, 2),
          ),
        ),
      ],
    );
  }
}