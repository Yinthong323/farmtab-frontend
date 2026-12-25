import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_first_app/pages/shelves/mask_canvas.dart';
import 'package:my_first_app/pages/shelves/mask_editor_page.dart';
import 'package:my_first_app/services/mask_edit_service.dart';

// A 200 x 150 photo, ROI x >= 50, automatic mask = 40 x 40 square at (80, 40)
const int W = 200, H = 150, roiLeft = 50;

Future<Uint8List> png(bool Function(int x, int y) white, {bool photo = false}) async {
  final rgba = Uint8List(W * H * 4);
  for (int y = 0; y < H; y++) {
    for (int x = 0; x < W; x++) {
      final p = (y * W + x) * 4;
      final on = white(x, y);
      rgba[p] = photo ? 60 : (on ? 255 : 0);
      rgba[p + 1] = photo ? 120 + (x % 50) : (on ? 255 : 0);
      rgba[p + 2] = photo ? 60 : (on ? 255 : 0);
      rgba[p + 3] = 255;
    }
  }
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, W, H, ui.PixelFormat.rgba8888, c.complete);
  final image = await c.future;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

bool autoMask(int x, int y) => x >= 80 && x < 120 && y >= 40 && y < 80;

class FakeService extends MaskEditService {
  final Map<String, Uint8List> files = {};
  final List<Map<String, dynamic>> edits = [];
  final List<String> calls = [];
  int nextId = 1;
  int? lastServerCount;

  Map<String, dynamic>? _with(String status) => edits.where((e) => e['status'] == status).firstOrNull;

  @override
  Future<Uint8List> fetchBytes(String path) async {
    final bytes = files[path];
    if (bytes == null) throw Exception('no file $path');
    return bytes;
  }

  @override
  Future<Map<String, dynamic>> getEditorPhoto({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
  }) async {
    calls.add('get $imageId');
    final active = _with('ACTIVE');
    final draft = _with('DRAFT');
    return {
      'photo': {
        'id': imageId, 'layer_id': layerId, 'layer_code': 'T-1', 'cycle_id': 1,
        'cycle_status': 'ACTIVE', 'day': imageId, 'date': '2026-12-01',
        'captured_at': '2026-12-01T20:00:00+08:00', 'capture_type': 'scheduled',
        'image_url': '/photo.png', 'width': W, 'height': H,
      },
      'editable': true,
      'auto': {
        'method': 'hsv_v3', 'pixels': 1600, 'cm2': 1.6, 'status': 'ok',
        'mask_url': '/auto.png?v=1', 'overlay_url': '/auto_overlay.jpg?v=1',
      },
      'effective': {
        'method': active == null ? 'hsv_v3' : 'manual_edit',
        'pixels': active?['canopy_pixels'] ?? 1600,
        'cm2': null,
        'overlay_url': null,
        'mask_edit_id': active?['id'],
      },
      'start': active != null
          ? {'from': 'active_edit', 'edit_id': active['id'], 'mask_url': active['mask_url']}
          : draft != null
              ? {'from': 'draft', 'edit_id': draft['id'], 'mask_url': draft['mask_url']}
              : {'from': 'hsv_v3', 'edit_id': null, 'mask_url': '/auto.png?v=1'},
      'active_edit': active,
      'draft_edit': draft,
      'edits': edits.reversed.toList(),
      'roi': {
        'id': 9,
        'polygon': [[roiLeft, 0], [W, 0], [W, H], [roiLeft, H]],
        'image_width': W, 'image_height': H, 'applies': true,
      },
      'cm2_per_pixel': 0.001,
    };
  }

  @override
  Future<Map<String, dynamic>> saveEdit({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
    required Uint8List maskPng,
    required String reason,
    required String action,
    String? note,
    int? parentEditId,
  }) async {
    calls.add('save $action $reason parent=$parentEditId note=$note');

    // Count like the server: white pixels inside the ROI
    final image = await decodeImageBytes(maskPng);
    final rgba = await imageRgba(image);
    int count = 0;
    for (int y = 0; y < H; y++) {
      for (int x = roiLeft; x < W; x++) {
        if (rgba[(y * W + x) * 4] > 127) count++;
      }
    }
    lastServerCount = count;

    for (final e in edits) {
      if (e['status'] == 'DRAFT' || (action == 'apply' && e['status'] == 'ACTIVE')) {
        e['status'] = 'INACTIVE';
      }
    }
    final id = nextId++;
    files['/edit$id.png'] = maskPng;
    final edit = {
      'id': id, 'status': action == 'apply' ? 'ACTIVE' : 'DRAFT', 'canopy_pixels': count,
      'change_pct': (count - 1600) / 1600 * 100, 'reason': reason, 'note': note,
      'mask_url': '/edit$id.png', 'overlay_url': '/edit$id.jpg', 'created_at': '2026-12-22T03:00:00+08:00',
    };
    edits.add(edit);
    return {'edit': edit, 'retired_edit_ids': <int>[]};
  }

