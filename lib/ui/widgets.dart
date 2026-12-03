import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Solid rounded button. Presses with a small scale, no 3D block.
/// Same parameters as before so no screen needs editing: [side] is now the
/// shadow tint rather than a visible side face.
class RetroButton extends StatefulWidget {
  const RetroButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.face = Retro.green,
    this.side = Retro.greenDark,
    this.textColor = Colors.white,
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
    final face = enabled ? widget.face : Retro.panelHi;
    final fg = enabled ? widget.textColor : Retro.dim;
    final light = face.computeLuminance() > 0.6;
    final pad = widget.small
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 11)
        : const EdgeInsets.symmetric(horizontal: 22, vertical: 16);
    final radius = BorderRadius.circular(widget.small ? 13 : 16);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _down = false);
              HapticFeedback.selectionClick();
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? 0.965 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: widget.expand ? double.infinity : null,
          padding: pad,
          decoration: BoxDecoration(
            color: face,
            borderRadius: radius,
            border: light
                ? Border.all(color: Retro.line, width: 1.4)
                : null,
            boxShadow: enabled && !light
                ? [
                    BoxShadow(
                      color: widget.side.withOpacity(_down ? 0.16 : 0.30),
                      blurRadius: _down ? 8 : 16,
                      offset: Offset(0, _down ? 2 : 6),
                    )
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, color: fg, size: widget.small ? 17 : 19),
                const SizedBox(width: 9),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: Retro.pixel,
                    fontSize: widget.small ? 13 : 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Big hold-to-pause control. Hold = paused, release = resume,
/// slide up while holding = lock.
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
      HapticFeedback.selectionClick();
      widget.onResume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.paused || _holding || _locked;
    final face = !widget.enabled
        ? Retro.panelHi
        : active
            ? Retro.amber
            : Retro.green;
    final fg = widget.enabled ? Colors.white : Retro.dim;
    final label = _locked
        ? 'Locked · tap to resume'
        : _holding
            ? 'Paused · slide up to lock'
            : 'Hold to skip audio';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedOpacity(
          opacity: _holding && !_locked ? 1 : 0,
          duration: const Duration(milliseconds: 150),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.keyboard_arrow_up,
                    size: 18, color: Retro.amber),
                Text('lock', style: Retro.small(Retro.amber)),
              ],
            ),
          ),
        ),
        Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: AnimatedScale(
            scale: _holding ? 0.97 : 1,
            duration: const Duration(milliseconds: 110),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 215,
              height: 104,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: face,
                borderRadius: BorderRadius.circular(26),
                boxShadow: widget.enabled
                    ? [
                        BoxShadow(
                          color: (active ? Retro.amber : Retro.green)
                              .withOpacity(_holding ? 0.18 : 0.34),
                          blurRadius: _holding ? 10 : 22,
                          offset: Offset(0, _holding ? 3 : 9),
                        )
                      ]
                    : null,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(active ? Icons.pause_rounded : Icons.mic_rounded,
                      color: fg, size: 30),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: Retro.pixel,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: fg,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Solid white card with a soft shadow and an optional small title.
class RetroPanel extends StatelessWidget {
  const RetroPanel({
    super.key,
    required this.child,
    this.title,
    this.padding = const EdgeInsets.all(16),
    this.borderColor = Retro.line,
  });

  final Widget child;
  final String? title;
  final EdgeInsets padding;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    // callers pass an accent colour to flag a panel; a neutral line colour
    // means "no accent"
    final accent = borderColor == Retro.line || borderColor == Retro.greenDark
        ? null
        : borderColor;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Retro.panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: accent == null ? Retro.line : accent.withOpacity(0.45),
            width: 1.4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x146D4AFF),
            blurRadius: 18,
            offset: Offset(0, 6),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                  padding.left, padding.top, padding.right, 0),
              child: Row(
                children: [
                  if (accent != null) ...[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: accent, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      title!.toUpperCase(),
                      style: Retro.h2(accent ?? Retro.dim),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: title == null
                ? padding
                : EdgeInsets.fromLTRB(
                    padding.left, 10, padding.right, padding.bottom),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Was CRT scanlines. Kept so screens compile; now it just passes through.
class Scanlines extends StatelessWidget {
  const Scanlines({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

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
        cursorColor: Retro.green,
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
    elevation: 0,
    insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: const TextStyle(
                fontFamily: Retro.pixel,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Retro.glow,
              )),
          const SizedBox(height: 16),
          Flexible(child: SingleChildScrollView(child: content)),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: actions,
          ),
        ],
      ),
    ),
  );
}

/// Soft pulsing caret shown at the end of the live transcript.
class BlinkCursor extends StatefulWidget {
  const BlinkCursor({super.key});
  @override
  State<BlinkCursor> createState() => _BlinkCursorState();
}

class _BlinkCursorState extends State<BlinkCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _c, curve: Curves.easeInOut),
      child: Container(
        width: 9,
        height: 19,
        decoration: BoxDecoration(
          color: Retro.green,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}
