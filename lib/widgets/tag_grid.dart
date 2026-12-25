import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/category.dart';

/// Tags in rows. Hold one and drag it to move it, like an app on the home
/// screen of a phone; the others make room as it passes.
class TagGrid extends StatefulWidget {
  final List<Category> tags;
  final double tileSize;
  final double spacing;

  /// Where a row that is not full sits.
  final WrapAlignment alignment;

  /// Takes the first place and cannot be moved.
  final Widget? leading;
  final Widget Function(Category tag) tileBuilder;
  final ValueChanged<List<Category>> onMoved;

  /// Called when a tag is held and let go without being moved.
  final ValueChanged<Category>? onHold;

  const TagGrid({
    super.key,
    required this.tags,
    required this.tileSize,
    required this.tileBuilder,
    required this.onMoved,
    this.spacing = 10,
    this.alignment = WrapAlignment.start,
    this.leading,
    this.onHold,
  });

  @override
  State<TagGrid> createState() => _TagGridState();
}

class _TagGridState extends State<TagGrid> {
  static const _slide = Duration(milliseconds: 200);

  late List<Category> _tags = [...widget.tags];
  final _area = GlobalKey();
  EdgeDraggingAutoScroller? _autoScroll;

  int? _heldId;
  bool _dragged = false;

  /// The finger, on the screen and within the held tile.
  Offset _finger = Offset.zero;
  Offset _grip = Offset.zero;

  int _columns = 1;
  double _width = 0;

  int get _fixed => widget.leading == null ? 0 : 1;
  double get _step => widget.tileSize + widget.spacing;

  @override
  void didUpdateWidget(TagGrid old) {
    super.didUpdateWidget(old);
    final ids = widget.tags.map((t) => t.id).toSet();
    final sameTags =
        ids.length == _tags.length && _tags.every((t) => ids.contains(t.id));
    // A reload must not pull a tag out from under the finger.
    if (_heldId != null && sameTags) return;
    _heldId = null;
    _tags = [...widget.tags];
  }

  @override
  void dispose() {
    _autoScroll?.stopAutoScroll();
    super.dispose();
  }

  Offset _slot(int index) {
    final count = _tags.length + _fixed;
    final row = index ~/ _columns;
    final inRow = math.min(_columns, count - row * _columns);
    final free = _width - (inRow * _step - widget.spacing);
    final start = switch (widget.alignment) {
      WrapAlignment.end => free,
      WrapAlignment.center => free / 2,
      _ => 0.0,
    };
    return Offset(start + (index % _columns) * _step, row * _step);
  }

  Offset _heldAt() {
    final box = _area.currentContext?.findRenderObject() as RenderBox?;
    return (box?.globalToLocal(_finger) ?? Offset.zero) - _grip;
  }

  void _pickUp(Category tag, LongPressStartDetails details) {
    HapticFeedback.mediumImpact();
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    _autoScroll = scrollable == null
        ? null
        : EdgeDraggingAutoScroller(
            scrollable,
            velocityScalar: 30,
            onScrollViewScrolled: () {
              if (mounted && _heldId != null) _follow();
            },
          );
    setState(() {
      _heldId = tag.id;
      _dragged = false;
      _finger = details.globalPosition;
      _grip = details.localPosition;
    });
  }

  void _drag(LongPressMoveUpdateDetails details) {
    if (_heldId == null) return;
    _finger = details.globalPosition;
    if (details.offsetFromOrigin.distance > 10) _dragged = true;
    _follow();
  }

  /// Keeps the held tag under the finger and in the place nearest to it.
  void _follow() {
    final at = _heldAt();
    var nearest = _fixed;
    for (var i = _fixed; i < _tags.length + _fixed; i++) {
      if ((_slot(i) - at).distance < (_slot(nearest) - at).distance) {
        nearest = i;
      }
    }
    final from = _tags.indexWhere((t) => t.id == _heldId);
    if (from < 0) return;
    setState(() {
      if (_dragged && nearest - _fixed != from) {
        HapticFeedback.selectionClick();
        _tags.insert(nearest - _fixed, _tags.removeAt(from));
      }
    });
    if (_dragged) {
      _autoScroll?.startAutoScrollIfNecessary(
        Rect.fromCenter(
          center: _finger,
          width: widget.tileSize,
          height: widget.tileSize,
        ),
      );
    }
  }

  void _drop(Category tag) {
    if (_heldId == null) return;
    _autoScroll?.stopAutoScroll();
    setState(() => _heldId = null);
    if (!_dragged) {
      widget.onHold?.call(tag);
      return;
    }
    for (var i = 0; i < _tags.length; i++) {
      if (_tags[i].id != widget.tags[i].id) {
        widget.onMoved([..._tags]);
        return;
      }
    }
  }

  void _cancel() {
    if (_heldId == null) return;
    _autoScroll?.stopAutoScroll();
    setState(() {
      _heldId = null;
      _tags = [...widget.tags];
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _width = constraints.maxWidth;
      _columns = math.max(
        1,
        ((_width + widget.spacing + 0.01) / _step).floor(),
      );
      final count = _tags.length + _fixed;
      final rows = (count / _columns).ceil();
      final leading = widget.leading;
      return SizedBox(
        key: _area,
        width: _width,
        height: math.max(0, rows * _step - widget.spacing),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (leading != null)
              Positioned(
                left: _slot(0).dx,
                top: 0,
                width: widget.tileSize,
                height: widget.tileSize,
                child: leading,
              ),
            // The held tag comes last, to be drawn over the others.
            for (final (i, tag) in _tags.indexed)
              if (tag.id != _heldId) _tile(tag, _slot(i + _fixed)),
            for (final tag in _tags)
              if (tag.id == _heldId) _tile(tag, _heldAt()),
          ],
        ),
      );
    },
  );

  Widget _tile(Category tag, Offset at) {
    final held = tag.id == _heldId;
    return AnimatedPositioned(
      key: ValueKey(tag.id),
      duration: held ? Duration.zero : _slide,
      curve: Curves.easeOutCubic,
      left: at.dx,
      top: at.dy,
      width: widget.tileSize,
      height: widget.tileSize,
      child: GestureDetector(
        onLongPressStart: (details) => _pickUp(tag, details),
        onLongPressMoveUpdate: _drag,
        onLongPressEnd: (_) => _drop(tag),
        onLongPressCancel: _cancel,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 140),
          scale: held ? 1.12 : 1,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 140),
            opacity: held ? 0.85 : 1,
            child: widget.tileBuilder(tag),
          ),
        ),
      ),
    );
  }
}