  @override
  Future<Map<String, dynamic>> activateEdit({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
    required int editId,
  }) async {
    calls.add('activate $editId');
    for (final e in edits) {
      if (e['status'] == 'ACTIVE') e['status'] = 'INACTIVE';
      if (e['id'] == editId) e['status'] = 'ACTIVE';
    }
    return {};
  }

  @override
  Future<Map<String, dynamic>> revert({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
  }) async {
    calls.add('revert');
    for (final e in edits) {
      if (e['status'] == 'ACTIVE') e['status'] = 'INACTIVE';
    }
    return {};
  }
}

// Pixel centres within r of segment a-b, inside the ROI
Set<int> capsule(Offset a, Offset b, double r) {
  final out = <int>{};
  for (int y = 0; y < H; y++) {
    for (int x = roiLeft; x < W; x++) {
      final c = Offset(x + 0.5, y + 0.5);
      final d = b - a;
      final len2 = d.dx * d.dx + d.dy * d.dy;
      double t = len2 == 0 ? 0 : ((c - a).dx * d.dx + (c - a).dy * d.dy) / len2;
      t = t.clamp(0, 1).toDouble();
      final p = a + d * t - c;
      if (p.dx * p.dx + p.dy * p.dy <= r * r) out.add(y * W + x);
    }
  }
  return out;
}

Set<int> autoSet() => {
      for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++)
          if (autoMask(x, y)) y * W + x,
    };

String fmt(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '$b px';
}

