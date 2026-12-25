import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'mask_model.dart';

// ─────────────────────────────────────────────────────────────
// Drawing surface of the mask editor.
//
//   left-drag                      paint with the brush / draw a lasso
//   right-drag, middle-drag,
//   or Space + left-drag           pan
//   mouse wheel / trackpad pinch   zoom around the pointer
//
// While a stroke is drawn, MaskModel is changed at once (so the count is
// live) and the stroke is drawn as a preview; the mask picture is rebuilt
// when the stroke ends.
// ─────────────────────────────────────────────────────────────

enum MaskTool { brush, lasso }

enum MaskView { overlay, mask, photo }

class _Preview {
  final List<Offset> points;
  final double radius;
  final bool add;
  final bool lasso;

  _Preview(this.points, this.radius, this.add, {this.lasso = false});
}

class MaskCanvasController extends ChangeNotifier {
  ui.Image? photo;
  MaskModel? model;
  List<Offset>? roiPolygon;
  bool editable = false;

  MaskTool tool = MaskTool.brush;
  bool add = true;
  double brushRadius = 12; // photo pixels
  MaskView view = MaskView.overlay;
  bool showRoi = true;
  double opacity = 0.55;

  static const double minRadius = 1;
  static const double maxRadius = 250;

  // Called after every finished change (stroke, lasso, undo, ...)
  VoidCallback? onEdited;

  // ---- view transform: screen = offset + photo * scale ----
  double scale = 1;
  Offset offset = Offset.zero;
  Size _viewSize = Size.zero;
  bool _userMoved = false;

  // ---- mask picture ----
  ui.Image? _overlay;
  Uint8List? _rgba;
  bool _refreshing = false;
  bool _refreshAgain = false;
  bool _disposed = false;

  // ---- live drawing ----
  final List<_Preview> _done = []; // finished, waiting for the new picture
  _Preview? _active;
  List<Offset>? _lasso;
  Offset? hover; // screen position of the mouse

  int get imageWidth => model?.width ?? photo?.width ?? 1;
  int get imageHeight => model?.height ?? photo?.height ?? 1;
  bool get drawing => _active != null || _lasso != null;

  void setImages({
    required ui.Image photo,
    required MaskModel model,
    required List<Offset>? roiPolygon,
    required bool editable,
    bool keepView = false,
  }) {
    this.photo?.dispose();
    this.photo = photo;
    this.model = model;
    this.roiPolygon = roiPolygon;
    this.editable = editable;
    _done.clear();
    _active = null;
    _lasso = null;

    _rgba = Uint8List(model.width * model.height * 4);
    model.takeDirty();
    model.paintRgba(_rgba!, [0, 0, model.width, model.height], 255, 0, 255);
    _overlay?.dispose();
    _overlay = null;

    if (!keepView) {
      _userMoved = false;
      _fit();
    }

    _rebuildPicture();
    notifyListeners();
  }

  // Replace only the mask (e.g. after loading another edit)
  void setModel(MaskModel model) {
    this.model = model;
    _done.clear();
    _rgba = Uint8List(model.width * model.height * 4);
    model.takeDirty();
    model.paintRgba(_rgba!, [0, 0, model.width, model.height], 255, 0, 255);
    _rebuildPicture();
    notifyListeners();
  }

  // After undo / redo / start again: redraw what changed
  void changed() {
    _refresh();
    notifyListeners();
    onEdited?.call();
  }

  void update() => notifyListeners();

  // ------------------------------------------------------------
  // Picture of the mask (magenta where leaf)
  // ------------------------------------------------------------

  void _refresh() {
    final model = this.model;
    final rgba = _rgba;
    if (model == null || rgba == null) return;

    final area = model.takeDirty();
    if (area != null) model.paintRgba(rgba, area, 255, 0, 255);
    _rebuildPicture();
  }

  void _rebuildPicture() {
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }

    final model = this.model;
    final rgba = _rgba;
    if (model == null || rgba == null) return;

    _refreshing = true;
    final covered = List<_Preview>.of(_done);

