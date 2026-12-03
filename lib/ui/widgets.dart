import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Chunky 3D pixel button: a top face sitting on a darker "side" block.
/// Pressing pushes the face down onto the side.
class RetroButton extends StatefulWidget {
  const RetroButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.face = Retro.green,
    this.side = Retro.greenDark,
    this.textColor = Retro.bg,
    this.expand = false,
    this.small = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color face;
  final Color side;
  final Color textColor;
  final bool expand;
  final bool small;

  @override
  State<RetroButton> createState() => _RetroButtonState();
}

class _RetroButtonState extends State<RetroButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final depth = widget.small ? 4.0 : 6.0;
    final face = enabled ? widget.face : const Color(0xFF1A2A1F);
    final side = enabled ? widget.side : const Color(0xFF0D150F);
    final fg = enabled ? widget.textColor : Retro.dim;
    final pad = widget.small
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 18, vertical: 16);

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, color: fg, size: widget.small ? 16 : 20),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            widget.label.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: Retro.pixel,
              fontSize: widget.small ? 9 : 11,
              color: fg,
              height: 1.4,
            ),
          ),
        ),
      ],
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _down = false);
              HapticFeedback.lightImpact();
              widget.onTap!();
            }
          : null,
      child: Padding(
        padding: EdgeInsets.only(bottom: depth),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // side / shadow block
            Positioned.fill(
              top: depth,
              bottom: -depth,
              child: Container(
                decoration: BoxDecoration(
                  color: side,
                  border: Border.all(color: Colors.black, width: 2),
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 50),
              transform:
                  Matrix4.translationValues(0, _down ? depth : 0, 0),
              padding: pad,
              decoration: BoxDecoration(
                color: face,
                border: Border.all(color: Colors.black, width: 2),
              ),
              foregroundDecoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                      color: Colors.white..withOpacity(0.25), width: 3),
                  left: BorderSide(
                      color: Colors.white..withOpacity(0.12), width: 3),
                ),
              ),
              child: content,
            ),
          ],
        ),
      ),
    );
  }
}

/// Big hold-to-pause button.
/// Hold = paused. Release = resume. Slide up while holding = lock paused;
/// tap again to unlock.
class HoldPauseButton extends StatefulWidget {
  const HoldPauseButton({
    super.key,
    required this.paused,
    required this.onPause,
    required this.onResume,
    this.enabled = true,
  });

  final bool paused;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final bool enabled;

  @override
  State<HoldPauseButton> createState() => _HoldPauseButtonState();
}

class _HoldPauseButtonState extends State<HoldPauseButton> {
  bool _holding = false;
  bool _locked = false;
  double _startY = 0;

  void _down(PointerDownEvent e) {
    if (!widget.enabled) return;
    if (_locked) {
      // tap while locked = unlock + resume
      setState(() => _locked = false);
      HapticFeedback.mediumImpact();
      widget.onResume();
      return;
    }
    _startY = e.position.dy;
    setState(() => _holding = true);
    HapticFeedback.heavyImpact();
    widget.onPause();
  }

  void _move(PointerMoveEvent e) {
    if (!_holding || _locked) return;
    if (_startY - e.position.dy > 70) {
      setState(() => _locked = true);
      HapticFeedback.mediumImpact();
    }
  }

  void _up(PointerEvent e) {
    if (!_holding) return;
    setState(() => _holding = false);
    if (!_locked) {
      HapticFeedback.lightImpact();
      widget.onResume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pausedLook = widget.paused || _holding || _locked;
    final face = !widget.enabled
        ? const Color(0xFF1A2A1F)
        : pausedLook
            ? Retro.amber
            : Retro.green;
    final side = pausedLook ? const Color(0xFF7A5A10) : Retro.greenDark;
    final label = _locked
        ? 'LOCKED\nTAP TO RESUME'
        : _holding
            ? 'PAUSED\n(SLIDE UP TO LOCK)'
            : 'HOLD TO\nSKIP AUDIO';
    final pressed = _holding;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_holding && !_locked)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('▲ LOCK', style: Retro.h2(Retro.amber)),
          ),
        Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: SizedBox(
            width: 220,
            height: 120,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 10,
                  bottom: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: side,
                      border: Border.all(color: Colors.black, width: 3),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 60),
                  left: 0,
                  right: 0,
                  top: pressed ? 10 : 0,
                  bottom: pressed ? 0 : 10,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: face,
                      border: Border.all(color: Colors.black, width: 3),
                    ),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: Retro.pixel,
                        fontSize: 11,
                        height: 1.7,
                        color: Retro.bg,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Bordered pixel panel.
class RetroPanel extends StatelessWidget {
  const RetroPanel({
    super.key,
    required this.child,
    this.title,
    this.padding = const EdgeInsets.all(14),
    this.borderColor = Retro.greenDark,
  });

  final Widget child;
  final String? title;
  final EdgeInsets padding;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Retro.panel,
        border: Border.all(color: borderColor, width: 2),
        boxShadow: const [
          BoxShadow(color: Retro.greenDeep, offset: Offset(4, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Container(
              color: borderColor,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(title!.toUpperCase(), style: Retro.h2()),
            ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Faint CRT scanlines drawn over a child.
class Scanlines extends StatelessWidget {
  const Scanlines({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: _ScanPainter())),
        ),
      ],
    );
  }
}

class _ScanPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.black.withOpacity(0.18);
    for (double y = 0; y < size.height; y += 3) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Simple retro dialog that asks for text.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  int maxLines = 1,
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => retroDialog(
      ctx,
      title: title,
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: maxLines,
        style: Retro.body(),
        cursorColor: Retro.glow,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        RetroButton(
          label: 'Cancel',
          small: true,
          face: Retro.panelHi,
          side: Retro.greenDeep,
          textColor: Retro.glow,
          onTap: () => Navigator.pop(ctx),
        ),
        RetroButton(
          label: 'Save',
          small: true,
          onTap: () => Navigator.pop(ctx, ctrl.text.trim()),
        ),
      ],
    ),
  );
}

Future<bool> askConfirm(BuildContext context, String title, String msg) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => retroDialog(
      ctx,
      title: title,
      content: Text(msg, style: Retro.body()),
      actions: [
        RetroButton(
          label: 'No',
          small: true,
          face: Retro.panelHi,
          side: Retro.greenDeep,
          textColor: Retro.glow,
          onTap: () => Navigator.pop(ctx, false),
        ),
        RetroButton(
            label: 'Yes', small: true, onTap: () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  return r ?? false;
}

Widget retroDialog(
  BuildContext ctx, {
  required String title,
  required Widget content,
  List<Widget> actions = const [],
}) {
  return Dialog(
    backgroundColor: Retro.panel,
    shape: const RoundedRectangleBorder(
      side: BorderSide(color: Retro.green, width: 2),
      borderRadius: BorderRadius.zero,
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title.toUpperCase(), style: Retro.h2()),
          const SizedBox(height: 14),
          Flexible(child: SingleChildScrollView(child: content)),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 6,
            children: actions,
          ),
        ],
      ),
    ),
  );
}

/// Blinking cursor block for the "live" look.
class BlinkCursor extends StatefulWidget {
  const BlinkCursor({super.key});
  @override
  State<BlinkCursor> createState() => _BlinkCursorState();
}

class _BlinkCursorState extends State<BlinkCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1000))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Opacity(
        opacity: _c.value < 0.5 ? 1 : 0,
        child: Container(width: 10, height: 18, color: Retro.glow),
      ),
    );
  }
}
