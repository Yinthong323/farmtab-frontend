import 'package:flutter/material.dart';

import '../../services/device_service.dart';
import '../../services/layer_service.dart';
import '../../services/shelf_service.dart';
import '../../services/site_service.dart';
import 'camera_devices.dart';
import 'devices_page.dart' show FarmTabTheme;

// ─────────────────────────────────────────────────────────────
// REGISTER DEVICE (Admin only)
// The serial decides the form:
//   C-...  camera: name, password, site, shelf, layer
//   S-...  sensor: not available yet
//   other  sensor controllers keep using Add Shelf / Change Device
// Returns the registered camera, or null.
// The password is only sent once and is never shown again.
// ─────────────────────────────────────────────────────────────

enum _SerialKind { empty, camera, sensor, other }

class RegisterDevicePage extends StatefulWidget {
  final Map<String, dynamic> organisation;

  // Cameras already registered, to mark layers that have one
  final List<Map<String, dynamic>> cameras;

  const RegisterDevicePage({
    super.key,
    required this.organisation,
    required this.cameras,
  });

  @override
  State<RegisterDevicePage> createState() => _RegisterDevicePageState();
}

class _RegisterDevicePageState extends State<RegisterDevicePage> {
  static final RegExp _cameraSerial = RegExp(r'^C-[0-9A-F]{12}$');
  static const int _passwordMin = 8;
  static const int _passwordMax = 128;

  final DeviceService _deviceService = DeviceService();
  final SiteService _siteService = SiteService();
  final ShelfService _shelfService = ShelfService();
  final LayerService _layerService = LayerService();

  final _formKey = GlobalKey<FormState>();
  final TextEditingController _serialController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _shelves = [];
  List<Map<String, dynamic>> _layers = [];
  int? _siteId;
  int? _shelfId;
  int? _layerId;

