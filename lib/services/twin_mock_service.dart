import 'dart:math' as math;

// ─────────────────────────────────────────────────────────────
// Digital Twin – MOCK service (prototype only).
//
// Everything here is illustrative data for the presentation.
// Nothing is read from or sent to the backend.
//
// TODO: Replace with POST /twin/simulate when the harvest model is trained.
// ─────────────────────────────────────────────────────────────

enum TwinFactorId { ec, ph, temp, light }

/// One environmental factor that can be changed on the What-if tab.
class TwinFactor {
  final TwinFactorId id;
  final String label;
  final String unit;

  // Slider limits
  final double min;
  final double max;
  final double step;
  final double maxWidth;
  final int decimals;

  // Illustrative optimum and recommended range for lettuce
  final double optimum;
  final double recLow;
  final double recHigh;

  // Mock "observed farm range" (what the farm data has seen)
  final double farmLow;
  final double farmHigh;

  const TwinFactor({
    required this.id,
    required this.label,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.maxWidth,
    required this.decimals,
    required this.optimum,
    required this.recLow,
    required this.recHigh,
    required this.farmLow,
    required this.farmHigh,
  });

  /// Number of steps on the slider.
  int get steps => ((max - min) / step).round();

  /// Largest allowed distance between the two handles, in steps.
  int get maxWidthSteps => (maxWidth / step).round();

  double valueAt(int index) => min + index * step;

  int indexOf(double value) => ((value - min) / step).round().clamp(0, steps);

  String format(double value) {
    final text = value.toStringAsFixed(decimals);
    if (id != TwinFactorId.light) return text;
    return _thousands(value.round());
  }

  String formatWithUnit(double value) => '${format(value)} $unit';

  static String _thousands(int value) {
    final s = value.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }
}

/// A point on a growth curve: day since transplant and relative canopy.
class TwinPoint {
  final double day;
  final double canopy;

  const TwinPoint(this.day, this.canopy);
}

/// A forecast for one set of conditions.
class TwinScenario {
  /// Curve from "today" to the harvest point.
  final List<TwinPoint> curve;
  final double harvestDay;
  final double harvestCanopy;

  /// Growth-rate multiplier relative to the current conditions.
  final double relativeRate;

  const TwinScenario({
    required this.curve,
    required this.harvestDay,
    required this.harvestCanopy,
    required this.relativeRate,
  });

  int get harvestDayRounded => harvestDay.round();

  /// Average growth per day (× start per day) from day 1 to harvest.
  double get growthPerDay =>
      harvestDay <= 1 ? 0 : (harvestCanopy - 1) / (harvestDay - 1);
}

/// Mock state of one layer.
class TwinLayerState {
  final int layerId;
  final String layerName;
  final DateTime transplantDate;
  final int today;
  final List<TwinPoint> measured;
  final Map<TwinFactorId, double> current;

  // Base S-curve under current conditions
  final double k;
  final double r;
  final double d0;

  late final TwinScenario forecast = TwinMockService._scenario(this, 1.0);

  TwinLayerState({
    required this.layerId,
    required this.layerName,
    required this.transplantDate,
    required this.today,
    required this.measured,
    required this.current,
    required this.k,
    required this.r,
    required this.d0,
  });

  DateTime dateOfDay(int day) => transplantDate.add(Duration(days: day - 1));

  double get todayCanopy => measured.last.canopy;
}

/// A selected range for one changed factor.
class TwinRange {
  final double low;
  final double high;

  const TwinRange(this.low, this.high);
}

class TwinSimResult {
  final TwinScenario current;
  final TwinScenario fastest;
  final TwinScenario slowest;
  final int combinations;

  const TwinSimResult({
    required this.current,
    required this.fastest,
    required this.slowest,
    required this.combinations,
  });

  int get harvestDayLow => fastest.harvestDayRounded;
  int get harvestDayHigh => slowest.harvestDayRounded;

  double get canopyLow => math.min(fastest.harvestCanopy, slowest.harvestCanopy);
  double get canopyHigh =>
      math.max(fastest.harvestCanopy, slowest.harvestCanopy);

