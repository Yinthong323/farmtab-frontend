import 'package:flutter/material.dart';

import '../../services/fertilizer_service.dart';
import 'growth_style.dart';

// ─────────────────────────────────────────────────────────────
// FERTILIZER
// The two fertilizer pumps of this shelf: one dose per press, and
// the log. Everyone can look; only admins can dose.
// ─────────────────────────────────────────────────────────────

class FertilizerPage extends StatefulWidget {
  final Map<String, dynamic> shelf;
  final Map<String, dynamic> organisation;

  // Replaced in tests
  final FertilizerService? service;

  const FertilizerPage({
    super.key,
    required this.shelf,
    required this.organisation,
    this.service,
  });

  @override
  State<FertilizerPage> createState() => _FertilizerPageState();
}

class _FertilizerPageState extends State<FertilizerPage> {
  late final FertilizerService _service =
      widget.service ?? FertilizerService();

  Map<String, dynamic>? _status;
  List<Map<String, dynamic>> _events = [];
  bool _hasMoreEvents = false;
  String? _error;

  // The pump whose dose is being sent or is running
  String? _dosingPump;

  static const int _eventsPerPage = 50;

  int get _siteId => widget.shelf['site_id'] as int;
  int get _shelfId => widget.shelf['id'] as int;
  bool get _isAdmin => widget.organisation['role'] == 'ADMIN';

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _plainError(Object e) => e.toString().replaceFirst('Exception: ', '');

