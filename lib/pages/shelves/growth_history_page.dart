import 'package:flutter/material.dart';

import '../../services/layer_service.dart';
import 'growth_style.dart';
import 'layer_detail_page.dart';

// ─────────────────────────────────────────────────────────────
// GROWTH HISTORY
// The past growing cycles of every layer of this shelf (harvested,
// and aborted ones that have data), newest first. Tapping a cycle
// opens it on the Layer Detail page, view only.
// ─────────────────────────────────────────────────────────────

class GrowthHistoryPage extends StatefulWidget {
  final Map<String, dynamic> shelf;
  final Map<String, dynamic> organisation;
  final bool embedded;

  const GrowthHistoryPage({
    super.key,
    required this.shelf,
    required this.organisation,
    this.embedded = true,
  });

  @override
  State<GrowthHistoryPage> createState() => _GrowthHistoryPageState();
}

class _GrowthHistoryPageState extends State<GrowthHistoryPage> {
  final LayerService _layerService = LayerService();

  List<Map<String, dynamic>> _layers = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      if (_layers.isEmpty) _isLoading = true;
    });

    try {
      final layers = await _layerService.getCycleHistory(
        siteId: widget.shelf['site_id'],
        shelfId: widget.shelf['id'],
      );

      if (!mounted) return;

      setState(() {
        _layers = layers;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<Map<String, dynamic>> _cyclesOf(Map<String, dynamic> layer) {
    final list = (layer['past_cycles'] as List?) ?? const [];
    return list.map((c) => Map<String, dynamic>.from(c as Map)).toList();
  }

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  // "2026-11-05" -> "5 Nov 2026"
  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '--';
    return '${date.day} ${_months[date.month - 1]} ${date.year}';
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final content = Container(
      color: Colors.white,
      child: RefreshIndicator(
        color: GrowthColors.accent,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
          children: [
            _buildHeader(),
            const SizedBox(height: 16),
            if (_isLoading)
              _buildLoading()
            else if (_error != null && _layers.isEmpty)
              _buildError()
            else if (_layers.isEmpty)
              _buildMessage(
                Icons.layers_clear_outlined,
                'No layers on this shelf yet.',
              )
            else
              for (final layer in _layers) ...[
                _buildLayerSection(layer),
                const SizedBox(height: 22),
              ],
          ],
        ),
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: GrowthColors.page,
      appBar: AppBar(title: const Text('Growth History')),
      body: content,
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Past growing cycles of each layer. Tap a cycle to see its photos and growth.',
            style: GrowthStyle.text(
              size: 12.5,
              weight: FontWeight.w400,
              color: GrowthColors.muted,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: Colors.white,
          shape: const CircleBorder(side: BorderSide(color: GrowthColors.line)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _load,
            child: const SizedBox(
              width: 42,
              height: 42,
              child: Icon(
                Icons.refresh_rounded,
                size: 20,
                color: GrowthColors.accentStrong,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ONE LAYER AND ITS PAST CYCLES
  // ============================================================

  Widget _buildLayerSection(Map<String, dynamic> layer) {
    final name = layer['display_name']?.toString() ?? 'Layer';
    final code = layer['code']?.toString() ?? '';
    final cycles = _cyclesOf(layer);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GrowthStyle.iconChip(
              Icons.eco_rounded,
              GrowthColors.accentStrong,
              GrowthColors.accentSoft,
              size: 34,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: GrowthStyle.text(
                      size: 16,
                      weight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Text(
                    'Camera $code  ·  '
                    '${cycles.length} past ${cycles.length == 1 ? 'cycle' : 'cycles'}',
                    style: GrowthStyle.text(
                      size: 12,
                      weight: FontWeight.w500,
                      color: GrowthColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (cycles.isEmpty)
          _buildMessage(Icons.history_toggle_off_rounded, 'No past cycles yet')
        else
          for (final cycle in cycles) ...[
            _buildCycleRow(layer, cycle),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildCycleRow(
    Map<String, dynamic> layer,
    Map<String, dynamic> cycle,
  ) {
    final isAborted = cycle['status']?.toString() == 'ABORTED';
    final days = cycle['days'];
    final plants = cycle['plant_count'];
    final photoDays = cycle['photo_days'] ?? 0;

    final endText = isAborted
        ? 'Aborted ${_date(cycle['ended_date'])}'
        : 'Ready ${_date(cycle['harvest_date'])}';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openCycle(layer, cycle),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: GrowthStyle.card(radius: 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Cycle ${cycle['cycle_number'] ?? '--'}',
                          style: GrowthStyle.text(
                            size: 15,
                            weight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 10),
                        isAborted
                            ? GrowthStyle.pill(
                                'Aborted',
                                GrowthColors.red,
                                GrowthColors.redSoft,
                              )
                            : GrowthStyle.pill(
                                'Harvested',
                                GrowthColors.amber,
                                GrowthColors.amberSoft,
                              ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _infoLine(
                      Icons.event_rounded,
                      'Transplanted ${_date(cycle['transplant_date'])}'
                      '  →  $endText',
                    ),
                    const SizedBox(height: 5),
                    _infoLine(
                      Icons.spa_rounded,
                      '${days ?? '--'} days  ·  ${plants ?? '--'} plants'
                      '  ·  ${photoDays == 0 ? 'No images' : '$photoDays photo days'}',
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: GrowthColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoLine(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 15, color: GrowthColors.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GrowthStyle.text(
              size: 12.5,
              weight: FontWeight.w500,
              color: GrowthColors.body,
            ),
          ),
        ),
      ],
    );
  }

  void _openCycle(Map<String, dynamic> layer, Map<String, dynamic> cycle) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LayerDetailPage(
          shelf: widget.shelf,
          layer: layer,
          cycleId: cycle['id'] as int,
          readOnly: true,
          // Only the mask editor may change a past cycle (admins)
          canEditMasks: widget.organisation['role'] == 'ADMIN',
        ),
      ),
    );
  }

  // ============================================================
  // STATES
  // ============================================================

  Widget _buildMessage(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: GrowthColors.page,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GrowthColors.line),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: GrowthColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GrowthStyle.text(
                size: 13,
                weight: FontWeight.w500,
                color: GrowthColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoading() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 60),
      child: Center(
        child: CircularProgressIndicator(color: GrowthColors.accent),
      ),
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 34,
            color: GrowthColors.red,
          ),
          const SizedBox(height: 10),
          Text(
            _error ?? 'Unable to load growth history.',
            textAlign: TextAlign.center,
            style: GrowthStyle.text(
              size: 13.5,
              weight: FontWeight.w400,
              color: GrowthColors.body,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _load,
            style: GrowthStyle.outlinedButton,
            child: Text(
              'Retry',
              style: GrowthStyle.text(
                size: 13,
                weight: FontWeight.w700,
                color: GrowthColors.accentStrong,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