    ui.decodeImageFromPixels(rgba, model.width, model.height, ui.PixelFormat.rgba8888, (image) {
      // The editor was closed while this picture was being made
      if (_disposed) {
        image.dispose();
        return;
      }

      _overlay?.dispose();
      _overlay = image;
      _done.removeWhere(covered.contains);
      _refreshing = false;
      notifyListeners();

      if (_refreshAgain) {
        _refreshAgain = false;
        _refresh();
      }
    });
  }

  // ------------------------------------------------------------
  // Zoom / pan
  // ------------------------------------------------------------

  double get fitScale {
    if (_viewSize.isEmpty) return 1;
    return math.min(_viewSize.width / imageWidth, _viewSize.height / imageHeight) * 0.98;
  }

  void setViewSize(Size size) {
    if (size == _viewSize) return;
    _viewSize = size;
    if (!_userMoved) _fit();
  }

  void _fit() {
    if (_viewSize.isEmpty) return;
    scale = fitScale;
    offset = Offset(
      (_viewSize.width - imageWidth * scale) / 2,
      (_viewSize.height - imageHeight * scale) / 2,
    );
  }

  void fit() {
    _userMoved = false;
    _fit();
    notifyListeners();
  }

  void zoomAt(Offset focus, double factor) {
    final next = (scale * factor).clamp(fitScale * 0.5, 40.0).toDouble();
    if (next == scale) return;
    offset = focus - (focus - offset) * (next / scale);
    scale = next;
    _userMoved = true;
    notifyListeners();
  }

  void zoomBy(double factor) =>
      zoomAt(Offset(_viewSize.width / 2, _viewSize.height / 2), factor);

  void panBy(Offset delta) {
    offset += delta;
    _userMoved = true;
    notifyListeners();
  }

  Offset toImage(Offset screen) => (screen - offset) / scale;

  // ------------------------------------------------------------
  // Drawing
  // ------------------------------------------------------------

  void startDrawing(Offset screen) {
    final model = this.model;
    if (model == null || !editable) return;

    final p = toImage(screen);

    if (tool == MaskTool.brush) {
      _active = _Preview([p], brushRadius, add);
      model.beginStroke();
      model.brushSegment(p, p, brushRadius, add);
    } else {
      _lasso = [p];
    }
    notifyListeners();
  }

  void continueDrawing(Offset screen) {
    final model = this.model;
    if (model == null) return;

    final p = toImage(screen);
    final active = _active;

    if (active != null) {
      final last = active.points.last;
      // Small steps only add work, not detail
      if ((p - last).distance * scale < 1) return;
      active.points.add(p);
      model.brushSegment(last, p, active.radius, active.add);
      notifyListeners();
    } else if (_lasso != null) {
      if ((p - _lasso!.last).distance * scale < 2) return;
      _lasso!.add(p);
      notifyListeners();
    }
  }

  void endDrawing() {
    final model = this.model;
    if (model == null) return;

    final active = _active;
    final lasso = _lasso;
    _active = null;
    _lasso = null;

    bool changed = false;

    if (active != null) {
      changed = model.endStroke();
      if (changed) _done.add(active);
    } else if (lasso != null && lasso.length >= 3) {
      changed = model.fillPolygon(lasso, add);
      if (changed) _done.add(_Preview(lasso, 0, add, lasso: true));
    }

    if (changed) {
      _refresh();
      onEdited?.call();
    }
    notifyListeners();
  }

  void cancelDrawing() => endDrawing();

  @override
  void dispose() {
    _disposed = true;
    photo?.dispose();
    photo = null;
    _overlay?.dispose();
    _overlay = null;
    super.dispose();
  }
}

// ============================================================
// Widget
// ============================================================

class MaskCanvas extends StatefulWidget {
  final MaskCanvasController controller;
  final FocusNode? focusNode;

  const MaskCanvas({super.key, required this.controller, this.focusNode});

  @override
  State<MaskCanvas> createState() => _MaskCanvasState();
}

class _MaskCanvasState extends State<MaskCanvas> {
  bool _panning = false;
  int? _pointer;

  MaskCanvasController get _c => widget.controller;

  bool get _spaceHeld => HardwareKeyboard.instance.logicalKeysPressed
      .contains(LogicalKeyboardKey.space);

  void _down(PointerDownEvent e) {
    widget.focusNode?.requestFocus();
    if (_pointer != null) return;

    final pan = (e.buttons & (kSecondaryMouseButton | kMiddleMouseButton)) != 0 ||
        ((e.buttons & kPrimaryButton) != 0 && _spaceHeld);

    _pointer = e.pointer;

    if (pan) {
      setState(() => _panning = true);
    } else if ((e.buttons & kPrimaryButton) != 0) {
      _c.startDrawing(e.localPosition);
    }
  }