void main() {
  testWidgets('editor: brush, keys, undo/redo, lasso, guard, save, activate, revert', (tester) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The app's font (google_fonts) is downloaded at runtime; let it through.
    // The fake service itself makes no HTTP calls.
    HttpOverrides.global = null;

    final fake = FakeService();

    // Image decoding runs in real time: alternate real waits and frames
    Future<void> settle([bool Function()? until]) async {
      for (int i = 0; i < 40; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        if (until == null ? i >= 5 : until()) return;
      }
    }

    await tester.runAsync(() async {
      fake.files['/photo.png'] = await png((x, y) => false, photo: true);
      fake.files['/auto.png?v=1'] = await png(autoMask);
    });

    await tester.pumpWidget(MaterialApp(
      home: MaskEditorPage(
        siteId: 5,
        shelfId: 4,
        service: fake,
        photos: const [
          MaskEditorPhoto(layerId: 1, imageId: 1, layerCode: 'T-1', day: 1),
          MaskEditorPhoto(layerId: 1, imageId: 2, layerCode: 'T-1', day: 2),
        ],
      ),
    ));
    await settle();

    final count = find.byKey(const ValueKey('live-count'));
    String shown() => (tester.widget(count) as Text).data!;
    expect(shown(), fmt(1600));

    // Screen position of a photo pixel (the canvas fits the photo)
    final canvasRect = tester.getRect(find.byKey(const ValueKey('mask-canvas')));
    Offset at(double x, double y) {
      final rect = tester.getRect(find.byKey(const ValueKey('mask-canvas')));
      final s = (rect.width / W < rect.height / H ? rect.width / W : rect.height / H) * 0.98;
      final origin = rect.topLeft + Offset((rect.width - W * s) / 2, (rect.height - H * s) / 2);
      return origin + Offset(x, y) * s;
    }

    Future<void> drag(List<Offset> points, {int buttons = kPrimaryButton}) async {
      final g = await tester.startGesture(points.first, kind: PointerDeviceKind.mouse, buttons: buttons);
      for (final p in points.skip(1)) {
        await g.moveTo(p);
      }
      await g.up();
      await tester.pump();
    }

    // 1. Brush stroke from outside the ROI (x = 20) to x = 180, radius 12
    await drag([for (double x = 20; x <= 180; x += 10) at(x, 100)]);
    final afterStroke = autoSet().union(capsule(const Offset(20, 100), const Offset(180, 100), 12));
    expect(shown(), fmt(afterStroke.length), reason: 'live count after the brush stroke');
    expect(find.textContaining('not saved'), findsOneWidget);

    // 2. Brush size keys: [ makes it smaller, ] larger
    await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
    await tester.pump();
    expect(find.text('Size 19 px'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
    await tester.pump();
    expect(find.text('Size 30 px'), findsOneWidget);

    // 3. Ctrl+Z / Ctrl+Y
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(shown(), fmt(1600), reason: 'undo');
    expect(find.textContaining('not saved'), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(shown(), fmt(afterStroke.length), reason: 'redo');

    // 4. Lasso erase (L, X) over a rectangle 60..140 x 30..90
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    expect(tester.getRect(find.byKey(const ValueKey('mask-canvas'))), canvasRect,
        reason: 'switching tools does not move the photo');
    await drag([at(60, 30), at(100, 30), at(140, 30), at(140, 60), at(140, 90), at(100, 90), at(60, 90), at(60, 60)]);
    final lassoed = afterStroke.where((i) {
      final x = i % W, y = i ~/ W;
      return !(x + 0.5 >= 60 && x + 0.5 < 140 && y + 0.5 >= 30 && y + 0.5 < 90);
    }).length;
    expect(shown(), fmt(lassoed), reason: 'live count after the lasso erase');

    // 5. Right-drag pans, it does not paint
    await drag([at(150, 20), at(120, 50)], buttons: kSecondaryMouseButton);
    expect(shown(), fmt(lassoed), reason: 'panning does not change the mask');

    // 6. Next with unsaved changes asks first
    await tester.tap(find.byTooltip('Next photo (\u2192)'));
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(shown(), fmt(lassoed));

    // 7. Save as draft: the uploaded PNG counts exactly what was shown
    await tester.tap(find.text('Save\u2026'));
    await tester.pumpAndSettle();
    expect(find.text('Save mask'), findsOneWidget);
    final draftButton = find.widgetWithText(OutlinedButton, 'Save as draft');
    expect(tester.widget<OutlinedButton>(draftButton).onPressed, isNull, reason: 'reason required');
    await tester.tap(find.text('Missing leaves'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'widget test');
    await tester.tap(draftButton);
    await tester.pump();
    await settle(() => find.textContaining('Saved as draft').evaluate().isNotEmpty);
    expect(fake.calls.where((c) => c.startsWith('save')).single, 'save draft MISSING parent=null note=widget test');
    expect(fake.lastServerCount, lassoed, reason: 'server count of the saved PNG = live count');
    expect(find.textContaining('Saved as draft #1'), findsOneWidget);
    expect(find.textContaining('not saved'), findsNothing);

    // 8. Make the draft active
    await tester.ensureVisible(find.text('Make active'));
    await tester.tap(find.text('Make active'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Make active').last);
    await tester.pump();
    await settle();
    expect(fake.calls, contains('activate 1'));
    expect(find.text('Manual edit #1'), findsOneWidget);
    expect(shown(), fmt(lassoed), reason: 'editor starts from the active edit');

    // 9. Start again from hsv_v3 (undoable), then undo
    await tester.ensureVisible(find.text('Start again from hsv_v3'));
    await tester.tap(find.text('Start again from hsv_v3'));
    await settle();
    expect(shown(), fmt(1600));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(shown(), fmt(lassoed));

    // 10. Revert to automatic
    await tester.ensureVisible(find.text('Revert to automatic'));
    await tester.tap(find.text('Revert to automatic'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Revert'));
    await tester.pump();
    await settle();
    expect(fake.calls, contains('revert'));
    expect(find.text('hsv_v3'), findsWidgets);
    expect(shown(), fmt(1600), reason: 'back to the automatic mask');

    // 11. Escape with unsaved changes asks first
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    await drag([at(160, 120), at(170, 125)]);
    expect(find.textContaining('not saved'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
  });

  testWidgets('editor: narrow layout loads without overflow', (tester) async {
    HttpOverrides.global = null;
    for (final size in const [Size(700, 900), Size(420, 860)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;

      final fake = FakeService();
      await tester.runAsync(() async {
        fake.files['/photo.png'] = await png((x, y) => false, photo: true);
        fake.files['/auto.png?v=1'] = await png(autoMask);
      });

      await tester.pumpWidget(MaterialApp(
        key: ValueKey(size),
        home: MaskEditorPage(
          siteId: 5,
          shelfId: 4,
          service: fake,
          photos: const [MaskEditorPhoto(layerId: 1, imageId: 1, layerCode: 'T-1', day: 1)],
        ),
      ));
      for (int i = 0; i < 10; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
      expect(find.byKey(const ValueKey('live-count')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    tester.view.reset();
  });
}