  bool _loadingSites = true;
  bool _loadingShelves = false;
  bool _loadingLayers = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _serialController.addListener(() => setState(() {}));
    _loadSites();
  }

  @override
  void dispose() {
    _serialController.dispose();
    _nameController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  // ' c-aa:bb:cc:dd:ee:ff ' -> 'C-AABBCCDDEEFF' (same rule as the server)
  String get _serial =>
      _serialController.text.replaceAll(RegExp(r'[\s:]'), '').toUpperCase();

  _SerialKind get _kind {
    final serial = _serial;

    if (serial.length < 2) return _SerialKind.empty;
    if (serial.startsWith('C-')) return _SerialKind.camera;
    if (serial.startsWith('S-')) return _SerialKind.sensor;
    return _SerialKind.other;
  }

  // Layers that already have an active camera
  Set<int> get _takenLayers => {
    for (final c in widget.cameras)
      if (c['is_active'] != false && (c['layer'] as Map?)?['id'] is int)
        (c['layer'] as Map)['id'] as int,
  };

  // ------------------------------------------------------------
  // Site -> shelf -> layer
  // ------------------------------------------------------------

  Future<void> _loadSites() async {
    try {
      final sites = await _siteService.getSites(
        organisationId: widget.organisation['id'] as int,
      );

      if (!mounted) return;

      setState(() {
        _sites = sites.map((s) => Map<String, dynamic>.from(s as Map)).toList();
        _loadingSites = false;
      });

      if (_sites.length == 1) _selectSite(_sites.first['id'] as int);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingSites = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _selectSite(int siteId) async {
    setState(() {
      _siteId = siteId;
      _shelfId = null;
      _layerId = null;
      _shelves = [];
      _layers = [];
      _loadingShelves = true;
      _error = null;
    });

    try {
      final shelves = await _shelfService.getShelves(siteId: siteId);

      if (!mounted || _siteId != siteId) return;

      setState(() {
        _shelves = shelves
            .map((s) => Map<String, dynamic>.from(s as Map))
            .toList();
        _loadingShelves = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingShelves = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _selectShelf(int shelfId) async {
    setState(() {
      _shelfId = shelfId;
      _layerId = null;
      _layers = [];
      _loadingLayers = true;
      _error = null;
    });

    try {
      final layers = await _layerService.getShelfLayers(
        siteId: _siteId!,
        shelfId: shelfId,
      );

      if (!mounted || _shelfId != shelfId) return;

      setState(() {
        _layers = layers;
        _loadingLayers = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingLayers = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ------------------------------------------------------------
  // Save
  // ------------------------------------------------------------

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_siteId == null || _shelfId == null || _layerId == null) {
      setState(() => _error = 'Choose the site, shelf and layer.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final device = await _deviceService.registerCamera(
        siteId: _siteId!,
        serialNumber: _serial,
        name: _nameController.text,
        password: _passwordController.text,
        shelfId: _shelfId!,
        layerId: _layerId!,
      );

      // The password is never kept or shown after saving
      _passwordController.clear();
      _confirmController.clear();

      if (!mounted) return;
      Navigator.of(context).pop(device);
    } catch (e) {
      if (!mounted) return;

      // e.g. 409: serial already registered / layer already has a camera
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FarmTabTheme.white,
      appBar: AppBar(
        backgroundColor: FarmTabTheme.white,
        surfaceTintColor: FarmTabTheme.white,
        elevation: 0,
        foregroundColor: FarmTabTheme.textH,
        title: Text(
          'Register Device',
          style: FarmTabTheme.font(
            size: 17,
            weight: FontWeight.w700,
            color: FarmTabTheme.textH,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: FarmTabTheme.border),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                TextFormField(
                  controller: _serialController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.characters,
                  decoration: registerInputDecoration(
                    'Serial number',
                    hint: 'C-AABBCCDDEEFF',
                  ),
                  validator: (_) {
                    if (_kind != _SerialKind.camera) return null;
                    return _cameraSerial.hasMatch(_serial)
                        ? null
                        : 'C- followed by the 12 characters of the Wi-Fi MAC address';
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  'Cameras: C- and the Pi\'s Wi-Fi MAC address without colons. '
                  'Run show_serial.sh on the Pi to see it.',
                  style: _hintStyle,
                ),
                const SizedBox(height: 18),
                ..._buildForKind(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TextStyle get _hintStyle => FarmTabTheme.font(
    size: 11.5,
    weight: FontWeight.w400,
    color: FarmTabTheme.textM,
    height: 1.4,
  );

  List<Widget> _buildForKind() {
    switch (_kind) {
      case _SerialKind.empty:
        return const [];

      case _SerialKind.sensor:
        return [_notice('Sensor registration will be added later.')];

      case _SerialKind.other:
        return [
          _notice(
            'Sensor controllers are set in Add Shelf or Change Device.',
          ),
        ];

      case _SerialKind.camera:
        return _buildCameraForm();
    }
  }

  Widget _notice(String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FarmTabTheme.mist,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: FarmTabTheme.grove,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: FarmTabTheme.font(
                size: 13,
                weight: FontWeight.w500,
                color: FarmTabTheme.textB,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildCameraForm() {
    final taken = _takenLayers;

    return [
      TextFormField(
        controller: _nameController,
        enabled: !_saving,
        maxLength: 100,
        decoration: registerInputDecoration(
          'Name (optional)',
          hint: 'e.g. Camera level 1 left',
        ).copyWith(counterText: ''),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _passwordController,
        enabled: !_saving,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: registerInputDecoration('Password'),
        validator: (value) {
          final length = value?.length ?? 0;
          if (length < _passwordMin) {
            return 'At least $_passwordMin characters';
          }
          if (length > _passwordMax) {
            return 'At most $_passwordMax characters';
          }
          return null;
        },
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _confirmController,
        enabled: !_saving,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: registerInputDecoration('Confirm password'),
        validator: (value) => value == _passwordController.text
            ? null
            : 'The passwords do not match',
      ),
      const SizedBox(height: 6),
      Text(
        'Put the same password in the Pi\'s farmtab_device.conf. '
        'It is not shown again after saving.',
        style: _hintStyle,
      ),
      const SizedBox(height: 18),
      if (_loadingSites)
        const LinearProgressIndicator(color: FarmTabTheme.grove)
      else
        DropdownButtonFormField<int>(
          key: ValueKey('site-$_siteId-${_sites.length}'),
          initialValue: _siteId,
          isExpanded: true,
          decoration: registerInputDecoration('Site'),
          items: [
            for (final site in _sites)
              DropdownMenuItem(
                value: site['id'] as int,
                child: Text(site['name']?.toString() ?? 'Site ${site['id']}'),
              ),
          ],
          onChanged: _saving
              ? null
              : (value) {
                  if (value != null) _selectSite(value);
                },
        ),
      const SizedBox(height: 14),
      if (_loadingShelves)
        const LinearProgressIndicator(color: FarmTabTheme.grove)
      else
        DropdownButtonFormField<int>(
          key: ValueKey('shelf-$_siteId-$_shelfId-${_shelves.length}'),
          initialValue: _shelfId,
          isExpanded: true,
          decoration: registerInputDecoration('Shelf'),
          items: [
            for (final shelf in _shelves)
              DropdownMenuItem(
                value: shelf['id'] as int,
                child: Text(
                  shelf['name']?.toString() ?? 'Shelf ${shelf['id']}',
                ),
              ),
          ],
          onChanged: (_saving || _siteId == null)
              ? null
              : (value) {
                  if (value != null) _selectShelf(value);
                },
        ),
      const SizedBox(height: 14),
      if (_loadingLayers)
        const LinearProgressIndicator(color: FarmTabTheme.grove)
      else
        DropdownButtonFormField<int>(
          key: ValueKey('layer-$_shelfId-${_layers.length}'),
          initialValue: _layerId,
          isExpanded: true,
          decoration: registerInputDecoration('Layer'),
          items: [
            for (final layer in _layers)
              DropdownMenuItem(
                value: layer['layer_id'] as int,
                enabled: !taken.contains(layer['layer_id']),
                child: Text(
                  '${layer['display_name'] ?? 'Layer'} · ${layer['code']}'
                  '${taken.contains(layer['layer_id']) ? '  (has a camera)' : ''}',
                  style: TextStyle(
                    color: taken.contains(layer['layer_id'])
                        ? FarmTabTheme.textM
                        : FarmTabTheme.textH,
                  ),
                ),
              ),
          ],
          onChanged: (_saving || _shelfId == null)
              ? null
              : (value) => setState(() => _layerId = value),
        ),
      if (_shelfId != null && !_loadingLayers && _layers.isEmpty) ...[
        const SizedBox(height: 6),
        Text(
          'This shelf has no layers yet. Add one on its Growth Monitoring page.',
          style: _hintStyle,
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 14),
        Text(
          _error!,
          style: FarmTabTheme.font(
            size: 13,
            weight: FontWeight.w600,
            color: FarmTabTheme.alertRed,
          ),
        ),
      ],
      const SizedBox(height: 22),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _saving ? null : _submit,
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
                  'Register Camera',
                  style: FarmTabTheme.font(
                    size: 14,
                    weight: FontWeight.w700,
                    color: FarmTabTheme.white,
                  ),
                ),
        ),
      ),
    ];
  }
}