  double get growthLow => math.min(fastest.growthPerDay, slowest.growthPerDay);
  double get growthHigh => math.max(fastest.growthPerDay, slowest.growthPerDay);
}

class TwinMockService {
  /// Mock "today": day 18 since transplant.
  static const int mockToday = 18;

  /// Harvest when canopy reaches this share of the plateau.
  static const double _harvestShare = 0.95;

  static const List<TwinFactor> factors = [
    TwinFactor(
      id: TwinFactorId.ec,
      label: 'EC',
      unit: 'µS/cm',
      min: 1000,
      max: 2000,
      step: 100,
      maxWidth: 200,
      decimals: 0,
      optimum: 1500,
      recLow: 1200,
      recHigh: 1800,
      farmLow: 1000,
      farmHigh: 1800,
    ),
    TwinFactor(
      id: TwinFactorId.ph,
      label: 'pH',
      unit: '',
      min: 5.0,
      max: 7.0,
      step: 0.1,
      maxWidth: 0.4,
      decimals: 1,
      optimum: 6.0,
      recLow: 5.5,
      recHigh: 6.5,
      farmLow: 5.5,
      farmHigh: 6.5,
    ),
    TwinFactor(
      id: TwinFactorId.temp,
      label: 'Water temperature',
      unit: '°C',
      min: 16,
      max: 28,
      step: 0.5,
      maxWidth: 2,
      decimals: 1,
      optimum: 21,
      recLow: 18,
      recHigh: 24,
      farmLow: 18,
      farmHigh: 24,
    ),
    TwinFactor(
      id: TwinFactorId.light,
      label: 'Light',
      unit: 'lux',
      min: 6000,
      max: 20000,
      step: 1000,
      maxWidth: 4000,
      decimals: 0,
      optimum: 12000,
      recLow: 8000,
      recHigh: 16000,
      farmLow: 8000,
      farmHigh: 14000,
    ),
  ];

  static TwinFactor factor(TwinFactorId id) =>
      factors.firstWhere((f) => f.id == id);

  // ── Mock layer data ─────────────────────────────────────────

  /// Builds stable mock data for a real layer (same layer → same data).
  static TwinLayerState mockLayer({
    required int layerId,
    required String layerName,
  }) {
    final rng = math.Random(layerId * 7919 + 17);

    final k = 5.6 + rng.nextDouble() * 1.8; // plateau 5.6× – 7.4×
    final r = 0.29 + rng.nextDouble() * 0.06; // steepness
    final d0 = 17.0 + rng.nextDouble() * 2.5; // midpoint day

    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final transplant = todayDate.subtract(
      const Duration(days: mockToday - 1),
    );

    final measured = <TwinPoint>[const TwinPoint(1, 1.0)];
    for (int d = 2; d <= mockToday; d++) {
      final noise = 1 + (rng.nextDouble() - 0.5) * 0.06;
      measured.add(TwinPoint(d.toDouble(), _base(d.toDouble(), k, r, d0) * noise));
    }

    T pick<T>(List<T> options) => options[rng.nextInt(options.length)];

    final current = <TwinFactorId, double>{
      TwinFactorId.ec: pick([1200.0, 1300.0, 1400.0]),
      TwinFactorId.ph: pick([6.1, 6.2, 6.3, 6.4]),
      TwinFactorId.temp: pick([22.5, 23.0, 23.5]),
      TwinFactorId.light: pick([9000.0, 10000.0, 11000.0]),
    };

    return TwinLayerState(
      layerId: layerId,
      layerName: layerName,
      transplantDate: transplant,
      today: mockToday,
      measured: measured,
      current: current,
      k: k,
      r: r,
      d0: d0,
    );
  }

  // ── Illustrative growth-rate rule ───────────────────────────

  // Per-factor score at the edge of the recommended range is 0.9^(1/4),
  // so the product of all four stays ≥ 0.9 while every factor is inside.
  static final double _edgeLoss = 1 - math.pow(0.9, 0.25).toDouble();

  // How steeply the score falls outside the recommended range.
  static const double _outsideSteepness = 1.2;

