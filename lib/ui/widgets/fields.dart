// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/money.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import 'common.dart';
import 'effects.dart';

/// Rupee amount input (digits + up to 2 decimals).
class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.controller,
    this.hint = '0',
    this.onChanged,
    this.big = false,
    this.gst = false,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final bool big;

  /// Shows a "+18% GST" button that turns a pre-tax price into the bill amount (899 -> 1,060.82).
  final bool gst;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,2})?'))],
      style: ts(big ? 22 : 16, big ? 800 : 650, p.text, tabular: true),
      decoration: InputDecoration(
        hintText: hint,
        // A prefix widget (not prefixText) so the ₹ shows even before the field is tapped.
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Text('₹', style: ts(big ? 22 : 16, 800, p.accent)),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: !gst
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton(
                  onPressed: () {
                    final v = parsePaise(controller.text);
                    if (v <= 0) return;
                    Haptics.selectionClick();
                    controller.text = paiseToTyped((v * 118 / 100).round());
                    onChanged?.call(controller.text);
                  },
                  child: Text('+18% GST', style: ts(12.5, 750, p.accent)),
                ),
              ),
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.top = 16});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 7),
    child: Text(text, style: ts(13, 700, context.pal.textDim)),
  );
}

/// A row with a title, optional subtitle and a switch.
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, this.sub, required this.value, required this.onChanged});
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      scale: .99,
      onTap: () => onChanged(!value),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(14.5, 700, p.text)),
                  if (sub != null) Text(sub!, style: ts(12.5, 500, p.textDim, height: 1.35)),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged, activeThumbColor: p.onAccent, activeTrackColor: p.accent),
          ],
        ),
      ),
    );
  }
}

/// Sheet chrome: drag handle, title, scrolling body, pinned bottom action.
class SheetScaffold extends StatelessWidget {
  const SheetScaffold({
    super.key,
    required this.title,
    required this.children,
    this.action,
    this.trailing,
    this.bottom,
    this.fixed = false,
  });
  final String title;
  final List<Widget> children;
  final Widget? action;
  final Widget? trailing;

  /// Pinned just above [action] (mode switches live here, in thumb reach, never moving).
  final Widget? bottom;

  /// Fixed height: switching modes inside the sheet never makes it grow or shrink.
  final bool fixed;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final mq = MediaQuery.of(context);
    final column = Column(
      mainAxisSize: fixed ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(4)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
          child: Row(
            children: [
              Expanded(child: Text(title, style: ts(18, 750, p.text))),
              ?trailing,
            ],
          ),
        ),
        Flexible(
          fit: fixed ? FlexFit.tight : FlexFit.loose,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
        if (bottom != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: bottom),
        if (action != null) Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 14), child: action),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: fixed ? SizedBox(height: fixedSheetHeight(mq), child: column) : column,
      ),
    );
  }
}

/// Sheets rise fast and ease into place (Material's "emphasized decelerate"): quick, never bouncy,
/// so a fixed-height sheet never lifts off the bottom edge.
const kSheetCurve = Cubic(.05, .7, .1, 1);

/// One height for every fixed sheet: tall enough for the biggest mode, never taller than the screen allows.
double fixedSheetHeight(MediaQueryData mq) {
  final room = mq.size.height - mq.padding.top - mq.padding.bottom - mq.viewInsets.bottom - 24;
  final want = mq.size.height * .86;
  return want < room ? want : room;
}

Future<T?> showAppSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  // Glass: the sheet is frosted and lets a hint of the screen behind show through.
  backgroundColor: context.pal.look.glass ? Colors.transparent : context.pal.surface,
  sheetAnimationStyle: AnimationStyle(
    duration: context.motion(460),
    curve: kSheetCurve,
    reverseDuration: context.motion(240),
  ),
  builder: (ctx) => ctx.pal.look.glass ? GlassSheet(child: child) : child,
);

/// Frosted sheet background (Appearance > Glass).
class GlassSheet extends StatelessWidget {
  const GlassSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: dark ? .9 : .92),
          ),
          child: child,
        ),
      ),
    );
  }
}

Future<bool> confirm(BuildContext context, String title, String body, {String yes = 'Yes', bool danger = false}) async {
  final p = context.pal;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(
            yes,
            style: TextStyle(color: danger ? p.coral : p.accent, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Thin progress ring with something in the middle (plan items, goals).
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, required this.color, this.size = 48, required this.child});
  final double value;
  final Color color;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: context.motion(900),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: v,
              strokeWidth: 3.5,
              strokeCap: StrokeCap.round,
              backgroundColor: p.surface2,
              color: color,
            ),
            Center(child: c),
          ],
        ),
        child: child,
      ),
    );
  }
}