  void _showMessage(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _service.getStatus(siteId: _siteId, shelfId: _shelfId),
        _service.getEvents(siteId: _siteId, shelfId: _shelfId),
      ]);

      if (!mounted) return;

      setState(() {
        _status = results[0] as Map<String, dynamic>;
        _events = results[1] as List<Map<String, dynamic>>;
        _hasMoreEvents = _events.length == _eventsPerPage;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _error = _plainError(e));
    }
  }

  Future<void> _loadMoreEvents() async {
    try {
      final older = await _service.getEvents(
        siteId: _siteId,
        shelfId: _shelfId,
        beforeId: _events.last['id'] as int,
      );

      if (!mounted) return;

      setState(() {
        _events = [..._events, ...older];
        _hasMoreEvents = older.length == _eventsPerPage;
      });
    } catch (e) {
      _showMessage(_plainError(e));
    }
  }

  // ============================================================
  // ACTIONS
  // ============================================================

  Future<bool> _confirm(String title, String text, String action) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          title,
          style: GrowthStyle.text(size: 16.5, weight: FontWeight.w700),
        ),
        content: Text(
          text,
          style: GrowthStyle.text(
            size: 13.5,
            color: GrowthColors.body,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: GrowthStyle.primaryButton,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );

    return answer == true && mounted;
  }

  Future<void> _dose(Map<String, dynamic> pump) async {
    final letter = pump['pump'] as String;

    if (!await _confirm(
      'Dose pump $letter?',
      'Pump $letter runs for ${_short(pump['dose_seconds'])} seconds, '
          'about ${pump['dose_ml']} ml.',
      'Dose now',
    )) {
      return;
    }

    setState(() => _dosingPump = letter);

    try {
      int eventId;

      try {
        eventId = await _service.dose(
          siteId: _siteId,
          shelfId: _shelfId,
          pump: letter,
        );
      } on ConfirmNeededException catch (warning) {
        if (!mounted) return;

        if (!await _confirm('Are you sure?', warning.message, 'Dose anyway')) {
          return;
        }

        eventId = await _service.dose(
          siteId: _siteId,
          shelfId: _shelfId,
          pump: letter,
          confirm: true,
        );
      }

      await _followDose(letter, eventId);
    } catch (e) {
      // For example a lost connection: the dose may have been sent
      _showMessage(_plainError(e));
    } finally {
      if (mounted) setState(() => _dosingPump = null);
      await _load();
    }
  }

  // Asks the server every 2 seconds until the Pi has answered. The server
  // itself gives up after 40 seconds and marks the dose as "may have run".
  Future<void> _followDose(String letter, int eventId) async {
    final deadline = DateTime.now().add(const Duration(seconds: 60));

    while (mounted && DateTime.now().isBefore(deadline)) {
      await Future.delayed(const Duration(seconds: 2));

      if (!mounted) return;

      Map<String, dynamic> event;

      try {
        event = await _service.getEvent(
          siteId: _siteId,
          shelfId: _shelfId,
          eventId: eventId,
        );
      } catch (_) {
        continue; // a short network problem
      }

      switch (event['status']) {
        case 'SENT':
          continue;
        case 'DONE':
          _showMessage('Pump $letter: dose done.');
        case 'UNKNOWN':
          _showMessage(
            'Pump $letter may have run. Check the bottle before you dose again.',
          );
        default:
          _showMessage('Pump $letter did not run: ${event['reason'] ?? ''}');
      }
      return;
    }

    _showMessage('No answer yet. Check the log before you dose again.');
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: RefreshIndicator(
        color: GrowthColors.accent,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
          children: _status == null ? _buildWaiting() : _buildContent(_status!),
        ),
      ),
    );
  }

  List<Widget> _buildWaiting() {
    if (_error == null) {
      return const [
        SizedBox(height: 80),
        Center(child: CircularProgressIndicator(color: GrowthColors.accent)),
      ];
    }

    return [
      const SizedBox(height: 60),
      Text(
        _error!,
        textAlign: TextAlign.center,
        style: GrowthStyle.text(size: 13.5, color: GrowthColors.body),
      ),
      const SizedBox(height: 14),
      Center(
        child: OutlinedButton(
          style: GrowthStyle.outlinedButton,
          onPressed: _load,
          child: const Text('Try again'),
        ),
      ),
    ];
  }

  List<Widget> _buildContent(Map<String, dynamic> status) {
    final pumps = (status['pumps'] as List)
        .map((p) => Map<String, dynamic>.from(p as Map))
        .toList();

    return [
      if (_error != null) ...[
        _notice('Could not refresh: $_error', GrowthColors.red, GrowthColors.redSoft),
        const SizedBox(height: 12),
      ],
      _buildEc(Map<String, dynamic>.from(status['ec'] as Map)),
      for (final pump in pumps) ...[
        const SizedBox(height: 14),
        _buildPump(pump),
      ],
      const SizedBox(height: 24),
      Text('Log', style: GrowthStyle.text(size: 17, weight: FontWeight.w700)),
      const SizedBox(height: 10),
      if (_events.isEmpty)
        Text(
          'Nothing yet.',
          style: GrowthStyle.text(size: 13, color: GrowthColors.muted),
        ),
      for (final event in _events) _buildEvent(event),
      if (_hasMoreEvents)
        TextButton(onPressed: _loadMoreEvents, child: const Text('Show older')),
    ];
  }

  Widget _notice(String text, Color color, Color background) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: GrowthStyle.text(size: 12.5, color: color, height: 1.4),
      ),
    );
  }

  Widget _buildEc(Map<String, dynamic> ec) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GrowthStyle.card(),
      child: Row(
        children: [
          GrowthStyle.iconChip(
            Icons.bolt_rounded,
            GrowthColors.blue,
            GrowthColors.blueSoft,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ec['now'] == null
                      ? 'No EC reading in the last 30 min'
                      : 'EC ${_whole(ec['now'])} \u00B5S/cm',
                  style: GrowthStyle.text(size: 16, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  'Range ${_whole(ec['min'])}\u2013${_whole(ec['max'])}  \u00B7  '
                  'Target ${_whole(ec['target'])}',
                  style: GrowthStyle.text(size: 12.5, color: GrowthColors.body),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPump(Map<String, dynamic> pump) {
    final letter = pump['pump'] as String;
    final online = pump['online'] == true;
    final dosesToday = pump['doses_today'] as int;
    final cap = pump['daily_cap'] as int;
    final warnings = (pump['warnings'] as List).cast<String>();
    final canDose = online && dosesToday < cap && _dosingPump == null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GrowthStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Pump $letter',
                style: GrowthStyle.text(size: 16, weight: FontWeight.w700),
              ),
              const SizedBox(width: 10),
              online
                  ? GrowthStyle.pill(
                      'Online',
                      GrowthColors.accentStrong,
                      GrowthColors.accentSoft,
                    )
                  : GrowthStyle.pill(
                      'Offline',
                      GrowthColors.red,
                      GrowthColors.redSoft,
                    ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$dosesToday of $cap today',
                  textAlign: TextAlign.right,
                  style: GrowthStyle.text(size: 12.5, color: GrowthColors.body),
                ),
              ),
            ],
          ),
          for (final warning in warnings) ...[
            const SizedBox(height: 10),
            _notice(warning, GrowthColors.body, GrowthColors.amberSoft),
          ],
          if (_isAdmin) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: GrowthStyle.primaryButton,
                onPressed: canDose ? () => _dose(pump) : null,
                child: Text(
                  _dosingPump == letter
                      ? 'Dosing...'
                      : dosesToday >= cap
                      ? 'Daily limit reached'
                      : 'Dose ${pump['dose_ml']} ml',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEvent(Map<String, dynamic> event) {
    final (title, color) = switch ((event['kind'], event['status'])) {
      ('REBOOT', _) => ('Pi restarted', GrowthColors.amber),
      (_, 'DONE') => ('Dose ${event['ml']} ml', GrowthColors.accent),
      (_, 'SENT') => ('Dose sent, waiting', GrowthColors.muted),
      (_, 'UNKNOWN') => ('Dose may have run', GrowthColors.amber),
      _ => ('Dose did not run', GrowthColors.red),
    };

    final ecParts = [
      if (event['ec_before'] != null) 'EC before ${_whole(event['ec_before'])}',
      for (final hours in const [1, 2, 3])
        if (event['ec_after_${hours}h'] != null)
          '$hours h ${_whole(event['ec_after_${hours}h'])}',
    ];

    final details = [
      [
        _time(event['created_at']),
        if (event['requested_by'] != null) event['requested_by'],
      ].join('  \u00B7  '),
      if (ecParts.isNotEmpty) ecParts.join('  \u00B7  '),
      if (event['reason'] != null) event['reason'].toString(),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 5, right: 12),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${event['pump']}  \u00B7  $title',
                  style: GrowthStyle.text(size: 13.5, weight: FontWeight.w700),
                ),
                for (final line in details)
                  Text(
                    line,
                    style: GrowthStyle.text(
                      size: 12,
                      color: GrowthColors.body,
                      height: 1.45,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // Formatting
  // ------------------------------------------------------------

  String _whole(dynamic value) =>
      value is num ? value.toStringAsFixed(0) : '--';

  // 2.0 -> "2", 2.5 -> "2.5"
  String _short(dynamic value) {
    if (value is! num) return '--';
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
  }

  // The server sends Malaysia time ("2026-12-28T14:05:00+08:00"). Shown as it
  // is, so a phone in another time zone shows the shelf's own time.
  String _time(dynamic value) {
    final text = value?.toString() ?? '';
    if (text.length < 16) return '--';
    return '${text.substring(8, 10)}/${text.substring(5, 7)} '
        '${text.substring(11, 16)}';
  }
}
