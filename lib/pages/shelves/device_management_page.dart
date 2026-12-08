import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/shelf_service.dart';
import '../devices/devices_page.dart' show DevicesPage;

// ─────────────────────────────────────────────────────────────
// FARMTAB DESIGN TOKENS (same system used across the app)
// ─────────────────────────────────────────────────────────────
class FarmTabTheme {
  static const Color forest = Color(0xFF1B4332);
  static const Color grove = Color(0xFF2D6A4F);
  static const Color fern = Color(0xFF40916C);
  static const Color mint = Color(0xFF95D5B2);
  static const Color mist = Color(0xFFD8F3DC);
  static const Color white = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE8E8E8);
  static const Color textH = Color(0xFF111111);
  static const Color textB = Color(0xFF444444);
  static const Color textM = Color(0xFF888888);
  static const Color alertRed = Color(0xFFE63946);

  static TextStyle font({
    required double size,
    required FontWeight weight,
    required Color color,
    double? letterSpacing,
    double? height,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static BoxDecoration cardDecoration = BoxDecoration(
    color: white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: border, width: 1),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.05),
        blurRadius: 10,
        offset: const Offset(0, 2),
      ),
    ],
  );

  static ButtonStyle primaryButton = ElevatedButton.styleFrom(
    backgroundColor: grove,
    foregroundColor: white,
    elevation: 0,
    padding: const EdgeInsets.symmetric(vertical: 13),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );

  static ButtonStyle outlinedButton = OutlinedButton.styleFrom(
    foregroundColor: grove,
    side: const BorderSide(color: fern),
    padding: const EdgeInsets.symmetric(vertical: 13),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );

  static InputDecoration fieldDecoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: font(size: 13.5, weight: FontWeight.w500, color: textM),
      hintStyle: font(size: 13.5, weight: FontWeight.w400, color: textM),
      filled: true,
      fillColor: const Color(0xFFF7F7F7),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: fern, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: alertRed, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: alertRed, width: 1.5),
      ),
    );
  }
}

class DeviceManagementPage extends StatefulWidget {
  final Map<String, dynamic> shelf;
  final Map<String, dynamic> organisation;
  final bool embedded;

  const DeviceManagementPage({
    super.key,
    required this.shelf,
    required this.organisation,
    this.embedded = false,
  });

  @override
  State<DeviceManagementPage> createState() => _DeviceManagementPageState();
}

class _DeviceManagementPageState extends State<DeviceManagementPage> {
  final ShelfService _shelfService = ShelfService();

  bool get _isAdmin => widget.organisation['role'] == 'ADMIN';

  // The shelf's active sensor ({id, serial_number, name, last_seen_at}),
  // or null. Comes from the devices table via the shelf response.
  Map<String, dynamic>? get _sensor {
    final sensor = widget.shelf['sensor'];
    return sensor is Map ? Map<String, dynamic>.from(sensor) : null;
  }

  String get _sensorSerial {
    final serial = _sensor?['serial_number']?.toString().trim() ?? '';
    return serial.isEmpty ? 'No sensor assigned' : serial;
  }

  String? get _sensorName {
    final name = _sensor?['name']?.toString().trim() ?? '';
    return name.isEmpty ? null : name;
  }

