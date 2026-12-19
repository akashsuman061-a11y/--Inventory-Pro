import 'package:flutter/material.dart';

class AppButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool isOutlined;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? textColor;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.isOutlined = false,
    this.icon,
    this.backgroundColor,
    this.textColor,
  });

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final enabled = !widget.isLoading && widget.onPressed != null;
    final still = MediaQuery.disableAnimationsOf(context);
    final foreground = widget.isOutlined
        ? widget.textColor ?? primary
        : widget.textColor ?? Colors.white;

    const shape = StadiumBorder();
    const padding = EdgeInsets.symmetric(horizontal: 22, vertical: 15);
    const textStyle = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800);

    // Spinner replaces the icon while loading
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: foreground),
          ),
          const SizedBox(width: 10),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 19),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );

    final Widget button = widget.isOutlined
        ? OutlinedButton(
      onPressed: enabled ? widget.onPressed : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: foreground,
        side: BorderSide(color: foreground.withValues(alpha: 0.35), width: 1.4),
        shape: shape,
        padding: padding,
        textStyle: textStyle,
      ),
      child: content,
    )
        : ElevatedButton(
      onPressed: enabled ? widget.onPressed : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: widget.backgroundColor ?? primary,
        foregroundColor: foreground,
        // Keep the colour visible while the spinner is showing
        disabledBackgroundColor: widget.isLoading
            ? (widget.backgroundColor ?? primary).withValues(alpha: 0.75)
            : null,
        disabledForegroundColor: widget.isLoading ? foreground : null,
        elevation: 0,
        shape: shape,
        padding: padding,
        textStyle: textStyle,
      ),
      child: content,
    );

    // Small press-down effect
    return Listener(
      onPointerDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && !still ? 0.96 : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        child: button,
      ),
    );
  }
}