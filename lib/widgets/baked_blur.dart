import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps a heavily blurred, mostly static backdrop as a small image.
///
/// Impeller has no raster cache, so a live blur is computed again for every
/// frame drawn anywhere above it. That is most of the GPU work on a screen
/// that keeps moving, such as karaoke lyrics over the album artwork.
///
/// The child is drawn live while it changes and baked once it settles.
/// Children must end any fade within [settle].
class BakedBlur extends SingleChildRenderObjectWidget {
  const BakedBlur({
    super.key,
    super.child,
    this.settle = const Duration(milliseconds: 1200),
  });

  final Duration settle;

  @override
  RenderBakedBlur createRenderObject(BuildContext context) =>
      RenderBakedBlur(settle);

  @override
  void updateRenderObject(BuildContext context, RenderBakedBlur renderObject) {
    renderObject.settle = settle;
  }
}

class RenderBakedBlur extends RenderProxyBox {
  RenderBakedBlur(this.settle);

  /// A blur has no fine detail, so a quarter of the logical size is enough.
  static const _scale = .25;

  Duration settle;
  Timer? _timer;
  ui.Image? _image;
  bool _bake = false;

  @visibleForTesting
  bool get baked => _image != null;

  @override
  bool get isRepaintBoundary => true;

  void _discard() {
    _timer?.cancel();
    _timer = null;
    _image?.dispose();
    _image = null;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // Any paint not requested by the timer means that the child changed.
    final bake = _bake;
    _bake = false;
    _discard();
    if (size.isEmpty) return;
    if (!bake) {
      super.paint(context, offset);
      _timer = Timer(settle, () {
        _bake = true;
        markNeedsPaint();
      });
      return;
    }
    final layer = OffsetLayer();
    final recording = PaintingContext(layer, Offset.zero & size);
    super.paint(recording, Offset.zero);
    // The framework's own SnapshotWidget ends its recording the same way.
    // ignore: invalid_use_of_protected_member
    recording.stopRecordingIfNeeded();
    final image = _image =
        layer.toImageSync(Offset.zero & size, pixelRatio: _scale);
    layer.dispose();
    context.canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      offset & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  void detach() {
    _discard();
    _bake = false;
    super.detach();
  }

  @override
  void dispose() {
    _discard();
    super.dispose();
  }
}
