import 'package:flutter/material.dart';

import '../../services/layer_service.dart';
import '../../services/twin_mock_service.dart';
import 'growth_style.dart';
import 'twin_growth_chart.dart';

/// Digital Twin prototype: forecast and what-if simulation per layer.
///
/// The layer list is real (from LayerService); all growth data and the
/// simulation are MOCK data from TwinMockService.
class DigitalTwinPage extends StatefulWidget {
  final Map<String, dynamic> shelf;
  final Map<String, dynamic> organisation;
  final bool embedded;

  const DigitalTwinPage({
    super.key,
    required this.shelf,
    required this.organisation,
    this.embedded = false,
  });

  @override
  State<DigitalTwinPage> createState() => _DigitalTwinPageState();
}

/// Selected slider range, stored as step indexes to avoid rounding errors.
class _IdxRange {
  final int lo;
  final int hi;

  const _IdxRange(this.lo, this.hi);

  @override
  bool operator ==(Object other) =>
      other is _IdxRange && other.lo == lo && other.hi == hi;

  @override
  int get hashCode => Object.hash(lo, hi);
}

class _DigitalTwinPageState extends State<DigitalTwinPage> {
  final LayerService _layerService = LayerService();

  List<Map<String, dynamic>> _layers = [];
  bool _isLoading = true;
  String? _error;

  int _selectedLayer = 0;
  TwinLayerState? _state;

  int _tab = 0; // 0 = Forecast, 1 = What-if

  final Map<TwinFactorId, _IdxRange> _ranges = {};
  final Set<TwinFactorId> _changed = {};

