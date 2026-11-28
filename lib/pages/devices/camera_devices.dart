import 'package:flutter/material.dart';

import '../../services/device_service.dart';
import '../../services/layer_service.dart';
import '../../services/shelf_service.dart';
import 'devices_page.dart' show FarmTabTheme;

// ─────────────────────────────────────────────────────────────
// CAMERAS on the Devices page
// - CameraCard: name, serial, site / shelf / layer, last seen
// - showReassignCameraDialog: move a camera to another layer (Admin)
// ─────────────────────────────────────────────────────────────

// "Last seen 5 min ago" from an ISO time, or "Never connected"
String cameraLastSeen(dynamic value) {
  final time = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (time == null) return 'Never connected';

  final age = DateTime.now().difference(time);

  if (age.inMinutes < 2) return 'Last seen just now';
  if (age.inMinutes < 60) return 'Last seen ${age.inMinutes} min ago';
  if (age.inHours < 24) {
    return 'Last seen ${age.inHours} ${age.inHours == 1 ? 'hour' : 'hours'} ago';
  }

  final days = age.inDays;
  return 'Last seen $days ${days == 1 ? 'day' : 'days'} ago';
}

String _nameOf(Map<String, dynamic>? item, String fallback) {
  final name = item?['name'] ?? item?['display_name'];
  return (name == null || name.toString().trim().isEmpty)
      ? fallback
      : name.toString();
}

class CameraCard extends StatelessWidget {
  final Map<String, dynamic> camera;

  // Null for Staff: they can only view
  final VoidCallback? onReassign;

  const CameraCard({super.key, required this.camera, this.onReassign});

