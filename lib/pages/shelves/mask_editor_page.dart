import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/layer_service.dart';
import '../../services/mask_edit_service.dart';
import 'growth_style.dart';

// ─────────────────────────────────────────────────────────────
// "Modify Green Mask" (developer tool, admins only, ENABLE_MASK_EDITOR).
//
// One photo with its green mask: the automatic hsv_v3 mask, or a manual
// edit. Shows what the app uses for this photo, the automatic result,
// the draft and every earlier edit. Previous / Next (or the arrow keys)
// move through the photos it was opened with.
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

enum _MaskView { photo, overlay, mask }

class MaskEditorPage extends StatefulWidget {
  final int siteId;
  final int shelfId;
  final List<MaskEditorPhoto> photos;
  final int startIndex;

  const MaskEditorPage({
    super.key,
    required this.siteId,
    required this.shelfId,
    required this.photos,
    this.startIndex = 0,
  });

  @override
  State<MaskEditorPage> createState() => _MaskEditorPageState();
}

class _MaskEditorPageState extends State<MaskEditorPage> {
  final MaskEditService _service = MaskEditService();
  final FocusNode _focusNode = FocusNode();
  final TransformationController _zoom = TransformationController();

  late int _index;
  Map<String, dynamic>? _data;
  bool _isLoading = true;
  String? _error;

  // Ignore answers to requests for a photo we already left
  int _request = 0;

  _MaskView _view = _MaskView.overlay;
  bool _showRoi = true;

  // Which mask is shown: 'start' (what the editor would start from),
  // 'auto' (hsv_v3) or 'edit:<id>'
  String _maskChoice = 'start';

  MaskEditorPhoto get _photo => widget.photos[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.startIndex.clamp(0, widget.photos.length - 1).toInt();
    _load();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _load() async {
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

  void _go(int index) {
    if (index < 0 || index >= widget.photos.length || index == _index) return;

    setState(() {
      _index = index;
      _maskChoice = 'start';
      _data = null;
      _zoom.value = Matrix4.identity();
    });

    _load();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.pageDown) {
      _go(_index + 1);
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.pageUp) {
      _go(_index - 1);
    } else if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
    } else {
      return KeyEventResult.ignored;
    }

    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------
  // Data helpers
  // ------------------------------------------------------------

  Map<String, dynamic>? _map(dynamic value) =>
      value == null ? null : Map<String, dynamic>.from(value as Map);

  List<Map<String, dynamic>> get _edits => ((_data?['edits'] as List?) ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  String? get _maskUrl {
    final data = _data;
    if (data == null) return null;

    if (_maskChoice == 'auto') return _map(data['auto'])?['mask_url'] as String?;

    if (_maskChoice.startsWith('edit:')) {
      final id = int.tryParse(_maskChoice.substring(5));
      final edit = _edits.where((e) => e['id'] == id).firstOrNull;
      return edit?['mask_url'] as String?;
    }

    return _map(data['start'])?['mask_url'] as String?;
  }

  String _startLabel() {
    final start = _map(_data?['start']);
    switch (start?['from']) {
      case 'active_edit':
        return 'In use: edit #${start?['edit_id']}';
      case 'draft':
        return 'Draft #${start?['edit_id']}';
      default:
        return 'Automatic (${start?['from'] ?? 'hsv_v3'})';
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final info = _map(_data?['photo']);

    return Focus(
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
                  if ((info?['day'] ?? photo.day) != null)
                    'Day ${info?['day'] ?? photo.day}',
                  if (info?['date'] != null) maskDate(info?['date']),
                ].join('  \u00B7  '),
                style: GrowthStyle.text(
                  size: 12,
                  weight: FontWeight.w500,
                  color: GrowthColors.muted,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Previous photo (\u2190)',
              onPressed: _index > 0 ? () => _go(_index - 1) : null,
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
              onPressed: _index < widget.photos.length - 1
                  ? () => _go(_index + 1)
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_data == null && _isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: GrowthColors.accent),
      );
    }

    if (_data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 36, color: GrowthColors.red),
              const SizedBox(height: 10),
              Text(
                _error ?? 'Unable to load this photo.',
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

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
                  child: Column(
                    children: [
                      _buildToolbar(),
                      const SizedBox(height: 12),
                      Expanded(child: _buildViewer()),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(8, 16, 20, 24),
                  child: _buildPanel(),
                ),
              ),
            ],
          );
        }