  TwinSimResult? _result;
  String? _resultSignature;
  bool _isRunning = false;

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _loadLayers();
  }

  Future<void> _loadLayers() async {
    setState(() {
      _error = null;
      if (_layers.isEmpty) _isLoading = true;
    });

    try {
      final layers = await _layerService.getShelfLayers(
        siteId: widget.shelf['site_id'],
        shelfId: widget.shelf['id'],
      );

      if (!mounted) return;

      setState(() {
        _layers = layers;
        _isLoading = false;
        if (_selectedLayer >= _layers.length) _selectedLayer = 0;
      });
      if (_layers.isNotEmpty) _selectLayer(_selectedLayer);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _selectLayer(int index) {
    final layer = _layers[index];
    final rawId = layer['id'];
    final id = rawId is int ? rawId : int.tryParse('$rawId') ?? index;

    setState(() {
      _selectedLayer = index;
      _state = TwinMockService.mockLayer(
        layerId: id,
        layerName: layer['display_name']?.toString() ?? 'Layer',
      );
      _resetAllRanges();
    });
  }

  // ── Slider state ────────────────────────────────────────────

  _IdxRange _defaultRange(TwinFactor f) {
    final i = f.indexOf(_state!.current[f.id]!);
    return _IdxRange((i - 1).clamp(0, f.steps), (i + 1).clamp(0, f.steps));
  }

  void _resetAllRanges() {
    _changed.clear();
    for (final f in TwinMockService.factors) {
      _ranges[f.id] = _defaultRange(f);
    }
    _result = null;
    _resultSignature = null;
  }

  void _resetRange(TwinFactor f) {
    setState(() {
      _ranges[f.id] = _defaultRange(f);
      _changed.remove(f.id);
    });
  }

  /// Linked handles: if the drag makes the range wider than the max
  /// width, the other handle moves along.
  void _onRangeChanged(TwinFactor f, RangeValues v) {
    final old = _ranges[f.id]!;
    int lo = v.start.round();
    int hi = v.end.round();
    final maxW = f.maxWidthSteps;

    if (hi - lo > maxW) {
      final startMoved = lo != old.lo;
      if (startMoved) {
        hi = lo + maxW;
      } else {
        lo = hi - maxW;
      }
    }

    final next = _IdxRange(lo, hi);
    if (next == old && _changed.contains(f.id)) return;

    setState(() {
      _ranges[f.id] = next;
      _changed.add(f.id);
    });
  }

  TwinRange _valueRange(TwinFactor f) {
    final r = _ranges[f.id]!;
    return TwinRange(f.valueAt(r.lo), f.valueAt(r.hi));
  }

  String _signature() {
    final ids = _changed.toList()..sort((a, b) => a.index - b.index);
    return ids
        .map((id) => '${id.name}:${_ranges[id]!.lo}-${_ranges[id]!.hi}')
        .join('|');
  }

  Future<void> _runSimulation() async {
    final state = _state;
    if (state == null || _changed.isEmpty) return;

    setState(() => _isRunning = true);

    // A short pause so the result does not just "pop" during the demo.
    await Future.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;

    final ranges = <TwinFactorId, TwinRange>{
      for (final id in _changed)
        id: _valueRange(TwinMockService.factor(id)),
    };

    setState(() {
      _result = TwinMockService.simulate(state, ranges);
      _resultSignature = _signature();
      _isRunning = false;
    });
  }

  // ── Formatting helpers ──────────────────────────────────────

  String _date(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  String _dayDate(int day) => _date(_state!.dateOfDay(day));

  String _x(double v) => '${v.toStringAsFixed(1)}×';

  String _perDay(double v) => '+${v.toStringAsFixed(2)}× / day';

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final content = Container(
      color: Colors.white,
      child: RefreshIndicator(
        color: GrowthColors.accent,
        onRefresh: _loadLayers,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildBanner(),
                  const SizedBox(height: 14),
                  _buildHeader(),
                  const SizedBox(height: 14),
                  if (_isLoading)
                    _buildMessage(
                      icon: Icons.hourglass_empty_rounded,
                      text: 'Loading layers…',
                      loading: true,
                    )
                  else if (_error != null && _layers.isEmpty)
                    _buildMessage(
                      icon: Icons.error_outline_rounded,
                      text: _error!,
                      retry: true,
                    )
                  else if (_layers.isEmpty || _state == null)
                    _buildMessage(
                      icon: Icons.layers_clear_rounded,
                      text: 'This shelf has no layers yet.',
                    )
                  else ...[
                    _buildLayerChips(),
                    const SizedBox(height: 14),
                    _buildTabSwitch(),
                    const SizedBox(height: 16),
                    if (_tab == 0) _buildForecastTab() else _buildWhatIfTab(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: GrowthColors.page,
      appBar: AppBar(title: const Text('Digital Twin')),
      body: content,
    );
  }

  Widget _buildBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: GrowthColors.amberSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GrowthColors.amber.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: Color(0xFFB86A1E),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Prototype: illustrative data',
              style: GrowthStyle.text(
                size: 12.5,
                weight: FontWeight.w700,
                color: const Color(0xFFB86A1E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        GrowthStyle.iconChip(
          Icons.science_rounded,
          GrowthColors.accentStrong,
          GrowthColors.accentSoft,
          size: 40,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Digital Twin',
                style: GrowthStyle.text(size: 18, weight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                'Growth forecast and what-if simulation per layer',
                style: GrowthStyle.text(
                  size: 12.5,
                  weight: FontWeight.w400,
                  color: GrowthColors.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String text,
    bool loading = false,
    bool retry = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: GrowthStyle.card(),
      child: Column(
        children: [
          if (loading)
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: GrowthColors.accent,
              ),
            )
          else
            Icon(icon, size: 34, color: GrowthColors.muted),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: GrowthStyle.text(size: 13.5, color: GrowthColors.body),
          ),
          if (retry) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              style: GrowthStyle.outlinedButton,
              onPressed: _loadLayers,
              child: const Text('Try again'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLayerChips() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _layers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final selected = i == _selectedLayer;
          final name = _layers[i]['display_name']?.toString() ?? 'Layer';
          return ChoiceChip(
            label: Text(name),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) {
              if (!selected) _selectLayer(i);
            },
            labelStyle: GrowthStyle.text(
              size: 12.5,
              weight: FontWeight.w700,
              color: selected ? Colors.white : GrowthColors.body,
            ),
            selectedColor: GrowthColors.accent,
            backgroundColor: Colors.white,
            side: BorderSide(
              color: selected ? GrowthColors.accent : GrowthColors.line,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTabSwitch() {
    Widget tab(String label, int index) {
      final selected = _tab == index;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tab = index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? GrowthColors.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              label,
              style: GrowthStyle.text(
                size: 13,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : GrowthColors.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4F1),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(children: [tab('Forecast', 0), tab('What-if', 1)]),
    );
  }

  // ── Forecast tab ────────────────────────────────────────────

  Widget _buildForecastTab() {
    final state = _state!;
    final f = state.forecast;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildChartCard(
          title: 'Growth forecast · ${state.layerName}',
          subtitle: 'Measured up to today (day ${state.today}), '
              'forecast to harvest',
          chart: TwinGrowthChart(state: state),
          showWhatIf: false,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: GrowthStyle.card(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GrowthStyle.iconChip(
                    Icons.event_available_rounded,
                    GrowthColors.accentStrong,
                    GrowthColors.accentSoft,
                    size: 34,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Estimated harvest',
                    style: GrowthStyle.text(size: 15, weight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat(
                    'Harvest day',
                    'Day ${f.harvestDayRounded}',
                    _dayDate(f.harvestDayRounded),
                  ),
                  _stat('Canopy at harvest', _x(f.harvestCanopy), '× start'),
                  _stat(
                    'Avg growth',
                    '+${f.growthPerDay.toStringAsFixed(2)}×',
                    'per day',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stat(String label, String value, String sub) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GrowthStyle.text(
              size: 11.5,
              weight: FontWeight.w500,
              color: GrowthColors.muted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GrowthStyle.text(size: 18, weight: FontWeight.w800),
          ),
          Text(
            sub,
            style: GrowthStyle.text(
              size: 11.5,
              weight: FontWeight.w500,
              color: GrowthColors.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard({
    required String title,
    required String subtitle,
    required Widget chart,
    required bool showWhatIf,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 18, 14),
      decoration: GrowthStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GrowthStyle.text(size: 15, weight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GrowthStyle.text(
                    size: 12,
                    weight: FontWeight.w400,
                    color: GrowthColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(height: 250, child: chart),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: TwinChartLegend(showWhatIf: showWhatIf),
          ),
        ],
      ),
    );
  }

  // ── What-if tab ─────────────────────────────────────────────

  Widget _buildWhatIfTab() {
    final factors = TwinMockService.factors;
    final result = _result;
    final stale = result != null && _resultSignature != _signature();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Set a range for one or more factors',
                style: GrowthStyle.text(size: 14, weight: FontWeight.w700),
              ),
            ),
            TextButton(
              onPressed: _changed.isEmpty
                  ? null
                  : () => setState(_resetAllRanges),
              child: Text(
                'Reset all',
                style: GrowthStyle.text(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: _changed.isEmpty
                      ? GrowthColors.muted
                      : GrowthColors.accentStrong,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 680;
            if (!twoColumns) {
              return Column(
                children: [
                  for (final f in factors) ...[
                    _buildSliderCard(f),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            }
            return Column(
              children: [
                for (int i = 0; i < factors.length; i += 2) ...[
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _buildSliderCard(factors[i])),
                        const SizedBox(width: 10),
                        Expanded(
                          child: i + 1 < factors.length
                              ? _buildSliderCard(factors[i + 1])
                              : const SizedBox(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        ElevatedButton.icon(
          style: GrowthStyle.primaryButton,
          onPressed: _changed.isEmpty || _isRunning ? null : _runSimulation,
          icon: _isRunning
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.play_arrow_rounded, size: 20),
          label: Text(
            _isRunning ? 'Running…' : 'Run simulation',
            style: GrowthStyle.text(
              size: 14,
              weight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        if (_changed.isEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Move a slider to choose a what-if range.',
            textAlign: TextAlign.center,
            style: GrowthStyle.text(
              size: 12,
              weight: FontWeight.w400,
              color: GrowthColors.muted,
            ),
          ),
        ],
        if (result != null) ...[
          const SizedBox(height: 18),
          if (stale) ...[
            _note(
              'Ranges changed: run again to update the result.',
              GrowthColors.blue,
              GrowthColors.blueSoft,
              Icons.refresh_rounded,
            ),
            const SizedBox(height: 10),
          ],
          _buildResult(result),
        ],
      ],
    );
  }

  Widget _buildSliderCard(TwinFactor f) {
    final changed = _changed.contains(f.id);
    final range = _ranges[f.id]!;
    final lo = f.valueAt(range.lo);
    final hi = f.valueAt(range.hi);
    final current = _state!.current[f.id]!;

    final outsideFarm = changed && (lo < f.farmLow || hi > f.farmHigh);
    final outsideRec = changed && (lo < f.recLow || hi > f.recHigh);

    final Color tone;
    if (!changed) {
      tone = const Color(0xFFB4BEB8);
    } else if (outsideFarm) {
      tone = GrowthColors.amber;
    } else {
      tone = GrowthColors.accent;
    }

    final valueText = !changed
        ? 'current: ${f.formatWithUnit(current)}'
        : lo == hi
        ? f.formatWithUnit(lo)
        : '${f.format(lo)} – ${f.formatWithUnit(hi)}';

    final title = f.unit.isEmpty ? f.label : '${f.label} (${f.unit})';

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: GrowthStyle.card(
        radius: 16,
        color: outsideFarm ? const Color(0xFFFFFBF5) : Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GrowthStyle.text(size: 13.5, weight: FontWeight.w700),
                ),
              ),
              if (changed)
                GrowthStyle.pill(
                  'changed',
                  outsideFarm
                      ? const Color(0xFFB86A1E)
                      : GrowthColors.accentStrong,
                  outsideFarm ? GrowthColors.amberSoft : GrowthColors.accentSoft,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  valueText,
                  style: GrowthStyle.text(
                    size: 15,
                    weight: FontWeight.w800,
                    color: changed ? GrowthColors.ink : GrowthColors.muted,
                  ),
                ),
              ),
              Text(
                'step ${f.format(f.step)} · max ${f.format(f.maxWidth)}',
                style: GrowthStyle.text(
                  size: 11,
                  weight: FontWeight.w500,
                  color: GrowthColors.muted,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: tone,
              inactiveTrackColor: GrowthColors.line,
              thumbColor: tone,
              overlayColor: tone.withValues(alpha: 0.12),
              valueIndicatorColor: GrowthColors.ink,
              trackHeight: 4,
              showValueIndicator: ShowValueIndicator.onlyForDiscrete,
              valueIndicatorTextStyle: GrowthStyle.text(
                size: 11.5,
                weight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            child: RangeSlider(
              min: 0,
              max: f.steps.toDouble(),
              divisions: f.steps,
              values: RangeValues(range.lo.toDouble(), range.hi.toDouble()),
              labels: RangeLabels(f.format(lo), f.format(hi)),
              onChanged: (v) => _onRangeChanged(f, v),
            ),
          ),
          Row(
            children: [
              Text(
                f.format(f.min),
                style: GrowthStyle.text(
                  size: 10.5,
                  weight: FontWeight.w500,
                  color: GrowthColors.muted,
                ),
              ),
              const Spacer(),
              if (changed)
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _resetRange(f),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      'Reset',
                      style: GrowthStyle.text(
                        size: 12,
                        weight: FontWeight.w700,
                        color: GrowthColors.accentStrong,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              Text(
                f.format(f.max),
                style: GrowthStyle.text(
                  size: 10.5,
                  weight: FontWeight.w500,
                  color: GrowthColors.muted,
                ),
              ),
            ],
          ),
          if (outsideRec) ...[
            const SizedBox(height: 8),
            _note(
              'Outside the recommended range for lettuce: '
              'slower growth expected',
              GrowthColors.red,
              GrowthColors.redSoft,
              Icons.trending_down_rounded,
            ),
          ],
          if (outsideFarm) ...[
            const SizedBox(height: 8),
            _note(
              'Outside farm data: estimate only',
              const Color(0xFFB86A1E),
              GrowthColors.amberSoft,
              Icons.warning_amber_rounded,
            ),
          ],
        ],
      ),
    );
  }

  Widget _note(String text, Color color, Color background, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: GrowthStyle.text(
                size: 11.5,
                weight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Result ──────────────────────────────────────────────────

  Widget _buildResult(TwinSimResult r) {
    final state = _state!;
    final cur = r.current;
    final a = r.harvestDayLow;
    final b = r.harvestDayHigh;

    final whatIfDay = a == b ? 'Day $a' : 'Day $a to $b';
    final whatIfDate = a == b
        ? _dayDate(a)
        : '${_dayDate(a)} to ${_dayDate(b)}';

    String range(double lo, double hi, String Function(double) fmt) {
      final l = fmt(lo);
      final h = fmt(hi);
      return l == h ? l : '$l – $h';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildChartCard(
          title: 'What-if result · ${state.layerName}',
          subtitle: '${r.combinations} '
              '${r.combinations == 1 ? 'combination' : 'combinations'} '
              'simulated',
          chart: TwinGrowthChart(state: state, result: r),
          showWhatIf: true,
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _harvestCard(
                  label: 'Current',
                  day: 'Day ${cur.harvestDayRounded}',
                  date: _dayDate(cur.harvestDayRounded),
                  color: GrowthColors.accentStrong,
                  background: GrowthColors.accentSoft,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _harvestCard(
                  label: 'What-if',
                  day: whatIfDay,
                  date: whatIfDate,
                  color: const Color(0xFFB86A1E),
                  background: GrowthColors.amberSoft,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: GrowthColors.page,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: GrowthColors.line),
          ),
          child: Text.rich(
            TextSpan(
              style: GrowthStyle.text(
                size: 12.5,
                weight: FontWeight.w500,
                color: GrowthColors.body,
                height: 1.5,
              ),
              children: [
                const TextSpan(text: 'Growth per day: '),
                TextSpan(
                  text: _perDay(cur.growthPerDay),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' current vs '),
                TextSpan(
                  text: range(
                    r.growthLow,
                    r.growthHigh,
                    (v) => '+${v.toStringAsFixed(2)}×',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' what-if  ·  Canopy at harvest: '),
                TextSpan(
                  text: _x(cur.harvestCanopy),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' vs '),
                TextSpan(
                  text: range(r.canopyLow, r.canopyHigh, _x),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _harvestCard({
    required String label,
    required String day,
    required String date,
    required Color color,
    required Color background,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: GrowthStyle.card(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GrowthStyle.pill(label, color, background),
          const SizedBox(height: 10),
          Text(day, style: GrowthStyle.text(size: 18, weight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            date,
            style: GrowthStyle.text(
              size: 12.5,
              weight: FontWeight.w500,
              color: GrowthColors.body,
            ),
          ),
        ],
      ),
    );
  }
}
