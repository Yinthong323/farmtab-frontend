import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_first_app/pages/shelves/mask_model.dart';

Uint8List rgba(int w, int h, {bool white = false}) {
  final out = Uint8List(w * h * 4);
  for (int p = 0; p < out.length; p += 4) {
    final v = white ? 255 : 0;
    out[p] = v;
    out[p + 1] = v;
    out[p + 2] = v;
    out[p + 3] = 255;
  }
  return out;
}

// Brute force: pixel centres within r of the segment
int bruteBrush(int w, int h, Offset a, Offset b, double r) {
  int n = 0;
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final c = Offset(x + 0.5, y + 0.5);
      final d = b - a;
      final len2 = d.dx * d.dx + d.dy * d.dy;
      double t = len2 == 0 ? 0 : ((c - a).dx * d.dx + (c - a).dy * d.dy) / len2;
      t = t.clamp(0, 1).toDouble();
      final p = a + d * t - c;
      if (p.dx * p.dx + p.dy * p.dy <= r * r) n++;
    }
  }
  return n;
}

void main() {
  // The real L1-LEFT ROI (canopy_rois id 1) on a 1640 x 1232 photo
  const roiPolygon = [Offset(130, 0), Offset(1640, 0), Offset(1640, 1232), Offset(130, 1232)];

  test('ROI rectangle = what cv2.fillPoly fills on the server (1,860,320 px)', () {
    final roi = MaskModel.rasterizePolygon(roiPolygon, 1640, 1232);
    expect(roi.where((v) => v == 1).length, 1860320);
    expect(roi[129], 0);
    expect(roi[130], 1);
    expect(roi[1639], 1);

    final m = MaskModel.fromRgba(rgba(1640, 1232, white: true), 1640, 1232, roiPolygon: roiPolygon);
    expect(m.count, 1860320);
  });

  test('no ROI: an all-white mask counts every pixel (2,020,480 px)', () {
    final m = MaskModel.fromRgba(rgba(1640, 1232, white: true), 1640, 1232);
    expect(m.count, 2020480);
  });

  test('brush adds exactly the pixels within the radius, count stays exact', () {
    final m = MaskModel.fromRgba(rgba(200, 100), 200, 100);
    m.beginStroke();
    m.brushSegment(const Offset(20.3, 30.7), const Offset(150.2, 60.1), 9.5, true);
    expect(m.endStroke(), isTrue);
    expect(m.count, bruteBrush(200, 100, const Offset(20.3, 30.7), const Offset(150.2, 60.1), 9.5));
    expect(m.count, m.mask.where((v) => v == 1).length);
  });

  test('brush and lasso never change pixels outside the ROI', () {
    final m = MaskModel.fromRgba(rgba(300, 100), 300, 100,
        roiPolygon: const [Offset(130, 0), Offset(300, 0), Offset(300, 100), Offset(130, 100)]);
    m.beginStroke();
    m.brushSegment(const Offset(0, 50), const Offset(299, 50), 20, true);
    m.endStroke();
    m.fillPolygon(const [Offset(0, 0), Offset(300, 0), Offset(300, 10), Offset(0, 10)], true);

    for (int y = 0; y < 100; y++) {
      for (int x = 0; x < 130; x++) {
        expect(m.mask[y * 300 + x], 0);
      }
    }
    expect(m.count, m.mask.where((v) => v == 1).length);
  });

  test('lasso fills the pixel centres inside; erase lasso removes them', () {
    final m = MaskModel.fromRgba(rgba(100, 100), 100, 100);
    expect(m.fillPolygon(const [Offset(10, 10), Offset(60, 10), Offset(60, 40), Offset(10, 40)], true), isTrue);
    expect(m.count, 50 * 30);

    // A triangle erased from it
    m.fillPolygon(const [Offset(10, 10), Offset(60, 10), Offset(10, 40)], false);
    expect(m.count, m.mask.where((v) => v == 1).length);
    expect(m.count, lessThan(1500));
  });

  test('undo / redo restore the exact mask and count; isChanged follows', () {
    final m = MaskModel.fromRgba(rgba(120, 80), 120, 80);
    final original = Uint8List.fromList(m.mask);
    expect(m.isChanged, isFalse);

    m.beginStroke();
    m.brushSegment(const Offset(10, 10), const Offset(100, 70), 6, true);
    m.endStroke();
    final afterStroke = Uint8List.fromList(m.mask);
    m.fillPolygon(const [Offset(0, 0), Offset(119, 0), Offset(119, 79)], false);
    final afterLasso = Uint8List.fromList(m.mask);
    final lassoCount = m.count;
    expect(m.isChanged, isTrue);

    expect(m.undo(), isTrue);
    expect(m.mask, afterStroke);
    expect(m.undo(), isTrue);
    expect(m.mask, original);
    expect(m.count, 0);
    expect(m.isChanged, isFalse);
    expect(m.undo(), isFalse);

    expect(m.redo(), isTrue);
    expect(m.redo(), isTrue);
    expect(m.mask, afterLasso);
    expect(m.count, lassoCount);

    m.markSaved();
    expect(m.isChanged, isFalse);
    m.undo();
    expect(m.isChanged, isTrue);
    m.redo();
    expect(m.isChanged, isFalse);
  });

  test('a new change clears redo; history keeps at most 50 steps', () {
    final m = MaskModel.fromRgba(rgba(400, 10), 400, 10);
    for (int i = 0; i < 60; i++) {
      m.beginStroke();
      m.brushSegment(Offset(i * 6.0 + 3, 5), Offset(i * 6.0 + 3, 5), 2, true);
      m.endStroke();
    }
    expect(m.undoCount, MaskModel.maxSteps);
    m.undo();
    expect(m.canRedo, isTrue);
    m.beginStroke();
    m.brushSegment(const Offset(3, 5), const Offset(3, 5), 1, false);
    m.endStroke();
    expect(m.canRedo, isFalse);
  });

  test('a stroke that changes nothing is not an undo step', () {
    final m = MaskModel.fromRgba(rgba(50, 50), 50, 50);
    m.beginStroke();
    m.brushSegment(const Offset(10, 10), const Offset(20, 20), 5, false);
    expect(m.endStroke(), isFalse);
    expect(m.canUndo, isFalse);
    expect(m.isChanged, isFalse);
  });

  test('replaceWith (start again) is one undoable step', () {
    final m = MaskModel.fromRgba(rgba(60, 40), 60, 40);
    m.fillPolygon(const [Offset(0, 0), Offset(30, 0), Offset(30, 40), Offset(0, 40)], true);
    final edited = Uint8List.fromList(m.mask);

    final auto = MaskModel.fromRgba(rgba(60, 40, white: true), 60, 40);
    expect(m.replaceWith(auto), isTrue);
    expect(m.count, 2400);
    m.undo();
    expect(m.mask, edited);
    expect(m.count, 1200);
  });
}
