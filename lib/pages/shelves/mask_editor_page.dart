import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/mask_edit_service.dart';
import 'growth_style.dart';
import 'mask_canvas.dart';
import 'mask_model.dart';

// ─────────────────────────────────────────────────────────────
// "Modify Green Mask" (developer tool, admins only, ENABLE_MASK_EDITOR).
//
// Correct the green mask of one photo by hand: brush or lasso, adding or
// erasing leaf pixels, only inside the layer's ROI. The count shown is
// the count the server will store (it re-counts the saved mask itself).
//
// Save as draft (changes nothing in the app) or Save and apply (the
// photo's daily record and, for a harvest photo, the harvest value use
// the edit). Older edits can be made active again; "Revert to automatic"
// goes back to hsv_v3. Automatic results are never changed.
// ─────────────────────────────────────────────────────────────

// One photo the editor can move to
class MaskEditorPhoto {
  final int layerId;
  final int imageId;
  final String layerCode;
  final int? day;

  const MaskEditorPhoto({
    required this.layerId,
    required this.imageId,
    required this.layerCode,
    this.day,
  });
}

// ------------------------------------------------------------
// Small formatting helpers (also used by the photo list)
// ------------------------------------------------------------

num? maskNum(dynamic value) {
  if (value == null) return null;
  if (value is num) return value;
  return num.tryParse(value.toString());
}

String maskThousands(dynamic value) {
  final number = maskNum(value)?.round();
  if (number == null) return '--';

  final text = number.abs().toString();
  final buffer = StringBuffer();

  for (int i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
    buffer.write(text[i]);
  }

  return number < 0 ? '-$buffer' : buffer.toString();
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String maskDate(dynamic value, {bool withYear = true}) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  if (date == null) return '--';

  final base = '${date.day} ${_months[date.month - 1]}';
  return withYear ? '$base ${date.year}' : base;
}

String maskClock(dynamic value) {
  final dateTime = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (dateTime == null) return '';

  final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
  final minute = dateTime.minute.toString().padLeft(2, '0');

  return '$hour:$minute ${dateTime.hour >= 12 ? 'PM' : 'AM'}';
}

String maskReason(dynamic reason) {
  switch (reason) {
    case 'MISSING':
      return 'Leaves were missed';
    case 'EXTRA':
      return 'Non-leaf areas counted';
    case 'BOTH':
      return 'Missed and extra areas';
    default:
      return '--';
  }
}

String maskPct(dynamic value) {
  final pct = maskNum(value);
  if (pct == null) return '--';
  return '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}%';
}

// "EDITED" / "DRAFT" tag of a photo
Widget maskTag(String? tag) {
  if (tag == 'EDITED') {
    return GrowthStyle.pill('Edited', GrowthColors.accentStrong, GrowthColors.accentSoft);
  }
  if (tag == 'DRAFT') {
    return GrowthStyle.pill('Draft', GrowthColors.amber, GrowthColors.amberSoft);
  }
  return const SizedBox.shrink();
}

class MaskEditorPage extends StatefulWidget {
  final int siteId;
  final int shelfId;
  final List<MaskEditorPhoto> photos;
  final int startIndex;

  // Tests pass a fake; the app uses the real service
  final MaskEditService? service;

  const MaskEditorPage({
    super.key,
    required this.siteId,
    required this.shelfId,
    required this.photos,
    this.startIndex = 0,
    this.service,
  });

  @override
  State<MaskEditorPage> createState() => _MaskEditorPageState();
}

class _MaskEditorPageState extends State<MaskEditorPage> {
  late final MaskEditService _service = widget.service ?? MaskEditService();
  final FocusNode _focusNode = FocusNode(debugLabel: 'mask editor');
  final MaskCanvasController _canvas = MaskCanvasController();

  late int _index;
  Map<String, dynamic>? _data;
  bool _isLoading = true;
  bool _busy = false; // saving / activating / reverting
  String? _error;

  // Ignore answers to requests for a photo we already left
  int _request = 0;

