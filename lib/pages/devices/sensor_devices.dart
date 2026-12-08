import 'package:flutter/material.dart';

import '../../services/device_service.dart';
import '../../services/shelf_service.dart';
import '../../services/site_service.dart';
import 'camera_devices.dart'
    show cameraLastSeen, registerButtonStyle, registerInputDecoration;
import 'device_status.dart';
import 'devices_page.dart' show FarmTabTheme;

// ─────────────────────────────────────────────────────────────
// SENSORS on the Devices page (serial "S-" + MAC, one per shelf)
// - SensorCard: name, serial, site / shelf (or Unassigned), last seen
// - showReassignSensorDialog: move a sensor to another shelf (Admin)
// - showSensorPasswordDialog: set or change its password (Admin)
// ─────────────────────────────────────────────────────────────

// The sensor's name, or "Sensor" if it has none
String sensorTitle(Map<String, dynamic> sensor) {
  final name = sensor['name']?.toString().trim() ?? '';
  return name.isEmpty ? 'Sensor' : name;
}

// Shelf id of the sensor, or null when it is unassigned
int? sensorShelfId(Map<String, dynamic> sensor) =>
    (sensor['shelf'] as Map?)?['id'] as int?;

String _nameOf(Map? item, String fallback) {
  final name = item?['name']?.toString().trim() ?? '';
  return name.isEmpty ? fallback : name;
}

class SensorCard extends StatelessWidget {
  final Map<String, dynamic> sensor;

  // Whether its shelf is receiving readings right now
  final DeviceStatus status;

  final VoidCallback? onTap;

  // Null for Staff: they can only view
  final VoidCallback? onReassign;

  const SensorCard({
    super.key,
    required this.sensor,
    required this.status,
    this.onTap,
    this.onReassign,
  });

