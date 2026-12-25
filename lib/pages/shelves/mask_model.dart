import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

// ─────────────────────────────────────────────────────────────
// The green mask being edited: one byte per photo pixel (1 = leaf).
//
// Every change happens only inside the ROI (if the layer has one), so the
// count here is what the server will count for the saved mask: the server
// also keeps only the pixels inside the ROI and counts them, with no
// clean-up filter.
//
// A pixel belongs to a brush stroke, a lasso or the ROI when its centre
// (x + 0.5, y + 0.5) is inside. For the rectangular L1-LEFT ROI this is
// exactly the area cv2.fillPoly fills on the server (x 130..1639).
//
// Undo / redo: each step stores the pixels it flipped; undoing or redoing
// a step flips them again.
// ─────────────────────────────────────────────────────────────

class MaskStep {
  final Int32List flipped;
  final int left, top, right, bottom; // changed area (right/bottom exclusive)

  MaskStep(this.flipped, this.left, this.top, this.right, this.bottom);
}

class MaskModel {
  static const int maxSteps = 50;

  // Keep at most this many flipped pixels in the undo + redo history
  // (4 bytes each); the oldest steps are dropped first.
  static const int maxStoredPixels = 40000000;

  final int width;
  final int height;
  final Uint8List mask;
  final Uint8List? roi;

  int _count = 0;
  int get count => _count;

  final List<MaskStep> _undo = [];
  final List<MaskStep> _redo = [];

  // A brush stroke in progress
  List<int>? _stroke;
  int _sl = 0, _st = 0, _sr = 0, _sb = 0;

  // Area changed since the last takeDirty() (for redrawing)
  int _dl = 0, _dt = 0, _dr = 0, _db = 0;
  bool _dirty = false;

  // Number of the step the mask was last loaded or saved at
  int _version = 0;
  int _savedVersion = 0;
  int _nextVersion = 1;
  final List<int> _undoVersions = [];
  final List<int> _redoVersions = [];

  MaskModel._(this.width, this.height, this.mask, this.roi) {
    for (int i = 0; i < mask.length; i++) {
      _count += mask[i];
    }
  }

  // From decoded RGBA pixels (white = leaf). Pixels outside the ROI are
  // cleared, as the server does.
  factory MaskModel.fromRgba(
    Uint8List rgba,
    int width,
    int height, {
    List<Offset>? roiPolygon,
  }) {
    if (rgba.length != width * height * 4) {
      throw ArgumentError('mask size does not match the photo');
    }

    final roi = roiPolygon == null ? null : rasterizePolygon(roiPolygon, width, height);
    final mask = Uint8List(width * height);

    for (int i = 0, p = 0; i < mask.length; i++, p += 4) {
      final leaf = rgba[p] > 127 && rgba[p + 3] > 127;
      if (leaf && (roi == null || roi[i] == 1)) mask[i] = 1;
    }

    return MaskModel._(width, height, mask, roi);
  }

  // Unsaved changes since the mask was loaded or saved
  bool get isChanged => _version != _savedVersion;

  bool get canUndo => _undo.isNotEmpty && _stroke == null;
  bool get canRedo => _redo.isNotEmpty && _stroke == null;
  int get undoCount => _undo.length;

  void markSaved() => _savedVersion = _version;

  bool insideRoi(int x, int y) =>
      x >= 0 && y >= 0 && x < width && y < height && (roi == null || roi![y * width + x] == 1);

  // ------------------------------------------------------------
  // Brush: every pixel whose centre is within `radius` of the segment
  // ------------------------------------------------------------

  void beginStroke() {
    _stroke = <int>[];
    _sl = width;
    _st = height;
    _sr = 0;
    _sb = 0;
  }