  @override
  Widget build(BuildContext context) {
    final site = camera['site'] as Map?;
    final shelf = camera['shelf'] as Map?;
    final layer = camera['layer'] as Map?;
    final isActive = camera['is_active'] != false;

    final serial = camera['serial_number']?.toString() ?? '';
    final name = camera['name']?.toString();
    final hasName = name != null && name.trim().isNotEmpty;

    final layerText = layer == null
        ? 'No layer'
        : '${_nameOf(Map<String, dynamic>.from(layer), 'Layer')} · ${layer['code']}';

    return Container(
      decoration: FarmTabTheme.cardDecoration,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: FarmTabTheme.mist,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.photo_camera_rounded,
                  size: 20,
                  color: FarmTabTheme.grove,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasName ? name : 'Camera',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FarmTabTheme.font(
                        size: 16,
                        weight: FontWeight.w700,
                        color: FarmTabTheme.textH,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      serial,
                      style: FarmTabTheme.font(
                        size: 12,
                        weight: FontWeight.w500,
                        color: FarmTabTheme.textM,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isActive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Inactive',
                    style: FarmTabTheme.font(
                      size: 11.5,
                      weight: FontWeight.w600,
                      color: FarmTabTheme.textM,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: FarmTabTheme.border, height: 1),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _chip(
                  Icons.location_city_rounded,
                  _nameOf(
                    site == null ? null : Map<String, dynamic>.from(site),
                    'No site',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _chip(
                  Icons.view_module_rounded,
                  _nameOf(
                    shelf == null ? null : Map<String, dynamic>.from(shelf),
                    'No shelf',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _chip(Icons.layers_rounded, layerText),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 14,
                color: FarmTabTheme.textM,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  cameraLastSeen(camera['last_seen_at']),
                  style: FarmTabTheme.font(
                    size: 12,
                    weight: FontWeight.w500,
                    color: FarmTabTheme.textM,
                  ),
                ),
              ),
              if (onReassign != null)
                TextButton.icon(
                  onPressed: onReassign,
                  icon: const Icon(
                    Icons.swap_horiz_rounded,
                    size: 17,
                    color: FarmTabTheme.grove,
                  ),
                  label: Text(
                    'Reassign',
                    style: FarmTabTheme.font(
                      size: 13,
                      weight: FontWeight.w600,
                      color: FarmTabTheme.grove,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: FarmTabTheme.grove),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FarmTabTheme.font(
                size: 12.5,
                weight: FontWeight.w600,
                color: FarmTabTheme.textH,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// REASSIGN (Admin only): pick a shelf of the same site, then a layer.
// Returns true when the camera was moved.
// ─────────────────────────────────────────────────────────────

Future<bool> showReassignCameraDialog(
  BuildContext context, {
  required Map<String, dynamic> camera,
  required List<Map<String, dynamic>> allCameras,
}) async {
  final moved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ReassignDialog(camera: camera, allCameras: allCameras),
  );

  return moved == true;
}

class _ReassignDialog extends StatefulWidget {
  final Map<String, dynamic> camera;
  final List<Map<String, dynamic>> allCameras;

  const _ReassignDialog({required this.camera, required this.allCameras});

  @override
  State<_ReassignDialog> createState() => _ReassignDialogState();
}

class _ReassignDialogState extends State<_ReassignDialog> {
  final DeviceService _deviceService = DeviceService();
  final ShelfService _shelfService = ShelfService();
  final LayerService _layerService = LayerService();

  List<Map<String, dynamic>> _shelves = [];
  List<Map<String, dynamic>> _layers = [];
  int? _shelfId;
  int? _layerId;

  bool _loading = true;
  bool _saving = false;
  String? _error;

  int? get _siteId => (widget.camera['site'] as Map?)?['id'] as int?;
  int? get _currentLayerId => (widget.camera['layer'] as Map?)?['id'] as int?;

  // Layers that already have another active camera
  Set<int> get _takenLayers => {
    for (final c in widget.allCameras)
      if (c['id'] != widget.camera['id'] &&
          c['is_active'] != false &&
          (c['layer'] as Map?)?['id'] is int)
        (c['layer'] as Map)['id'] as int,
  };

  @override
  void initState() {
    super.initState();
    _shelfId = (widget.camera['shelf'] as Map?)?['id'] as int?;
    _loadShelves();
  }

  Future<void> _loadShelves() async {
    final siteId = _siteId;

    if (siteId == null) {
      setState(() {
        _loading = false;
        _error = 'This camera has no site. It cannot be moved here.';
      });
      return;
    }

    try {
      final shelves = await _shelfService.getShelves(siteId: siteId);

      if (!mounted) return;

      setState(() {
        _shelves = shelves
            .map((s) => Map<String, dynamic>.from(s as Map))
            .toList();
      });

      if (_shelfId != null) await _loadLayers(_shelfId!);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadLayers(int shelfId) async {
    setState(() {
      _layers = [];
      _layerId = null;
      _error = null;
    });

    try {
      final layers = await _layerService.getShelfLayers(
        siteId: _siteId!,
        shelfId: shelfId,
      );

      if (!mounted) return;
      setState(() => _layers = layers);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _submit() async {
    if (_shelfId == null || _layerId == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await _deviceService.reassignCamera(
        siteId: _siteId!,
        deviceId: widget.camera['id'] as int,
        shelfId: _shelfId!,
        layerId: _layerId!,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      // e.g. 409: the current layer has an active growing cycle
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final taken = _takenLayers;
    final serial = widget.camera['serial_number']?.toString() ?? '';

    return AlertDialog(
      backgroundColor: FarmTabTheme.white,
      surfaceTintColor: FarmTabTheme.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Reassign camera',
        style: FarmTabTheme.font(
          size: 17,
          weight: FontWeight.w700,
          color: FarmTabTheme.textH,
        ),
      ),
      content: SizedBox(
        width: 380,
        child: _loading
            ? const SizedBox(
                height: 120,
                child: Center(
                  child: CircularProgressIndicator(color: FarmTabTheme.grove),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    serial,
                    style: FarmTabTheme.font(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: FarmTabTheme.textM,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    initialValue: _shelves.any((s) => s['id'] == _shelfId)
                        ? _shelfId
                        : null,
                    isExpanded: true,
                    decoration: registerInputDecoration('Shelf'),
                    items: [
                      for (final shelf in _shelves)
                        DropdownMenuItem(
                          value: shelf['id'] as int,
                          child: Text(_nameOf(shelf, 'Shelf ${shelf['id']}')),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() => _shelfId = value);
                            _loadLayers(value);
                          },
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    key: ValueKey('layers-$_shelfId-${_layers.length}'),
                    initialValue: _layerId,
                    isExpanded: true,
                    decoration: registerInputDecoration('New layer'),
                    items: [
                      for (final layer in _layers)
                        DropdownMenuItem(
                          value: layer['layer_id'] as int,
                          enabled:
                              layer['layer_id'] != _currentLayerId &&
                              !taken.contains(layer['layer_id']),
                          child: Text(
                            '${_nameOf(layer, 'Layer')} · ${layer['code']}'
                            '${layer['layer_id'] == _currentLayerId ? '  (current)' : taken.contains(layer['layer_id']) ? '  (has a camera)' : ''}',
                            style: TextStyle(
                              color:
                                  layer['layer_id'] == _currentLayerId ||
                                      taken.contains(layer['layer_id'])
                                  ? FarmTabTheme.textM
                                  : FarmTabTheme.textH,
                            ),
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _layerId = value),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Let the camera upload its waiting photos first: '
                    'photos are saved to the layer it is on when they arrive.',
                    style: FarmTabTheme.font(
                      size: 11.5,
                      weight: FontWeight.w400,
                      color: FarmTabTheme.textM,
                      height: 1.4,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: FarmTabTheme.font(
                        size: 12.5,
                        weight: FontWeight.w600,
                        color: FarmTabTheme.alertRed,
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(
            'Cancel',
            style: FarmTabTheme.font(
              size: 13.5,
              weight: FontWeight.w600,
              color: FarmTabTheme.textB,
            ),
          ),
        ),
        ElevatedButton(
          onPressed: (_saving || _layerId == null) ? null : _submit,
          style: registerButtonStyle,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: FarmTabTheme.white,
                  ),
                )
              : Text(
                  'Move camera',
                  style: FarmTabTheme.font(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: FarmTabTheme.white,
                  ),
                ),
        ),
      ],
    );
  }
}

// Shared form styling for the camera dialogs and the Register Device page
InputDecoration registerInputDecoration(String label, {String? hint}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: const Color(0xFFF7F7F7),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: FarmTabTheme.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: FarmTabTheme.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: FarmTabTheme.grove),
    ),
  );
}

final ButtonStyle registerButtonStyle = ElevatedButton.styleFrom(
  backgroundColor: FarmTabTheme.grove,
  foregroundColor: FarmTabTheme.white,
  elevation: 0,
  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
);