  // The edit the current mask was started from (saved as parent_edit_id)
  int? _baseEditId;
  String _baseLabel = '';

  MaskEditorPhoto get _photo => widget.photos[_index];
  MaskModel? get _model => _canvas.model;
  bool get _editable => _data?['editable'] == true;
  bool get _changed => _model?.isChanged ?? false;

  @override
  void initState() {
    super.initState();
    _index = widget.startIndex.clamp(0, widget.photos.length - 1).toInt();
    _canvas.onEdited = () {
      if (mounted) setState(() {});
    };
    _load();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _canvas.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // Loading
  // ------------------------------------------------------------

  Map<String, dynamic>? _map(dynamic value) =>
      value == null ? null : Map<String, dynamic>.from(value as Map);

  List<Map<String, dynamic>> get _edits => ((_data?['edits'] as List?) ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  List<Offset>? _roiPolygon(Map<String, dynamic> data) {
    final roi = _map(data['roi']);
    if (roi == null || roi['applies'] != true) return null;

    return (roi['polygon'] as List)
        .map((p) => Offset(maskNum((p as List)[0])!.toDouble(), maskNum(p[1])!.toDouble()))
        .toList();
  }

  Future<MaskModel> _loadMask(String url, Map<String, dynamic> data) async {
    final photo = _map(data['photo'])!;
    final image = await decodeImageBytes(await _service.fetchBytes(url));

    try {
      final w = photo['width'] as int, h = photo['height'] as int;
      if (image.width != w || image.height != h) {
        throw Exception('The mask is ${image.width}\u00D7${image.height}, the photo $w\u00D7$h.');
      }
      return MaskModel.fromRgba(await imageRgba(image), w, h, roiPolygon: _roiPolygon(data));
    } finally {
      image.dispose();
    }
  }

  // Load the photo, its data and the mask to start from.
  // keepMask: only refresh the data (after saving), keep the mask being edited.
  Future<void> _load({bool keepMask = false}) async {
    final request = ++_request;
    final photo = _photo;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data = await _service.getEditorPhoto(
        siteId: widget.siteId,
        shelfId: widget.shelfId,
        layerId: photo.layerId,
        imageId: photo.imageId,
      );

      if (!keepMask) {
        final info = _map(data['photo'])!;
        final start = _map(data['start'])!;
        final startUrl = start['mask_url'] as String?;
        if (startUrl == null) throw Exception('This photo has no automatic mask yet.');

        final results = await Future.wait([
          _service.fetchBytes(info['image_url'] as String).then(decodeImageBytes),
          _loadMask(startUrl, data),
        ]);

        if (!mounted || request != _request) {
          (results[0] as ui.Image).dispose();
          return;
        }

        _canvas.setImages(
          photo: results[0] as ui.Image,
          model: results[1] as MaskModel,
          roiPolygon: _roiPolygon(data),
          editable: data['editable'] == true,
        );
        _baseEditId = start['edit_id'] as int?;
        _baseLabel = _startLabel(start);
      }

      if (!mounted || request != _request) return;

      setState(() {
        _data = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;

      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _startLabel(Map<String, dynamic> start) {
    switch (start['from']) {
      case 'active_edit':
        return 'edit #${start['edit_id']} (in use)';
      case 'draft':
        return 'draft #${start['edit_id']}';
      default:
        return 'automatic ${start['from']}';
    }
  }

  // ------------------------------------------------------------
  // Leaving the photo with unsaved changes
  // ------------------------------------------------------------

  Future<bool> _confirmDiscard() async {
    if (!_changed) return true;

    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard your changes?'),
        content: const Text('The mask has changes that are not saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: GrowthColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    _focusNode.requestFocus();
    return discard == true;
  }

  Future<void> _go(int index) async {
    if (index < 0 || index >= widget.photos.length || index == _index || _busy) return;
    if (!await _confirmDiscard()) return;
    if (!mounted) return;

    setState(() {
      _index = index;
      _data = null;
    });
    _load();
  }

  Future<void> _close() async {
    if (await _confirmDiscard() && mounted) {
      Navigator.of(context).pop();
    }
  }

  // ------------------------------------------------------------
  // Keyboard
  // ------------------------------------------------------------

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;

    // Space + drag pans; keep Space from pressing a focused button
    if (key == LogicalKeyboardKey.space) return KeyEventResult.handled;

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed || keyboard.isMetaPressed;

    if (ctrl && key == LogicalKeyboardKey.keyZ) {
      keyboard.isShiftPressed ? _redo() : _undo();
    } else if (ctrl && key == LogicalKeyboardKey.keyY) {
      _redo();
    } else if (key == LogicalKeyboardKey.bracketLeft) {
      _setRadius(_canvas.brushRadius / 1.25);
    } else if (key == LogicalKeyboardKey.bracketRight) {
      _setRadius(_canvas.brushRadius * 1.25);
    } else if (key == LogicalKeyboardKey.keyB && !ctrl) {
      _setTool(MaskTool.brush);
    } else if (key == LogicalKeyboardKey.keyL && !ctrl) {
      _setTool(MaskTool.lasso);
    } else if (key == LogicalKeyboardKey.keyX && !ctrl) {
      _setAdd(!_canvas.add);
    } else if (key == LogicalKeyboardKey.keyF && !ctrl) {
      _canvas.fit();
    } else if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.pageDown) {
      _go(_index + 1);
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.pageUp) {
      _go(_index - 1);
    } else if (key == LogicalKeyboardKey.escape) {
      _close();
    } else {
      return KeyEventResult.ignored;
    }

    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------
  // Tools
  // ------------------------------------------------------------

  void _setRadius(double r) {
    setState(() {
      _canvas.brushRadius = r
          .clamp(MaskCanvasController.minRadius, MaskCanvasController.maxRadius)
          .toDouble();
    });
    _canvas.update();
  }

  void _setTool(MaskTool tool) {
    setState(() => _canvas.tool = tool);
    _canvas.update();
  }

  void _setAdd(bool add) {
    setState(() => _canvas.add = add);
    _canvas.update();
  }

  void _undo() {
    if (_canvas.drawing || _model?.undo() != true) return;
    _canvas.changed();
  }

  void _redo() {
    if (_canvas.drawing || _model?.redo() != true) return;
    _canvas.changed();
  }

  // Replace the mask with the automatic one (one undo step)
  Future<void> _startAgain() async {
    final data = _data;
    final model = _model;
    if (data == null || model == null || _busy) return;

    final url = _map(data['auto'])?['mask_url'] as String?;
    if (url == null) return;

    setState(() => _busy = true);

    try {
      final auto = await _loadMask(url, data);
      if (!mounted) return;

      if (model.replaceWith(auto)) _canvas.changed();
      _baseEditId = null;
      _baseLabel = 'automatic ${_map(data['auto'])?['method'] ?? 'hsv_v3'}';
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focusNode.requestFocus();
    }
  }

  // Edit an earlier edit's mask (history is cleared)
  Future<void> _loadEdit(Map<String, dynamic> edit) async {
    final data = _data;
    if (data == null || _busy) return;
    if (!await _confirmDiscard()) return;

    setState(() => _busy = true);

    try {
      final model = await _loadMask(edit['mask_url'] as String, data);
      if (!mounted) return;

      _canvas.setModel(model);
      _baseEditId = edit['id'] as int;
      _baseLabel = 'edit #${edit['id']}';
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focusNode.requestFocus();
    }
  }

  // ------------------------------------------------------------
  // Save / make active / revert
  // ------------------------------------------------------------

  Future<void> _save() async {
    final model = _model;
    final data = _data;
    if (model == null || data == null || !_editable || !_changed || _busy) return;

    final autoPixels = maskNum(_map(data['auto'])?['pixels']);
    final choice = await showDialog<_SaveChoice>(
      context: context,
      builder: (context) => _SaveDialog(
        pixels: model.count,
        autoPixels: autoPixels,
        hasActiveEdit: data['active_edit'] != null,
        hasDraft: data['draft_edit'] != null,
      ),
    );
    _focusNode.requestFocus();
    if (choice == null || !mounted) return;

    setState(() => _busy = true);

    try {
      final livePixels = model.count;
      final png = await encodeMaskPng(model);

      final result = await _service.saveEdit(
        siteId: widget.siteId,
        shelfId: widget.shelfId,
        layerId: _photo.layerId,
        imageId: _photo.imageId,
        maskPng: png,
        reason: choice.reason,
        action: choice.action,
        note: choice.note,
        parentEditId: _baseEditId,
      );

      final edit = _map(result['edit'])!;
      final serverPixels = maskNum(edit['canopy_pixels'])?.round();

      model.markSaved();
      _baseEditId = edit['id'] as int;
      _baseLabel = choice.action == 'apply'
          ? 'edit #${edit['id']} (in use)'
          : 'draft #${edit['id']}';

      if (serverPixels == livePixels) {
        _snack(
          choice.action == 'apply'
              ? 'Saved and applied as edit #${edit['id']} (${maskThousands(serverPixels)} px).'
              : 'Saved as draft #${edit['id']} (${maskThousands(serverPixels)} px).',
        );
      } else {
        _snack(
          'Saved as #${edit['id']}, but the server counted '
          '${maskThousands(serverPixels)} px (editor: ${maskThousands(livePixels)} px).',
          error: true,
        );
      }

      await _load(keepMask: true);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focusNode.requestFocus();
    }
  }

  Future<bool> _confirm(String title, String text, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    );
    _focusNode.requestFocus();
    return ok == true;
  }

  Future<void> _makeActive(Map<String, dynamic> edit) async {
    if (_busy || !_editable) return;
    if (!await _confirmDiscard()) return;
    if (!mounted) return;

    if (!await _confirm(
      'Use edit #${edit['id']}?',
      'This photo will use ${maskThousands(edit['canopy_pixels'])} green pixels. '
          'Its daily record (and harvest value, if it is the harvest photo) will change.',
      'Make active',
    )) {
      return;
    }

    await _run(() => _service.activateEdit(
          siteId: widget.siteId,
          shelfId: widget.shelfId,
          layerId: _photo.layerId,
          imageId: _photo.imageId,
          editId: edit['id'] as int,
        ), 'Edit #${edit['id']} is now in use.');
  }

  Future<void> _revert() async {
    if (_busy || !_editable) return;
    if (!await _confirmDiscard()) return;
    if (!mounted) return;

    if (!await _confirm(
      'Revert to the automatic mask?',
      'The photo goes back to the automatic measurement. The edit is kept '
          '(inactive) and can be made active again.',
      'Revert',
    )) {
      return;
    }

    await _run(() => _service.revert(
          siteId: widget.siteId,
          shelfId: widget.shelfId,
          layerId: _photo.layerId,
          imageId: _photo.imageId,
        ), 'Reverted to the automatic mask.');
  }

  Future<void> _run(Future<Map<String, dynamic>> Function() call, String done) async {
    setState(() => _busy = true);

    try {
      await call();
      _snack(done);
      await _load(); // the mask starts again from what is now in use
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focusNode.requestFocus();
    }
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? GrowthColors.red : null,
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final info = _map(_data?['photo']);

    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: GrowthColors.page,
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Modify Green Mask',
                  style: GrowthStyle.text(size: 16, weight: FontWeight.w800),
                ),
                Text(
                  [
                    photo.layerCode,
                    if ((info?['day'] ?? photo.day) != null) 'Day ${info?['day'] ?? photo.day}',
                    if (info?['date'] != null) maskDate(info?['date']),
                  ].join('  \u00B7  '),
                  style: GrowthStyle.text(size: 12, weight: FontWeight.w500, color: GrowthColors.muted),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Previous photo (\u2190)',
                onPressed: _index > 0 && !_busy ? () => _go(_index - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Center(
                child: Text(
                  '${_index + 1} / ${widget.photos.length}',
                  style: GrowthStyle.text(size: 13, weight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Next photo (\u2192)',
                onPressed: _index < widget.photos.length - 1 && !_busy ? () => _go(_index + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_data == null) {
      if (_error == null) {
        return const Center(child: CircularProgressIndicator(color: GrowthColors.accent));
      }

      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 36, color: GrowthColors.red),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: GrowthStyle.text(size: 13.5, color: GrowthColors.body),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: GrowthStyle.softButton,
                onPressed: _load,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;

        final editorArea = Column(
          children: [
            ExcludeFocus(child: _buildToolbar()),
            const SizedBox(height: 10),
            Expanded(child: _buildCanvas()),
            const SizedBox(height: 6),
            _buildHelp(),
          ],
        );

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                  child: editorArea,
                ),
              ),
              SizedBox(
                width: 360,
                child: ExcludeFocus(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(6, 12, 16, 24),
                    child: _buildPanel(),
                  ),
                ),
              ),
            ],
          );
        }

        return Column(
          children: [
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                child: editorArea,
              ),
            ),
            Expanded(
              flex: 2,
              child: ExcludeFocus(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 20),
                  child: _buildPanel(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------
  // Toolbar
  // ------------------------------------------------------------

  Widget _buildToolbar() {
    final editable = _editable && !_busy;
    final roiApplies = _canvas.roiPolygon != null;

    Widget toggle<T>(T value, T current, String label, IconData icon, String tip,
        void Function(T) onTap, {bool enabled = true}) {
      final selected = value == current;
      return Tooltip(
        message: tip,
        child: ChoiceChip(
          avatar: Icon(icon, size: 16, color: selected ? GrowthColors.accentStrong : GrowthColors.body),
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          selectedColor: GrowthColors.accentSoft,
          onSelected: enabled ? (_) => onTap(value) : null,
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        toggle(MaskTool.brush, _canvas.tool, 'Brush', Icons.brush_outlined, 'Brush (B)',
            _setTool, enabled: editable),
        toggle(MaskTool.lasso, _canvas.tool, 'Lasso', Icons.gesture_rounded, 'Lasso (L)',
            _setTool, enabled: editable),
        const SizedBox(width: 6),
        toggle(true, _canvas.add, 'Add', Icons.add_circle_outline, 'Add leaf pixels (X switches)',
            _setAdd, enabled: editable),
        toggle(false, _canvas.add, 'Erase', Icons.remove_circle_outline,
            'Erase leaf pixels (X switches)', _setAdd, enabled: editable),
        const SizedBox(width: 6),
        // Always shown (disabled for the lasso), so switching tools does
        // not change the toolbar height and move the photo
        Tooltip(
            message: 'Brush size ( [  and  ] )',
            child: SizedBox(
              width: 190,
              child: Row(
                children: [
                  Text('Size ${(_canvas.brushRadius * 2).round()} px',
                      style: GrowthStyle.text(size: 12, weight: FontWeight.w600)),
                  Expanded(
                    child: Slider(
                      value: _canvas.brushRadius,
                      min: MaskCanvasController.minRadius,
                      max: MaskCanvasController.maxRadius,
                      activeColor: GrowthColors.accent,
                      onChanged: editable && _canvas.tool == MaskTool.brush ? _setRadius : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        IconButton(
          tooltip: 'Undo (Ctrl+Z)',
          onPressed: editable && (_model?.canUndo ?? false) ? _undo : null,
          icon: const Icon(Icons.undo_rounded),
        ),
        IconButton(
          tooltip: 'Redo (Ctrl+Y)',
          onPressed: editable && (_model?.canRedo ?? false) ? _redo : null,
          icon: const Icon(Icons.redo_rounded),
        ),
        const SizedBox(width: 6),
        toggle(MaskView.overlay, _canvas.view, 'Photo + mask', Icons.layers_outlined,
            'Show the mask over the photo', (v) => setState(() => _canvas.view = v)),
        toggle(MaskView.mask, _canvas.view, 'Mask', Icons.contrast_rounded,
            'Show only the mask (white = leaf)', (v) => setState(() => _canvas.view = v)),
        toggle(MaskView.photo, _canvas.view, 'Photo', Icons.image_outlined,
            'Show only the photo', (v) => setState(() => _canvas.view = v)),
        if (roiApplies)
          FilterChip(
            label: const Text('ROI'),
            selected: _canvas.showRoi,
            selectedColor: GrowthColors.amberSoft,
            onSelected: (v) => setState(() => _canvas.showRoi = v),
          ),
        if (_isLoading || _busy)
          const Padding(
            padding: EdgeInsets.only(left: 6),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: GrowthColors.accent),
            ),
          ),
      ],
    );
  }

  Widget _buildCanvas() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        children: [
          Positioned.fill(
            child: MaskCanvas(
              key: const ValueKey('mask-canvas'),
              controller: _canvas,
              focusNode: _focusNode,
            ),
          ),
          Positioned(
            right: 10,
            bottom: 10,
            child: ExcludeFocus(
              child: AnimatedBuilder(
                animation: _canvas,
                builder: (context, _) => Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Zoom out',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _canvas.zoomBy(1 / 1.5),
                        icon: const Icon(Icons.remove_rounded, size: 18),
                      ),
                      Text('${(_canvas.scale * 100).round()}%',
                          style: GrowthStyle.text(size: 12, weight: FontWeight.w700)),
                      IconButton(
                        tooltip: 'Zoom in',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _canvas.zoomBy(1.5),
                        icon: const Icon(Icons.add_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Fit (F)',
                        visualDensity: VisualDensity.compact,
                        onPressed: _canvas.fit,
                        icon: const Icon(Icons.fit_screen_outlined, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHelp() {
    // Fixed height and text, so the canvas never changes size
    return SizedBox(
      height: 34,
      child: Text(
        _editable
            ? 'Left-drag: paint / lasso  \u00B7  Right/middle-drag or Space+drag: pan  \u00B7  '
                'Wheel: zoom  \u00B7  [ ]: brush size  \u00B7  B / L: brush / lasso  \u00B7  '
                'X: add / erase  \u00B7  Ctrl+Z / Ctrl+Y: undo / redo  \u00B7  \u2190 \u2192: photos'
            : 'View only  \u00B7  Right/middle-drag or Space+drag: pan  \u00B7  Wheel: zoom',
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: GrowthStyle.text(size: 11.5, color: GrowthColors.muted),
      ),
    );
  }

  // ------------------------------------------------------------
  // Side panel
  // ------------------------------------------------------------

  Widget _buildPanel() {
    final data = _data!;
    final info = _map(data['photo'])!;
    final auto = _map(data['auto']);
    final effective = _map(data['effective']);
    final roi = _map(data['roi']);
    final active = _map(data['active_edit']);
    final usesEdit = effective?['mask_edit_id'] != null;
    final autoPixels = maskNum(auto?['pixels']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_editable) ...[
          _notice(
            'This photo cannot be edited: only the daily photo of a growing '
            'cycle, up to its harvest or end date, can be.',
          ),
          const SizedBox(height: 12),
        ],
        // Live count of the mask being edited
        AnimatedBuilder(
          animation: _canvas,
          builder: (context, _) {
            final count = _model?.count;
            final pct = count == null || autoPixels == null || autoPixels == 0
                ? null
                : (count - autoPixels) / autoPixels * 100;

            return _section(
              'This mask',
              [
                Text(
                  '${maskThousands(count)} px',
                  key: const ValueKey('live-count'),
                  style: GrowthStyle.text(size: 22, weight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${maskPct(pct)} vs automatic  \u00B7  started from $_baseLabel'
                  '${_changed ? '  \u00B7  not saved' : ''}',
                  style: GrowthStyle.text(
                    size: 12,
                    color: _changed ? GrowthColors.amber : GrowthColors.muted,
                    weight: _changed ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (_editable) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: GrowthStyle.primaryButton,
                    onPressed: _changed && !_busy ? _save : null,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Save\u2026'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: GrowthStyle.outlinedButton,
                    onPressed: !_busy && auto?['mask_url'] != null ? _startAgain : null,
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: Text('Start again from ${auto?['method'] ?? 'hsv_v3'}'),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        _section(
          'Used by the app',
          [
            _row('Method', usesEdit
                ? 'Manual edit #${effective?['mask_edit_id']}'
                : (effective?['method'] ?? '--').toString()),
            _row('Green pixels', maskThousands(effective?['pixels'])),
            _row('Canopy area', _cm2(effective?['cm2'])),
            if (usesEdit && active != null && _editable) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: GrowthStyle.dangerOutlinedButton,
                onPressed: _busy ? null : _revert,
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: const Text('Revert to automatic'),
              ),
            ],
          ],
          trailing: usesEdit ? maskTag('EDITED') : null,
        ),
        const SizedBox(height: 12),
        _section('Automatic (${auto?['method'] ?? 'hsv_v3'})', [
          _row('Green pixels', maskThousands(auto?['pixels'])),
          _row('Canopy area', _cm2(auto?['cm2'])),
          if (auto?['status'] != null && auto?['status'] != 'ok')
            _row('Status', auto!['status'].toString()),
        ]),
        const SizedBox(height: 12),
        _buildHistory(),
        const SizedBox(height: 12),
        _section('Photo', [
          _row('Layer', info['layer_code']?.toString() ?? '--'),
          _row('Cycle', info['cycle_id'] == null
              ? '--'
              : '#${info['cycle_id']} (${(info['cycle_status'] ?? '').toString().toLowerCase()})'),
          _row('Taken', '${maskDate(info['captured_at'])}  ${maskClock(info['captured_at'])}'),
          _row('Type', info['capture_type']?.toString() ?? '--'),
          _row('Size', '${info['width']} \u00D7 ${info['height']}'),
          _row('ROI', roi == null
              ? 'None (whole photo)'
              : roi['applies'] == true
                  ? '#${roi['id']} (outside is not counted)'
                  : '#${roi['id']} (different photo size, not used)'),
          _row('cm\u00B2 per pixel', data['cm2_per_pixel'] == null
              ? 'No calibration'
              : maskNum(data['cm2_per_pixel'])!.toStringAsPrecision(4)),
        ]),
      ],
    );
  }

  Widget _buildHistory() {
    final edits = _edits;

    return _section(
      'Edit history',
      edits.isEmpty
          ? [
              Text('No manual edits yet.',
                  style: GrowthStyle.text(size: 12.5, color: GrowthColors.muted)),
            ]
          : [for (final e in edits) _historyItem(e)],
    );
  }

  Widget _historyItem(Map<String, dynamic> e) {
    final status = e['status'] as String;
    final isBase = _baseEditId == e['id'];

    final pill = switch (status) {
      'ACTIVE' => GrowthStyle.pill('In use', GrowthColors.accentStrong, GrowthColors.accentSoft),
      'DRAFT' => GrowthStyle.pill('Draft', GrowthColors.amber, GrowthColors.amberSoft),
      _ => GrowthStyle.pill('Inactive', GrowthColors.body, GrowthColors.line),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
      decoration: BoxDecoration(
        color: isBase ? GrowthColors.accentSoft.withValues(alpha: 0.5) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GrowthColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Edit #${e['id']}', style: GrowthStyle.text(size: 13, weight: FontWeight.w800)),
              const SizedBox(width: 8),
              pill,
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${maskDate(e['created_at'], withYear: false)} ${maskClock(e['created_at'])}',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GrowthStyle.text(size: 11.5, color: GrowthColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${maskThousands(e['canopy_pixels'])} px  (${maskPct(e['change_pct'])})  \u00B7  ${maskReason(e['reason'])}',
            style: GrowthStyle.text(size: 12, color: GrowthColors.body),
          ),
          if (e['note'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(e['note'].toString(),
                  style: GrowthStyle.text(size: 12, color: GrowthColors.muted)),
            ),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: _busy || isBase ? null : () => _loadEdit(e),
                child: Text(isBase ? 'Being edited' : 'Edit this mask'),
              ),
              if (status != 'ACTIVE' && _editable)
                TextButton(
                  onPressed: _busy ? null : () => _makeActive(e),
                  child: const Text('Make active'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _cm2(dynamic value) {
    final cm2 = maskNum(value);
    return cm2 == null ? '--' : '${cm2.toStringAsFixed(1)} cm\u00B2';
  }

  Widget _notice(String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: GrowthColors.amberSoft, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline_rounded, size: 18, color: GrowthColors.amber),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: GrowthStyle.text(size: 12.5, color: GrowthColors.body))),
        ],
      ),
    );
  }

  Widget _section(String title, List<Widget> children, {Widget? trailing}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: GrowthStyle.card(radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: GrowthStyle.text(size: 13.5, weight: FontWeight.w800)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: GrowthStyle.text(size: 12.5, color: GrowthColors.muted)),
          ),
          Expanded(
            child: Text(value, style: GrowthStyle.text(size: 12.5, weight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Save dialog
// ============================================================

class _SaveChoice {
  final String reason;
  final String action;
  final String? note;

  const _SaveChoice(this.reason, this.action, this.note);
}

class _SaveDialog extends StatefulWidget {
  final int pixels;
  final num? autoPixels;
  final bool hasActiveEdit;
  final bool hasDraft;

  const _SaveDialog({
    required this.pixels,
    required this.autoPixels,
    required this.hasActiveEdit,
    required this.hasDraft,
  });

  @override
  State<_SaveDialog> createState() => _SaveDialogState();
}

class _SaveDialogState extends State<_SaveDialog> {
  final TextEditingController _note = TextEditingController();
  String? _reason;

  static const _reasons = {
    'MISSING': 'Missing leaves',
    'EXTRA': 'Extra (non-leaf)',
    'BOTH': 'Both',
  };

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _done(String action) {
    Navigator.pop(context, _SaveChoice(_reason!, action, _note.text.trim().isEmpty ? null : _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final auto = widget.autoPixels;
    final pct = auto == null || auto == 0 ? null : (widget.pixels - auto) / auto * 100;

    return AlertDialog(
      title: const Text('Save mask'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${maskThousands(widget.pixels)} green pixels (${maskPct(pct)} vs automatic)',
              style: GrowthStyle.text(size: 14, weight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            Text('What was wrong with the automatic mask?',
                style: GrowthStyle.text(size: 13, color: GrowthColors.body)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final r in _reasons.entries)
                  ChoiceChip(
                    label: Text(r.value),
                    selected: _reason == r.key,
                    selectedColor: GrowthColors.accentSoft,
                    onSelected: (_) => setState(() => _reason = r.key),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              maxLength: 1000,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                'Draft: saved for later, the app keeps its current values'
                    '${widget.hasDraft ? ' (replaces the current draft)' : ''}.',
                'Apply: this photo\u2019s daily record and harvest value use this mask'
                    '${widget.hasActiveEdit ? ' (replaces the edit in use)' : ''}.',
              ].join('\n'),
              style: GrowthStyle.text(size: 11.5, color: GrowthColors.muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        OutlinedButton(
          onPressed: _reason == null ? null : () => _done('draft'),
          child: const Text('Save as draft'),
        ),
        ElevatedButton(
          style: GrowthStyle.primaryButton,
          onPressed: _reason == null ? null : () => _done('apply'),
          child: const Text('Save and apply'),
        ),
      ],
    );
  }
}