  // Sensors are registered and reassigned on the Connected Devices page.
  // Replaces the old "Change Device" serial dialog.
  Future<void> _openDeviceManagement() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DevicesPage(
          organisation: widget.organisation,
          showBackButton: true,
        ),
      ),
    );

    if (!mounted) return;

    // The sensor may have been registered or moved: reload this shelf
    try {
      final shelf = await _shelfService.getShelf(
        siteId: widget.shelf['site_id'] as int,
        shelfId: widget.shelf['id'] as int,
      );

      if (!mounted) return;

      setState(() {
        // Update the same shelf map used by ShelfDetailPage.
        widget.shelf['sensor'] = shelf['sensor'];
        widget.shelf['device_serial_number'] = shelf['device_serial_number'];
      });
    } catch (_) {
      // Keep showing what we had; the next visit reloads it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildContent();

    if (widget.embedded) {
      return Container(color: FarmTabTheme.white, child: content);
    }

    return Scaffold(
      backgroundColor: FarmTabTheme.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 3,
        shadowColor: FarmTabTheme.fern.withOpacity(0.35),
        centerTitle: false,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
        ),
        iconTheme: const IconThemeData(color: FarmTabTheme.white),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [FarmTabTheme.fern, Color(0xFF52B788)],
            ),
          ),
        ),
        title: Text(
          'Device Management',
          style: FarmTabTheme.font(
            size: 17,
            weight: FontWeight.w700,
            color: FarmTabTheme.white,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body: content,
    );
  }

  Widget _buildContent() {
    final shelfName = widget.shelf['name']?.toString() ?? 'Shelf';
    final cropType = widget.shelf['crop_type']?.toString() ?? 'Unknown';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildConnectedDeviceCard(),
          const SizedBox(height: 18),
          _buildShelfInformation(shelfName: shelfName, cropType: cropType),
          const SizedBox(height: 24),
          if (_isAdmin) _buildAdminActions(),
        ],
      ),
    );
  }

  Widget _buildConnectedDeviceCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: FarmTabTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: FarmTabTheme.mist,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.devices_rounded,
                  size: 22,
                  color: FarmTabTheme.grove,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Connected Device',
                  style: FarmTabTheme.font(
                    size: 16,
                    weight: FontWeight.w700,
                    color: FarmTabTheme.textH,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F7F7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Sensor Serial Number',
                  textAlign: TextAlign.center,
                  style: FarmTabTheme.font(
                    size: 12,
                    weight: FontWeight.w500,
                    color: FarmTabTheme.textM,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _sensorSerial,
                  textAlign: TextAlign.center,
                  style: FarmTabTheme.font(
                    size: 19,
                    weight: FontWeight.w700,
                    color: _sensor == null
                        ? FarmTabTheme.textM
                        : FarmTabTheme.textH,
                  ),
                ),
                if (_sensorName != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _sensorName!,
                    textAlign: TextAlign.center,
                    style: FarmTabTheme.font(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: FarmTabTheme.textM,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShelfInformation({
    required String shelfName,
    required String cropType,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: FarmTabTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Shelf Information',
            style: FarmTabTheme.font(
              size: 15.5,
              weight: FontWeight.w700,
              color: FarmTabTheme.textH,
            ),
          ),

          const SizedBox(height: 16),

          _buildInfoRow(
            icon: Icons.view_module_rounded,
            label: 'Shelf',
            value: shelfName,
          ),

          const SizedBox(height: 4),
          const Divider(color: FarmTabTheme.border, height: 20),

          _buildInfoRow(
            icon: Icons.eco_rounded,
            label: 'Crop',
            value: cropType,
          ),
        ],
      ),
    );
  }

  Widget _buildAdminActions() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: FarmTabTheme.mist.withOpacity(0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: FarmTabTheme.mint.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Device Management',
            style: FarmTabTheme.font(
              size: 15.5,
              weight: FontWeight.w700,
              color: FarmTabTheme.textH,
            ),
          ),

          const SizedBox(height: 6),

          Text(
            'Sensors are registered and moved between shelves on the Connected Devices page.',
            style: FarmTabTheme.font(
              size: 13,
              weight: FontWeight.w400,
              color: FarmTabTheme.textB,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 14),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openDeviceManagement,
              icon: const Icon(Icons.devices_other_rounded, size: 18),
              label: Text(
                'Manage Devices',
                style: FarmTabTheme.font(
                  size: 14,
                  weight: FontWeight.w600,
                  color: FarmTabTheme.grove,
                ),
              ),
              style: FarmTabTheme.outlinedButton,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F7F7),
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: FarmTabTheme.textM),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 60,
          child: Text(
            label,
            style: FarmTabTheme.font(
              size: 13,
              weight: FontWeight.w500,
              color: FarmTabTheme.textM,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: FarmTabTheme.font(
              size: 14,
              weight: FontWeight.w600,
              color: FarmTabTheme.textH,
            ),
          ),
        ),
      ],
    );
  }
}
