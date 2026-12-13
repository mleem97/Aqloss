import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// Invisible resize grips around a frameless window.
///
/// window_manager 0.5.x has no DragToResizeArea, so the edges are wired to
/// [WindowManager.startResizing] here. Works on Linux (GTK) and Windows.
class WindowResizeArea extends StatelessWidget {
  final Widget child;
  final double edgeWidth;

  const WindowResizeArea({
    super.key,
    required this.child,
    this.edgeWidth = 6,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        _zone(
          edge: ResizeEdge.top,
          cursor: SystemMouseCursors.resizeUp,
          left: edgeWidth,
          right: edgeWidth,
          top: 0,
          height: edgeWidth,
        ),
        _zone(
          edge: ResizeEdge.bottom,
          cursor: SystemMouseCursors.resizeDown,
          left: edgeWidth,
          right: edgeWidth,
          bottom: 0,
          height: edgeWidth,
        ),
        _zone(
          edge: ResizeEdge.left,
          cursor: SystemMouseCursors.resizeLeft,
          left: 0,
          top: edgeWidth,
          bottom: edgeWidth,
          width: edgeWidth,
        ),
        _zone(
          edge: ResizeEdge.right,
          cursor: SystemMouseCursors.resizeRight,
          right: 0,
          top: edgeWidth,
          bottom: edgeWidth,
          width: edgeWidth,
        ),
        _zone(
          edge: ResizeEdge.topLeft,
          cursor: SystemMouseCursors.resizeUpLeft,
          left: 0,
          top: 0,
          width: edgeWidth * 2,
          height: edgeWidth * 2,
        ),
        _zone(
          edge: ResizeEdge.topRight,
          cursor: SystemMouseCursors.resizeUpRight,
          right: 0,
          top: 0,
          width: edgeWidth * 2,
          height: edgeWidth * 2,
        ),
        _zone(
          edge: ResizeEdge.bottomLeft,
          cursor: SystemMouseCursors.resizeDownLeft,
          left: 0,
          bottom: 0,
          width: edgeWidth * 2,
          height: edgeWidth * 2,
        ),
        _zone(
          edge: ResizeEdge.bottomRight,
          cursor: SystemMouseCursors.resizeDownRight,
          right: 0,
          bottom: 0,
          width: edgeWidth * 2,
          height: edgeWidth * 2,
        ),
      ],
    );
  }

  Widget _zone({
    required ResizeEdge edge,
    required MouseCursor cursor,
    double? left,
    double? top,
    double? right,
    double? bottom,
    double? width,
    double? height,
  }) {
    return Positioned(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      width: width,
      height: height,
      child: MouseRegion(
        cursor: cursor,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => windowManager.startResizing(edge),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