        final size = _imageSize();
        final viewerHeight = constraints.maxWidth * size.height / size.width;

        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          children: [
            _buildToolbar(),
            const SizedBox(height: 10),
            SizedBox(height: viewerHeight, child: _buildViewer()),
            const SizedBox(height: 14),
            _buildPanel(),
          ],
        );
      },
    );
  }

  Size _imageSize() {
    final info = _map(_data?['photo']);
    final w = maskNum(info?['width'])?.toDouble() ?? 1640;
    final h = maskNum(info?['height'])?.toDouble() ?? 1232;
    return Size(w, h);
  }

  // ------------------------------------------------------------
  // Toolbar: what to show
  // ------------------------------------------------------------

  Widget _buildToolbar() {
    final edits = _edits;
    final roi = _map(_data?['roi']);
    final roiApplies = roi != null && roi['applies'] == true;

    final choices = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: 'start', child: Text(_startLabel())),
      const DropdownMenuItem(value: 'auto', child: Text('Automatic (hsv_v3)')),
      for (final e in edits)
        DropdownMenuItem(
          value: 'edit:${e['id']}',
          child: Text('Edit #${e['id']} (${(e['status'] as String).toLowerCase()})'),
        ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final view in _MaskView.values)
          ChoiceChip(
            label: Text(switch (view) {
              _MaskView.photo => 'Photo',
              _MaskView.overlay => 'Photo + mask',
              _MaskView.mask => 'Mask only',
            }),
            selected: _view == view,
            selectedColor: GrowthColors.accentSoft,
            onSelected: (_) => setState(() => _view = view),
          ),
        if (roiApplies)
          FilterChip(
            label: const Text('ROI'),
            selected: _showRoi,
            selectedColor: GrowthColors.amberSoft,
            onSelected: (value) => setState(() => _showRoi = value),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: GrowthColors.line),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: choices.any((c) => c.value == _maskChoice) ? _maskChoice : 'start',
              items: choices,
              style: GrowthStyle.text(size: 13, weight: FontWeight.w600),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _maskChoice = value;
                  if (_view == _MaskView.photo) _view = _MaskView.overlay;
                });
              },
            ),
          ),
        ),
        if (_isLoading)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: GrowthColors.accent),
          ),
      ],
    );
  }

  // ------------------------------------------------------------
  // Photo, mask and ROI (zoom with the mouse wheel or pinch)
  // ------------------------------------------------------------

  // White mask pixels -> see-through magenta; black -> fully transparent
  static const ColorFilter _magenta = ColorFilter.matrix([
    0, 0, 0, 0, 255,
    0, 0, 0, 0, 0,
    0, 0, 0, 0, 255,
    0.55, 0, 0, 0, 0,
  ]);

  Widget _buildViewer() {
    final info = _map(_data?['photo'])!;
    final size = _imageSize();
    final maskUrl = _maskUrl;
    final roi = _map(_data?['roi']);
    final showRoi = _showRoi && roi != null && roi['applies'] == true;

    final photo = Image.network(
      LayerService.imageUrl(info['image_url'] as String),
      fit: BoxFit.fill,
      gaplessPlayback: true,
      errorBuilder: (context, error, stack) => _imageError(),
    );

    Widget? mask;
    if (maskUrl != null && _view != _MaskView.photo) {
      final image = Image.network(
        LayerService.imageUrl(maskUrl),
        key: ValueKey(maskUrl),
        fit: BoxFit.fill,
        gaplessPlayback: true,
        errorBuilder: (context, error, stack) => _imageError(),
      );
      mask = _view == _MaskView.overlay
          ? ColorFiltered(colorFilter: _magenta, child: image)
          : image;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: const Color(0xFF1B1F1D),
        child: InteractiveViewer(
          transformationController: _zoom,
          minScale: 1,
          maxScale: 12,
          child: Center(
            child: AspectRatio(
              aspectRatio: size.width / size.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_view == _MaskView.mask)
                    Container(color: Colors.black)
                  else
                    photo,
                  ?mask,
                  if (showRoi)
                    CustomPaint(
                      painter: _RoiPainter(
                        polygon: (roi['polygon'] as List)
                            .map((p) => Offset(
                                  maskNum((p as List)[0])!.toDouble(),
                                  maskNum(p[1])!.toDouble(),
                                ))
                            .toList(),
                        imageSize: size,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _imageError() {
    return Container(
      color: const Color(0xFF2A2F2C),
      alignment: Alignment.center,
      child: const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 30),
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
    final draft = _map(data['draft_edit']);
    final roi = _map(data['roi']);
    final editable = data['editable'] == true;
    final usesEdit = effective?['mask_edit_id'] != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!editable) ...[
          _notice(
            'This photo cannot be edited: only the daily photo of a growing '
            'cycle, up to its harvest or end date, can be.',
          ),
          const SizedBox(height: 12),
        ],
        _section(
          'Used by the app',
          [
            _row('Method', usesEdit
                ? 'Manual edit #${effective?['mask_edit_id']}'
                : (effective?['method'] ?? '--').toString()),
            _row('Green pixels', maskThousands(effective?['pixels'])),
            _row('Canopy area', _cm2(effective?['cm2'])),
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
        if (draft != null) ...[
          const SizedBox(height: 12),
          _section(
            'Draft #${draft['id']}',
            [
              _row('Green pixels', maskThousands(draft['canopy_pixels'])),
              _row('Change vs automatic', _pct(draft['change_pct'])),
              _row('Reason', maskReason(draft['reason'])),
              if (draft['note'] != null) _row('Note', draft['note'].toString()),
            ],
            trailing: maskTag('DRAFT'),
          ),
        ],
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
        const SizedBox(height: 12),
        _buildHistory(),
      ],
    );
  }

  Widget _buildHistory() {
    final edits = _edits;

    return _section(
      'Edit history',
      edits.isEmpty
          ? [
              Text(
                'No manual edits yet.',
                style: GrowthStyle.text(size: 12.5, color: GrowthColors.muted),
              ),
            ]
          : [
              for (final e in edits) _historyItem(e),
            ],
    );
  }

  Widget _historyItem(Map<String, dynamic> e) {
    final status = e['status'] as String;
    final selected = _maskChoice == 'edit:${e['id']}';

    final pill = switch (status) {
      'ACTIVE' => GrowthStyle.pill('In use', GrowthColors.accentStrong, GrowthColors.accentSoft),
      'DRAFT' => GrowthStyle.pill('Draft', GrowthColors.amber, GrowthColors.amberSoft),
      _ => GrowthStyle.pill('Inactive', GrowthColors.body, GrowthColors.line),
    };

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() {
        _maskChoice = 'edit:${e['id']}';
        if (_view == _MaskView.photo) _view = _MaskView.overlay;
      }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? GrowthColors.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: GrowthColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Edit #${e['id']}',
                  style: GrowthStyle.text(size: 13, weight: FontWeight.w800),
                ),
                const SizedBox(width: 8),
                pill,
                const Spacer(),
                Text(
                  '${maskDate(e['created_at'], withYear: false)} ${maskClock(e['created_at'])}',
                  style: GrowthStyle.text(size: 11.5, color: GrowthColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${maskThousands(e['canopy_pixels'])} px  (${_pct(e['change_pct'])})  \u00B7  ${maskReason(e['reason'])}',
              style: GrowthStyle.text(size: 12, color: GrowthColors.body),
            ),
            if (e['note'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  e['note'].toString(),
                  style: GrowthStyle.text(size: 12, color: GrowthColors.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _cm2(dynamic value) {
    final cm2 = maskNum(value);
    return cm2 == null ? '--' : '${cm2.toStringAsFixed(1)} cm\u00B2';
  }

  String _pct(dynamic value) {
    final pct = maskNum(value);
    if (pct == null) return '--';
    return '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}%';
  }

  Widget _notice(String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GrowthColors.amberSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline_rounded, size: 18, color: GrowthColors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: GrowthStyle.text(size: 12.5, color: GrowthColors.body)),
          ),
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
                child: Text(
                  title,
                  style: GrowthStyle.text(size: 13.5, weight: FontWeight.w800),
                ),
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
            child: Text(
              label,
              style: GrowthStyle.text(size: 12.5, color: GrowthColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GrowthStyle.text(size: 12.5, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

// The counted area (ROI): outside is darkened, the border is yellow
class _RoiPainter extends CustomPainter {
  final List<Offset> polygon;
  final Size imageSize;

  _RoiPainter({required this.polygon, required this.imageSize});

  @override
  void paint(Canvas canvas, Size size) {
    if (polygon.length < 3) return;

    final sx = size.width / imageSize.width;
    final sy = size.height / imageSize.height;

    final roi = Path()
      ..addPolygon(
        polygon.map((p) => Offset(p.dx * sx, p.dy * sy)).toList(),
        true,
      );

    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(roi, Offset.zero);

    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.45));
    canvas.drawPath(
      roi,
      Paint()
        ..color = const Color(0xFFFFD400)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RoiPainter old) =>
      old.polygon != polygon || old.imageSize != imageSize;
}