  @override
  Widget build(BuildContext context) {
    final site = sensor['site'] as Map?;
    final shelf = sensor['shelf'] as Map?;
    final unassigned = shelf == null;
    final isActive = sensor['is_active'] != false;

    final serial = sensor['serial_number']?.toString() ?? '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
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
                    gradient: const LinearGradient(
                      colors: [FarmTabTheme.fern, FarmTabTheme.grove],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: FarmTabTheme.fern.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.sensors_rounded,
                    size: 20,
                    color: FarmTabTheme.white,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sensorTitle(sensor),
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
                  _pill('Inactive')
                else if (unassigned)
                  _pill('Unassigned')
                else
                  DeviceStatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(color: FarmTabTheme.border, height: 1),
            const SizedBox(height: 14),
            if (unassigned)
              _chip(Icons.link_off_rounded, 'Unassigned (no shelf)')
            else
              Row(
                children: [
                  Expanded(
                    child: _chip(
                      Icons.location_city_rounded,
                      _nameOf(site, 'No site'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _chip(
                      Icons.view_module_rounded,
                      _nameOf(shelf, 'Shelf ${shelf['id']}'),
                    ),
                  ),
                ],
              ),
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
                    cameraLastSeen(sensor['last_seen_at']),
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
      ),
    );
  }

  Widget _pill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: FarmTabTheme.font(
          size: 11.5,
          weight: FontWeight.w600,
          color: FarmTabTheme.textM,
        ),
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
// REASSIGN (Admin only): pick a site of the organisation, then a shelf.
// Returns the server's answer ({message, resolved_alerts, device}) when
// the sensor was moved, or null.
// ─────────────────────────────────────────────────────────────

Future<Map<String, dynamic>?> showReassignSensorDialog(
  BuildContext context, {
  required Map<String, dynamic> sensor,
  required Map<String, dynamic> organisation,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _ReassignSensorDialog(sensor: sensor, organisation: organisation),
  );
}

class _ReassignSensorDialog extends StatefulWidget {
  final Map<String, dynamic> sensor;
  final Map<String, dynamic> organisation;

  const _ReassignSensorDialog({
    required this.sensor,
    required this.organisation,
  });

  @override
  State<_ReassignSensorDialog> createState() => _ReassignSensorDialogState();
}

class _ReassignSensorDialogState extends State<_ReassignSensorDialog> {
  final DeviceService _deviceService = DeviceService();
  final SiteService _siteService = SiteService();
  final ShelfService _shelfService = ShelfService();

  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _shelves = [];
  int? _siteId;
  int? _shelfId;

  bool _loadingSites = true;
  bool _loadingShelves = false;
  bool _saving = false;
  String? _error;

  int? get _currentShelfId => sensorShelfId(widget.sensor);

  // Another active sensor is already on this shelf
  bool _taken(Map<String, dynamic> shelf) {
    final other = shelf['sensor'] as Map?;
    return other != null && other['id'] != widget.sensor['id'];
  }

  @override
  void initState() {
    super.initState();
    _loadSites();
  }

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

      final currentSite = (widget.sensor['site'] as Map?)?['id'] as int?;

      if (currentSite != null && _sites.any((s) => s['id'] == currentSite)) {
        _selectSite(currentSite);
      } else if (_sites.length == 1) {
        _selectSite(_sites.first['id'] as int);
      }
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
      _shelves = [];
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

  Future<void> _submit() async {
    if (_siteId == null || _shelfId == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final result = await _deviceService.reassignSensor(
        siteId: _siteId!,
        deviceId: widget.sensor['id'] as int,
        shelfId: _shelfId!,
      );

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;

      // e.g. 409: the shelf already has an active sensor
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final serial = widget.sensor['serial_number']?.toString() ?? '';

    return AlertDialog(
      backgroundColor: FarmTabTheme.white,
      surfaceTintColor: FarmTabTheme.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Reassign sensor',
        style: FarmTabTheme.font(
          size: 17,
          weight: FontWeight.w700,
          color: FarmTabTheme.textH,
        ),
      ),
      content: SizedBox(
        width: 380,
        child: _loadingSites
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
                    '${sensorTitle(widget.sensor)} · $serial',
                    style: FarmTabTheme.font(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: FarmTabTheme.textM,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    key: ValueKey('site-$_siteId-${_sites.length}'),
                    initialValue: _siteId,
                    isExpanded: true,
                    decoration: registerInputDecoration('Site'),
                    items: [
                      for (final site in _sites)
                        DropdownMenuItem(
                          value: site['id'] as int,
                          child: Text(_nameOf(site, 'Site ${site['id']}')),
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
                      key: ValueKey('shelf-$_siteId-${_shelves.length}'),
                      initialValue: _shelfId,
                      isExpanded: true,
                      decoration: registerInputDecoration('New shelf'),
                      items: [
                        for (final shelf in _shelves)
                          DropdownMenuItem(
                            value: shelf['id'] as int,
                            enabled:
                                shelf['id'] != _currentShelfId &&
                                !_taken(shelf),
                            child: Text(
                              '${_nameOf(shelf, 'Shelf ${shelf['id']}')}'
                              '${shelf['id'] == _currentShelfId
                                  ? '  (current)'
                                  : _taken(shelf)
                                  ? '  (has a sensor)'
                                  : ''}',
                              style: TextStyle(
                                color:
                                    shelf['id'] == _currentShelfId ||
                                        _taken(shelf)
                                    ? FarmTabTheme.textM
                                    : FarmTabTheme.textH,
                              ),
                            ),
                          ),
                      ],
                      onChanged: (_saving || _siteId == null)
                          ? null
                          : (value) => setState(() => _shelfId = value),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    'Readings go to the new shelf from the next one. Open '
                    'alerts on the shelf it leaves are resolved.',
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
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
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
          onPressed: (_saving || _shelfId == null) ? null : _submit,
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
                  'Move sensor',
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

// ─────────────────────────────────────────────────────────────
// SET PASSWORD (Admin only). Same for "set" and "change": the app never
// knows or shows whether the sensor already has a password.
// Same rules and messages as the Register Device form.
// Returns true when the password was saved.
// ─────────────────────────────────────────────────────────────

const int _passwordMin = 8;
const int _passwordMax = 128;

Future<bool> showSensorPasswordDialog(
  BuildContext context, {
  required Map<String, dynamic> sensor,
  required Map<String, dynamic> organisation,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _SensorPasswordDialog(sensor: sensor, organisation: organisation),
  );

  return saved == true;
}

class _SensorPasswordDialog extends StatefulWidget {
  final Map<String, dynamic> sensor;
  final Map<String, dynamic> organisation;

  const _SensorPasswordDialog({
    required this.sensor,
    required this.organisation,
  });

  @override
  State<_SensorPasswordDialog> createState() => _SensorPasswordDialogState();
}

class _SensorPasswordDialogState extends State<_SensorPasswordDialog> {
  final DeviceService _deviceService = DeviceService();

  final _formKey = GlobalKey<FormState>();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await _deviceService.setSensorPassword(
        organisationId: widget.organisation['id'] as int,
        deviceId: widget.sensor['id'] as int,
        password: _passwordController.text,
      );

      // The password is never kept or shown after saving
      _passwordController.clear();
      _confirmController.clear();

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final serial = widget.sensor['serial_number']?.toString() ?? '';

    return AlertDialog(
      backgroundColor: FarmTabTheme.white,
      surfaceTintColor: FarmTabTheme.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Set password',
        style: FarmTabTheme.font(
          size: 17,
          weight: FontWeight.w700,
          color: FarmTabTheme.textH,
        ),
      ),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${sensorTitle(widget.sensor)} · $serial',
                style: FarmTabTheme.font(
                  size: 12.5,
                  weight: FontWeight.w500,
                  color: FarmTabTheme.textM,
                ),
              ),
              const SizedBox(height: 16),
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
              const SizedBox(height: 10),
              Text(
                'This replaces any password the sensor has. Keep it for the '
                'sensor box\'s settings. It is not shown again after saving.',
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
                  'Save password',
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