  void brushSegment(Offset a, Offset b, double radius, bool add) {
    final stroke = _stroke;
    if (stroke == null) return;

    final r = math.max(radius, 0.5);
    final left = math.max(0, (math.min(a.dx, b.dx) - r).floor());
    final top = math.max(0, (math.min(a.dy, b.dy) - r).floor());
    final right = math.min(width, (math.max(a.dx, b.dx) + r).ceil() + 1);
    final bottom = math.min(height, (math.max(a.dy, b.dy) + r).ceil() + 1);
    if (left >= right || top >= bottom) return;

    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len2 = dx * dx + dy * dy;
    final r2 = r * r;
    final target = add ? 1 : 0;

    for (int y = top; y < bottom; y++) {
      final cy = y + 0.5;
      final row = y * width;

      for (int x = left; x < right; x++) {
        final i = row + x;
        if (mask[i] == target) continue;
        if (roi != null && roi![i] == 0) continue;

        final cx = x + 0.5;
        double t = len2 == 0 ? 0 : ((cx - a.dx) * dx + (cy - a.dy) * dy) / len2;
        t = t < 0 ? 0 : (t > 1 ? 1 : t);
        final px = a.dx + t * dx - cx;
        final py = a.dy + t * dy - cy;
        if (px * px + py * py > r2) continue;

        mask[i] = target;
        _count += add ? 1 : -1;
        stroke.add(i);
      }
    }

    _sl = math.min(_sl, left);
    _st = math.min(_st, top);
    _sr = math.max(_sr, right);
    _sb = math.max(_sb, bottom);
    _markDirty(left, top, right, bottom);
  }

  // Returns true when the stroke changed something (a new undo step)
  bool endStroke() {
    final stroke = _stroke;
    _stroke = null;
    if (stroke == null || stroke.isEmpty) return false;

    _push(MaskStep(Int32List.fromList(stroke), _sl, _st, _sr, _sb));
    return true;
  }

  // ------------------------------------------------------------
  // Lasso: every pixel whose centre is inside the polygon
  // ------------------------------------------------------------

  bool fillPolygon(List<Offset> points, bool add) {
    if (points.length < 3) return false;

    final flipped = <int>[];
    final target = add ? 1 : 0;
    int l = width, t = height, r = 0, b = 0;

    _scanPolygon(points, width, height, (y, x0, x1) {
      final row = y * width;
      for (int x = x0; x < x1; x++) {
        final i = row + x;
        if (mask[i] == target) continue;
        if (roi != null && roi![i] == 0) continue;
        mask[i] = target;
        flipped.add(i);
      }
      if (x0 < x1) {
        l = math.min(l, x0);
        r = math.max(r, x1);
        t = math.min(t, y);
        b = math.max(b, y + 1);
      }
    });

    if (flipped.isEmpty) return false;

    _count += add ? flipped.length : -flipped.length;
    _markDirty(l, t, r, b);
    _push(MaskStep(Int32List.fromList(flipped), l, t, r, b));
    return true;
  }

  // ------------------------------------------------------------
  // Replace the whole mask (e.g. "Start again from hsv_v3"), as one step
  // ------------------------------------------------------------

  bool replaceWith(MaskModel other) {
    if (other.width != width || other.height != height) {
      throw ArgumentError('mask size does not match');
    }

    final flipped = <int>[];
    for (int i = 0; i < mask.length; i++) {
      // Keep the same ROI rule as everything else
      final value = (roi == null || roi![i] == 1) ? other.mask[i] : 0;
      if (mask[i] != value) {
        mask[i] = value;
        flipped.add(i);
      }
    }

    if (flipped.isEmpty) return false;

    _count = 0;
    for (int i = 0; i < mask.length; i++) {
      _count += mask[i];
    }

    _markDirty(0, 0, width, height);
    _push(MaskStep(Int32List.fromList(flipped), 0, 0, width, height));
    return true;
  }

  // ------------------------------------------------------------
  // Undo / redo
  // ------------------------------------------------------------

  bool undo() {
    if (!canUndo) return false;

    final step = _undo.removeLast();
    _flip(step);
    _redo.add(step);
    _redoVersions.add(_version);
    _version = _undoVersions.removeLast();
    return true;
  }

  bool redo() {
    if (!canRedo) return false;

    final step = _redo.removeLast();
    _flip(step);
    _undo.add(step);
    _undoVersions.add(_version);
    _version = _redoVersions.removeLast();
    return true;
  }

  void _flip(MaskStep step) {
    for (final i in step.flipped) {
      final v = 1 - mask[i];
      mask[i] = v;
      _count += v == 1 ? 1 : -1;
    }
    _markDirty(step.left, step.top, step.right, step.bottom);
  }

