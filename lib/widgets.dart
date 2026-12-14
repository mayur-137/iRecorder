import 'package:flutter/material.dart';

import 'theme.dart';

/// Scrolling page: big dot-matrix title, 22 px side padding, room for the bottom bar.
class PageShell extends StatelessWidget {
  final String? title;
  final Widget? header;
  final Widget? trailing;
  final List<Widget> children;

  const PageShell({super.key, this.title, this.header, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 110),
          children: [
            ?header,
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(children: [
                  Expanded(child: Text(title!, style: N.dm(32))),
                  ?trailing,
                ]),
              ),
            ...children,
          ],
        ),
      );
}

/// Small mono caps label.
class NLabel extends StatelessWidget {
  final String text;
  final Color color;
  final EdgeInsetsGeometry padding;

  const NLabel(this.text, {super.key, this.color = N.muted, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => Padding(padding: padding, child: Text(text.toUpperCase(), style: N.mono(color: color)));
}

/// Section label with the space above it used between groups.
class Section extends StatelessWidget {
  final String text;

  const Section(this.text, {super.key});

  @override
  Widget build(BuildContext context) => NLabel(text, padding: const EdgeInsets.fromLTRB(6, 22, 0, 10));
}

/// Outlined rounded box.
class NCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color border;
  final VoidCallback? onTap;

  const NCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 28,
    this.border = N.line,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(color: N.surface, border: Border.all(color: border), borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: box);
  }
}

/// Group of rows inside one outlined box, hairlines between rows.
class NGroup extends StatelessWidget {
  final List<Widget> rows;

  const NGroup({super.key, required this.rows});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(color: N.surface, border: Border.all(color: N.line), borderRadius: BorderRadius.circular(26)),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i < rows.length - 1) const Divider(height: 1, thickness: 1, color: N.line2),
          ],
        ]),
      );
}

/// One row: title (+ optional sub line) and a trailing widget.
class NRow extends StatelessWidget {
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;

  const NRow(this.title, {super.key, this.sub, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: N.tx(15)),
                  if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub!, style: N.tx(11.5, color: N.muted, height: 1.3))),
                ]),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ]),
          ),
        ),
      );
}

/// Nothing-style switch: outline when off, solid white when on.
class NSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const NSwitch({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: value,
        child: GestureDetector(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 48,
            height: 28,
            decoration: BoxDecoration(
              color: value ? N.fg : Colors.transparent,
              border: Border.all(color: value ? N.fg : const Color(0xFF6E6E73)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 160),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.all(3),
                width: 20,
                height: 20,
                decoration: BoxDecoration(shape: BoxShape.circle, color: value ? N.bg : N.muted),
              ),
            ),
          ),
        ),
      );
}

/// Pill button: white (default), red or outlined.
class NButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? fill;
  final Color? textColor;
  final bool outline;
  final double height;

  const NButton(this.label, {super.key, this.icon, this.onTap, this.fill, this.textColor, this.outline = false, this.height = 56});

  @override
  Widget build(BuildContext context) {
    final bg = outline ? Colors.transparent : (fill ?? N.fg);
    final fg = textColor ?? (outline ? N.fg : (fill == N.red ? N.fg : N.bg));
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(height / 2),
            border: outline ? Border.all(color: N.chipLine) : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
            Text(label.toUpperCase(), style: N.tx(height >= 52 ? 15 : 13, color: fg, w: FontWeight.w700).copyWith(letterSpacing: 0.6)),
          ]),
        ),
      ),
    );
  }
}

/// Round outlined icon button.
class NIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool filled;
  final double size;

  const NIconButton({super.key, required this.icon, required this.tooltip, this.onTap, this.filled = false, this.size = 48});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: filled ? N.fg : null, border: filled ? null : Border.all(color: N.chipLine)),
            child: Icon(icon, size: size * 0.42, color: filled ? N.bg : N.fg),
          ),
        ),
      );
}

/// Small selectable chip.
class NChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const NChip(this.label, {super.key, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? N.fg : Colors.transparent,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: selected ? N.fg : N.chipLine),
          ),
          child: Text(label, style: N.tx(13, color: selected ? N.bg : N.fg, w: selected ? FontWeight.w700 : FontWeight.w400)),
        ),
      );
}

/// Segmented choice, outlined, white selected segment.
class NSegments extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  const NSegments({super.key, required this.labels, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: N.surface, border: Border.all(color: N.line), borderRadius: BorderRadius.circular(26)),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == selected ? N.fg : Colors.transparent, borderRadius: BorderRadius.circular(22)),
                  child: Text(labels[i].toUpperCase(),
                      style: N.tx(13, color: i == selected ? N.bg : N.soft, w: i == selected ? FontWeight.w700 : FontWeight.w400).copyWith(letterSpacing: 0.5)),
                ),
              ),
            ),
        ]),
      );
}

/// "- 3 +" stepper with a dot-matrix number.
class Stepper3 extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final int step;
  final String suffix;
  final ValueChanged<int> onChanged;

  const Stepper3({super.key, required this.value, required this.min, required this.max, this.step = 1, this.suffix = '', required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        NIconButton(icon: Icons.remove_rounded, tooltip: 'Less', size: 36, onTap: value - step >= min ? () => onChanged(value - step) : null),
        SizedBox(width: 62, child: Text('$value$suffix', textAlign: TextAlign.center, style: N.dm(22))),
        NIconButton(icon: Icons.add_rounded, tooltip: 'More', size: 36, onTap: value + step <= max ? () => onChanged(value + step) : null),
      ]);
}

/// Dot-grid texture (decoration).
class DotGrid extends StatelessWidget {
  final double width;
  final double height;
  final Color color;

  const DotGrid({super.key, required this.width, required this.height, this.color = const Color(0xFF4A4A4F)});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, height), painter: _DotPainter(color));
}

class _DotPainter extends CustomPainter {
  final Color color;

  _DotPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (double y = 6; y < size.height; y += 12) {
      for (double x = 6; x < size.width; x += 12) {
        canvas.drawCircle(Offset(x, y), 1.4, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Blinking red dot (live indicator).
class BlinkDot extends StatefulWidget {
  final double size;
  final Color color;

  const BlinkDot({super.key, this.size = 8, this.color = N.red});

  @override
  State<BlinkDot> createState() => _BlinkDotState();
}

class _BlinkDotState extends State<BlinkDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 1, end: 0.15).animate(_c),
        child: Container(width: widget.size, height: widget.size, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color)),
      );
}

void previewSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