  /// Score for one factor: 1.0 at the optimum, gentle inside the
  /// recommended range, steeper outside it.
  static double factorScore(TwinFactor f, double x) {
    final half = x < f.optimum ? f.optimum - f.recLow : f.recHigh - f.optimum;
    final u = (x - f.optimum).abs() / half;

    if (u <= 1) return 1 - _edgeLoss * u * u;

    final t = u - 1;
    final edge = 1 - _edgeLoss;
    final slope = 2 * _edgeLoss / edge; // keeps the curve smooth at the edge
    return edge * math.exp(-slope * t - _outsideSteepness * t * t);
  }

  /// Growth-rate multiplier for a full set of values, clamped to [0.6, 1.0].
  static double multiplier(Map<TwinFactorId, double> values) {
    double m = 1;
    for (final f in factors) {
      m *= factorScore(f, values[f.id] ?? f.optimum);
    }
    return m.clamp(0.6, 1.0);
  }

  // ── Simulation ──────────────────────────────────────────────

  /// Runs every combination of low / middle / high for each changed factor.
  /// Unchanged factors keep their current value.
  ///
  /// TODO: Replace with POST /twin/simulate when the harvest model is trained.
  static TwinSimResult simulate(
    TwinLayerState state,
    Map<TwinFactorId, TwinRange> changedRanges,
  ) {
    final options = <TwinFactorId, List<double>>{};
    for (final f in factors) {
      final range = changedRanges[f.id];
      if (range == null) {
        options[f.id] = [state.current[f.id]!];
      } else {
        options[f.id] = [range.low, (range.low + range.high) / 2, range.high];
      }
    }

    final currentM = multiplier(state.current);
    double fastest = -1;
    double slowest = double.infinity;
    int count = 0;

    void walk(int index, Map<TwinFactorId, double> values) {
      if (index == factors.length) {
        count++;
        final ratio = multiplier(values) / currentM;
        fastest = math.max(fastest, ratio);
        slowest = math.min(slowest, ratio);
        return;
      }
      final id = factors[index].id;
      for (final v in options[id]!) {
        values[id] = v;
        walk(index + 1, values);
      }
    }

    walk(0, {});

    return TwinSimResult(
      current: state.forecast,
      fastest: _scenario(state, fastest),
      slowest: _scenario(state, slowest),
      combinations: count,
    );
  }

  // ── Curve maths ─────────────────────────────────────────────

  static double _logistic(double d, double r, double d0) =>
      1 / (1 + math.exp(-r * (d - d0)));

  /// Base S-curve, exactly 1.0 on day 1 and approaching k.
  static double _base(double d, double k, double r, double d0) {
    final l1 = _logistic(1, r, d0);
    return 1 + (k - 1) * (_logistic(d, r, d0) - l1) / (1 - l1);
  }

  /// Forecast from today with growth stretched/shortened by [rate].
  static TwinScenario _scenario(TwinLayerState s, double rate) {
    final today = s.today.toDouble();
    final yToday = s.todayCanopy;
    final baseToday = _base(today, s.k, s.r, s.d0);

    // A faster rate also lifts the plateau a little (and vice versa).
    final kScaled = s.k * (0.9 + 0.1 * rate).clamp(0.9, 1.05);

    double canopyAt(double d) {
      final tau = today + (d - today) * rate;
      final progress =
          (_base(tau, s.k, s.r, s.d0) - baseToday) / (s.k - baseToday);
      return yToday + (kScaled - yToday) * progress;
    }

    final target = _harvestShare * kScaled;
    double harvest = today;
    while (canopyAt(harvest) < target && harvest < 80) {
      harvest += 0.05;
    }

    final curve = <TwinPoint>[];
    for (double d = today; d < harvest; d += 0.25) {
      curve.add(TwinPoint(d, canopyAt(d)));
    }
    curve.add(TwinPoint(harvest, canopyAt(harvest)));

    return TwinScenario(
      curve: curve,
      harvestDay: harvest,
      harvestCanopy: canopyAt(harvest),
      relativeRate: rate,
    );
  }
}