  void _push(MaskStep step) {
    _undo.add(step);
    _undoVersions.add(_version);
    _version = _nextVersion++;
    _redo.clear();
    _redoVersions.clear();

    int stored = _undo.fold(0, (sum, s) => sum + s.flipped.length);
    while (_undo.length > maxSteps || (stored > maxStoredPixels && _undo.length > 1)) {
      stored -= _undo.removeAt(0).flipped.length;
      _undoVersions.removeAt(0);
    }
  }

  // ------------------------------------------------------------
  // Redrawing
  // ------------------------------------------------------------

  void _markDirty(int l, int t, int r, int b) {
    if (!_dirty) {
      _dl = l;
      _dt = t;
      _dr = r;
      _db = b;
      _dirty = true;
    } else {
      _dl = math.min(_dl, l);
      _dt = math.min(_dt, t);
      _dr = math.max(_dr, r);
      _db = math.max(_db, b);
    }
  }

  // The area changed since the last call: [left, top, right, bottom], or null
  List<int>? takeDirty() {
    if (!_dirty) return null;
    _dirty = false;
    return [_dl, _dt, _dr, _db];
  }

  // Write the mask into an RGBA buffer: leaf -> `on` colour, else transparent
  void paintRgba(Uint8List rgba, List<int> area, int r, int g, int b) {
    for (int y = area[1]; y < area[3]; y++) {
      for (int x = area[0], i = y * width + area[0]; x < area[2]; x++, i++) {
        final p = i * 4;
        if (mask[i] == 1) {
          rgba[p] = r;
          rgba[p + 1] = g;
          rgba[p + 2] = b;
          rgba[p + 3] = 255;
        } else {
          rgba[p] = 0;
          rgba[p + 1] = 0;
          rgba[p + 2] = 0;
          rgba[p + 3] = 0;
        }
      }
    }
  }

  // Opaque black / white pixels, for saving as PNG
  Uint8List toBlackWhiteRgba() {
    final rgba = Uint8List(width * height * 4);
    for (int i = 0, p = 0; i < mask.length; i++, p += 4) {
      final v = mask[i] == 1 ? 255 : 0;
      rgba[p] = v;
      rgba[p + 1] = v;
      rgba[p + 2] = v;
      rgba[p + 3] = 255;
    }
    return rgba;
  }

  // ------------------------------------------------------------
  // Polygons
  // ------------------------------------------------------------

  // 1 for every pixel whose centre is inside the polygon
  static Uint8List rasterizePolygon(List<Offset> points, int width, int height) {
    final out = Uint8List(width * height);
    _scanPolygon(points, width, height, (y, x0, x1) {
      out.fillRange(y * width + x0, y * width + x1, 1);
    });
    return out;
  }

  // Even-odd scanline fill at the pixel centres; calls span(y, x0, x1)
  // for each run of pixels x0 <= x < x1 inside the polygon.
  static void _scanPolygon(
    List<Offset> points,
    int width,
    int height,
    void Function(int y, int x0, int x1) span,
  ) {
    if (points.length < 3) return;

    double minY = double.infinity, maxY = -double.infinity;
    for (final p in points) {
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }

    final y0 = math.max(0, (minY - 0.5).floor());
    final y1 = math.min(height, (maxY - 0.5).ceil() + 1);
    final xs = <double>[];

    for (int y = y0; y < y1; y++) {
      final cy = y + 0.5;
      xs.clear();

      for (int k = 0; k < points.length; k++) {
        final a = points[k];
        final b = points[(k + 1) % points.length];
        if ((a.dy <= cy && b.dy > cy) || (b.dy <= cy && a.dy > cy)) {
          xs.add(a.dx + (cy - a.dy) * (b.dx - a.dx) / (b.dy - a.dy));
        }
      }

      xs.sort();

      for (int k = 0; k + 1 < xs.length; k += 2) {
        // pixel centres x + 0.5 in [xs[k], xs[k + 1])
        final from = math.max(0, (xs[k] - 0.5).ceil());
        final to = math.min(width, (xs[k + 1] - 0.5).ceil());
        if (from < to) span(y, from, to);
      }
    }
  }
}