  void _move(PointerMoveEvent e) {
    _c.hover = e.localPosition;
    if (e.pointer != _pointer) return;

    if (_panning) {
      _c.panBy(e.delta);
    } else {
      _c.continueDrawing(e.localPosition);
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;

    if (_panning) {
      setState(() => _panning = false);
    } else {
      _c.endDrawing();
    }
  }

  void _signal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      // Claim the wheel so the page around does not scroll
      GestureBinding.instance.pointerSignalResolver.register(e, (event) {
        final dy = (event as PointerScrollEvent).scrollDelta.dy;
        _c.zoomAt(event.localPosition, math.exp(-dy / 400));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _c.setViewSize(constraints.biggest);

        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final cursor = _panning
                ? SystemMouseCursors.grabbing
                : !_c.editable
                    ? SystemMouseCursors.grab
                    : _c.tool == MaskTool.brush
                        ? SystemMouseCursors.none
                        : SystemMouseCursors.precise;

            return MouseRegion(
              cursor: cursor,
              onHover: (e) {
                _c.hover = e.localPosition;
                _c.update();
              },
              onExit: (_) {
                _c.hover = null;
                _c.update();
              },
              child: Listener(
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
                onPointerSignal: _signal,
                onPointerPanZoomUpdate: (e) {
                  if (e.panDelta != Offset.zero) _c.panBy(e.panDelta);
                  if (e.scale != 1) _c.zoomAt(e.localPosition, 1 + (e.scale - 1) * 0.15);
                },
                child: ClipRect(
                  child: CustomPaint(
                    size: constraints.biggest,
                    painter: _MaskPainter(_c, panning: _panning),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _MaskPainter extends CustomPainter {
  final MaskCanvasController c;
  final bool panning;

  _MaskPainter(this.c, {required this.panning});

  static const Color _magenta = Color(0xFFFF00FF);
  static const Color _roiColor = Color(0xFFFFD400);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1B1F1D));

    final photo = c.photo;
    if (photo == null) return;

    final w = c.imageWidth.toDouble();
    final h = c.imageHeight.toDouble();
    final imageRect = Rect.fromLTWH(0, 0, w, h);
    final quality = c.scale >= 2 ? FilterQuality.none : FilterQuality.medium;

    canvas.save();
    canvas.translate(c.offset.dx, c.offset.dy);
    canvas.scale(c.scale);

    if (c.view == MaskView.mask) {
      canvas.drawRect(imageRect, Paint()..color = Colors.black);
    } else {
      canvas.drawImage(photo, Offset.zero, Paint()..filterQuality = quality);
    }

    final roi = c.roiPolygon;
    final roiPath = roi == null ? null : (Path()..addPolygon(roi, true));

    if (c.view != MaskView.photo) {
      final asMask = c.view == MaskView.mask;
      final leaf = asMask ? Colors.white : _magenta;

      canvas.saveLayer(
        imageRect,
        Paint()..color = Colors.black.withValues(alpha: asMask ? 1 : c.opacity),
      );

      final overlay = c._overlay;
      if (overlay != null) {
        canvas.drawImage(
          overlay,
          Offset.zero,
          Paint()
            ..filterQuality = FilterQuality.none
            ..colorFilter = asMask ? const ColorFilter.mode(Colors.white, BlendMode.srcIn) : null,
        );
      }

      for (final p in [...c._done, ?c._active]) {
        _drawPreview(canvas, p, leaf, roiPath, imageRect);
      }

      canvas.restore();
    }

    if (c.showRoi && roiPath != null) {
      final outside = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(imageRect)
        ..addPath(roiPath, Offset.zero);
      canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.45));
      canvas.drawPath(
        roiPath,
        Paint()
          ..color = _roiColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / c.scale,
      );
    }

    // Lasso being drawn
    final lasso = c._lasso;
    if (lasso != null && lasso.length > 1) {
      final path = Path()..addPolygon(lasso, false);
      canvas.drawPath(
        Path()..addPolygon(lasso, true),
        Paint()..color = (c.add ? _magenta : Colors.white).withValues(alpha: 0.25),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 / c.scale,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = c.add ? const Color(0xFF7CFFB2) : const Color(0xFFFF8A8A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / c.scale,
      );
    }

    canvas.restore();

    // Brush outline at the mouse
    final hover = c.hover;
    if (hover != null && c.editable && c.tool == MaskTool.brush && !panning) {
      final r = math.max(c.brushRadius * c.scale, 2.0);
      canvas.drawCircle(
        hover,
        r,
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      canvas.drawCircle(
        hover,
        r,
        Paint()
          ..color = c.add ? const Color(0xFF7CFFB2) : const Color(0xFFFF8A8A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _drawPreview(Canvas canvas, _Preview p, Color leaf, Path? roi, Rect imageRect) {
    final paint = Paint()..isAntiAlias = false;

    if (p.add) {
      paint.color = leaf;
    } else {
      paint.blendMode = BlendMode.clear;
    }

    canvas.save();
    if (roi != null && p.add) canvas.clipPath(roi);
    canvas.clipRect(imageRect);

    if (p.lasso) {
      canvas.drawPath(Path()..addPolygon(p.points, true), paint);
    } else if (p.points.length == 1) {
      canvas.drawCircle(p.points.first, p.radius, paint);
    } else {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = p.radius * 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(Path()..addPolygon(p.points, false), paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_MaskPainter old) => true;
}

// ============================================================
// Loading and saving
// ============================================================

Future<ui.Image> decodeImageBytes(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<Uint8List> imageRgba(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

// The mask as a black / white PNG (white = leaf), as the server expects
Future<Uint8List> encodeMaskPng(MaskModel model) async {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    model.toBlackWhiteRgba(),
    model.width,
    model.height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  final image = await completer.future;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
