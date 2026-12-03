import 'package:flutter/material.dart';

import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Live / saved transcript.
/// Tap a word = replay from there. Long-press a word = fix that word.
/// Segment buttons: edit whole sentence, mark correct (✓).
class TranscriptView extends StatefulWidget {
  const TranscriptView({
    super.key,
    required this.segments,
    this.partial = '',
    this.live = false,
    this.onWordTap,
    this.onEditSegment,
    this.onConfirm,
  });

  final List<Segment> segments;
  final String partial;
  final bool live;
  final void Function(Segment seg, Word w)? onWordTap;

  /// Called with the full new text of the segment.
  final void Function(Segment seg, String newText)? onEditSegment;
  final void Function(Segment seg)? onConfirm;

  @override
  State<TranscriptView> createState() => _TranscriptViewState();
}

class _TranscriptViewState extends State<TranscriptView> {
  final _scroll = ScrollController();
  bool _follow = true;
  int _lastCount = 0;
  String _lastPartial = '';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final atEnd =
          _scroll.position.maxScrollExtent - _scroll.position.pixels < 80;
      if (atEnd != _follow) setState(() => _follow = atEnd);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TranscriptView old) {
    super.didUpdateWidget(old);
    final changed = widget.segments.length != _lastCount ||
        widget.partial != _lastPartial;
    _lastCount = widget.segments.length;
    _lastPartial = widget.partial;
    if (changed && _follow && widget.live) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  Future<void> _editWord(Segment seg, int wi) async {
    final cb = widget.onEditSegment;
    if (cb == null) return;
    final w = seg.words[wi];
    final fixed = await askText(context,
        title: 'Fix word', initial: w.text, hint: 'what was actually said');
    if (fixed == null || fixed.isEmpty || fixed == w.text) return;
    final texts = seg.words.map((x) => x.text).toList();
    texts[wi] = fixed;
    cb(seg, texts.join(' '));
  }

  Future<void> _editSentence(Segment seg) async {
    final cb = widget.onEditSegment;
    if (cb == null) return;
    final fixed = await askText(context,
        title: 'Fix sentence', initial: seg.text, maxLines: 4);
    if (fixed == null || fixed.isEmpty || fixed == seg.text) return;
    cb(seg, fixed);
  }

  @override
  Widget build(BuildContext context) {
    final segs = widget.segments;
    final itemCount = segs.length + 1;
    if (segs.isEmpty && widget.partial.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            widget.live ? 'LISTENING...' : 'NO TEXT YET',
            style: Retro.h2(Retro.dim),
          ),
        ),
      );
    }
    return Stack(
      children: [
        ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
          itemCount: itemCount,
          itemBuilder: (ctx, i) {
            if (i == segs.length) return _partialRow();
            final seg = segs[i];
            final prevEnd = i > 0 ? segs[i - 1].lEnd : 0.0;
            final gap = seg.lStart - prevEnd;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (i > 0 && gap > 4)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '-- skipped ${fmtClock(gap)} --',
                      textAlign: TextAlign.center,
                      style: Retro.small(Retro.amber),
                    ),
                  ),
                _segmentRow(seg),
              ],
            );
          },
        ),
        if (!_follow && widget.live)
          Positioned(
            right: 12,
            bottom: 12,
            child: RetroButton(
              label: '▼ live',
              small: true,
              onTap: () {
                setState(() => _follow = true);
                _scroll.jumpTo(_scroll.position.maxScrollExtent);
              },
            ),
          ),
      ],
    );
  }

  Widget _segmentRow(Segment seg) {
    final canEdit = widget.onEditSegment != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
      decoration: BoxDecoration(
        color: seg.confirmed ? const Color(0xFFF1FBF8) : Retro.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Retro.line, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: seg.confirmed
                      ? Retro.mint
                      : seg.edited
                          ? Retro.amber
                          : Retro.line,
                ),
              ),
              Text(fmtClock(seg.lStart), style: Retro.small()),
              const Spacer(),
              if (canEdit)
                _iconBtn(Icons.edit, () => _editSentence(seg)),
              if (widget.onConfirm != null)
                _iconBtn(
                  seg.confirmed ? Icons.check_box : Icons.check_box_outline_blank,
                  seg.confirmed ? null : () => widget.onConfirm!(seg),
                  color: seg.confirmed ? Retro.glow : Retro.dim,
                ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              for (var wi = 0; wi < seg.words.length; wi++)
                GestureDetector(
                  onTap: widget.onWordTap == null
                      ? null
                      : () => widget.onWordTap!(seg, seg.words[wi]),
                  onLongPress: canEdit ? () => _editWord(seg, wi) : null,
                  child: Text(
                    wi == 0 ? _cap(seg.words[wi].text) : seg.words[wi].text,
                    style: Retro.body(
                        seg.words[wi].edited ? Retro.amber : Retro.glow, 24),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _partialRow() {
    if (!widget.live) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        children: [
          if (widget.partial.isNotEmpty)
            Text(widget.partial, style: Retro.body(Retro.dim, 24)),
          const BlinkCursor(),
        ],
      ),
    );
  }

  Widget _iconBtn(IconData i, VoidCallback? onTap, {Color color = Retro.dim}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(i, size: 20, color: color),
      ),
    );
  }

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
