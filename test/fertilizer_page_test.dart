import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_first_app/pages/notifications/fertilizer_alert.dart';
import 'package:my_first_app/pages/shelves/fertilizer_page.dart';
import 'package:my_first_app/services/fertilizer_service.dart';

class FakeService extends FertilizerService {
  final List<String> calls = [];
  String? warning;
  Object? statusError;
  List<String> answers = ['SENT', 'DONE'];
  Map<String, dynamic> pumpA = {};
  Map<String, dynamic> card = {'state': 'normal', 'title': 'EC is normal', 'detail': 'Next check at 15:00.'};
  Map<String, dynamic> auto = {
    'enabled': false, 'wait_hours': 1, 'gain': 75.0, 'last_check_at': '2026-12-28T14:00:03+08:00', 'check_overdue': false,
  };
  List<Map<String, dynamic>>? events;

  Map<String, dynamic> _pump(String letter) => {
    'pump': letter, 'online': true, 'dose_seconds': letter == 'A' ? 2.0 : 2.5,
    'dose_ml': 100, 'doses_today': 1, 'daily_cap': 4,
    'warnings': <String>[],
    if (letter == 'A') ...pumpA,
  };

  @override
  Future<Map<String, dynamic>> getStatus({required int siteId, required int shelfId}) async {
    if (statusError != null) throw statusError!;
    return {
      'pumps': [_pump('A'), _pump('B')],
      'card': card,
      'auto': auto,
      'ec': {'now': 901.5, 'min': 900.0, 'max': 1200.0, 'target': 1050.0},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getEvents({required int siteId, required int shelfId, int? beforeId}) async => events ?? [
    {'id': 3, 'pump': 'A', 'kind': 'REBOOT', 'status': null, 'reason': 'The Pi restarted.', 'created_at': '2026-12-28T15:00:00+08:00'},
    {'id': 2, 'pump': 'B', 'kind': 'DOSE', 'status': 'UNKNOWN', 'ml': 100, 'created_at': '2026-12-28T14:10:00+08:00'},
    {'id': 1, 'pump': 'A', 'kind': 'DOSE', 'status': 'DONE', 'ml': 100, 'ec_before': 901.0, 'ec_after_1h': 950.0,
      'requested_by': 'boss', 'created_at': '2026-12-28T14:05:00+08:00'},
  ];

  @override
  Future<int> dose({required int siteId, required int shelfId, required String pump, bool confirm = false}) async {
    calls.add('dose $pump $confirm');
    if (warning != null && !confirm) throw ConfirmNeededException(warning!);
    return 9;
  }

  @override
  Future<Map<String, dynamic>> getEvent({required int siteId, required int shelfId, required int eventId}) async =>
      {'id': eventId, 'status': answers.length > 1 ? answers.removeAt(0) : answers.first, 'reason': 'too old'};


  @override
  Future<String> setAuto({required int siteId, required int shelfId, required bool enabled}) async {
    calls.add('auto $enabled');
    auto = {...auto, 'enabled': enabled};
    return enabled ? 'Auto is on.' : 'Auto is off. Pump A already dosed, but pump B was cancelled.';
  }

  @override
  Future<void> updateSettings({required int siteId, required int shelfId, required int waitHours, required double gain}) async =>
      calls.add('settings $waitHours $gain');
}

Future<void> open(
  WidgetTester tester,
  FakeService service, {
  String role = 'ADMIN',
  Future<void> Function()? onEditRange,
}) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: FertilizerPage(
        shelf: const {'id': 4, 'site_id': 5, 'name': 'old'},
        organisation: {'role': role},
        service: service,
        onEditRange: onEditRange,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows EC, pumps and the log', (tester) async {
    await open(tester, FakeService());
    expect(find.textContaining('EC 902'), findsOneWidget);
    expect(find.textContaining('Target 1050'), findsOneWidget);
    expect(find.text('Dose 100 ml'), findsNWidgets(2));
    expect(find.text('Emergency stop'), findsNothing);
    expect(find.text('Bottle refilled'), findsNothing);
    expect(find.text('A  \u00B7  Pi restarted'), findsOneWidget);
    expect(find.textContaining('Dose may have run'), findsOneWidget);
    expect(find.textContaining('EC before 901'), findsOneWidget);
    expect(find.textContaining('28/12 14:05'), findsOneWidget);
  });

  testWidgets('staff can look, but not dose', (tester) async {
    final service = FakeService();
    await open(tester, service, role: 'STAFF', onEditRange: () async {});
    expect(find.text('Dose 100 ml'), findsNothing);
    expect(find.text('Pump A'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Edit wait and gain'), findsNothing);
    expect(find.text('Edit range'), findsOneWidget);
  });

  testWidgets('one press asks once and sends one dose', (tester) async {
    final service = FakeService();
    await open(tester, service);
    await tester.tap(find.text('Dose 100 ml').first);
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
    await tester.tap(find.text('Dose now'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Dosing...'), findsOneWidget);
    // Both buttons are off while a dose runs
    for (final b in tester.widgetList<ElevatedButton>(find.byType(ElevatedButton))) {
      if ((b.child as Text).data != 'Dose now') expect(b.onPressed, isNull);
    }
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Pump A: dose done.'), findsOneWidget);
    expect(service.calls, ['dose A false']);
    await tester.pumpAndSettle();
  });

  testWidgets('cancel sends nothing', (tester) async {
    final service = FakeService();
    await open(tester, service);
    await tester.tap(find.text('Dose 100 ml').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
  });

  testWidgets('a warning must be confirmed', (tester) async {
    final service = FakeService()..warning = 'Pump A already dosed 5 min ago.';
    await open(tester, service);

    Future<void> press() async {
      await tester.tap(find.text('Dose 100 ml').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dose now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Pump A already dosed 5 min ago.'), findsOneWidget);
    }

    await press();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.calls, ['dose A false']);

    await press();
    await tester.tap(find.text('Dose anyway'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(service.calls, ['dose A false', 'dose A false', 'dose A true']);
  });

  testWidgets('no answer says the pump may have run', (tester) async {
    await open(tester, FakeService()..answers = ['UNKNOWN']);
    await tester.tap(find.text('Dose 100 ml').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dose now'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.textContaining('may have run. Check the bottle'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('offline and daily limit', (tester) async {
    final service = FakeService()
      ..pumpA = {'doses_today': 4, 'warnings': ['Pump A already dosed 1 h 2 min ago.']};
    await open(tester, service);
    expect(find.textContaining('1 h 2 min'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Daily limit reached')).onPressed, isNull);

    service.pumpA = {'online': false};
    await open(tester, FakeService()..pumpA = service.pumpA);
    await tester.pumpWidget(const SizedBox());
    await open(tester, service);
    expect(find.text('Offline'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Dose 100 ml').first).onPressed, isNull);
  });

  testWidgets('an error shows a retry button', (tester) async {
    await open(tester, FakeService()..statusError = Exception('Offline server'));
    expect(find.text('Offline server'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('status card, range, wait time and gain', (tester) async {
    final service = FakeService()
      ..card = {'state': 'watching', 'title': 'Below the minimum', 'detail': '1 of 2 full hours. Next check at 15:00.'};
    await open(tester, service);
    expect(find.text('Below the minimum'), findsOneWidget);
    expect(find.textContaining('1 of 2 full hours'), findsOneWidget);
    expect(find.text('Range 900\u20131200  \u00B7  Target 1050'), findsOneWidget);
    expect(find.text('Wait time 1 h  \u00B7  Gain +75 per dose'), findsOneWidget);
    expect(find.textContaining('hourly check'), findsNothing);
  });

  testWidgets('says when the hourly check does not run', (tester) async {
    final service = FakeService();
    service.auto = {...service.auto, 'check_overdue': true};
    await open(tester, service);
    expect(find.textContaining('Last check: 28/12 14:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    service.auto = {...service.auto, 'last_check_at': null};
    await open(tester, service);
    expect(find.text('The hourly check has not run yet.'), findsOneWidget);
  });

  testWidgets('switching on asks first, switching off does not', (tester) async {
    final service = FakeService();
    await open(tester, service);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Switch auto on?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch on'));
    await tester.pumpAndSettle();
    expect(service.calls, ['auto true']);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(service.calls, ['auto true', 'auto false']);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('edit range, wait time and gain', (tester) async {
    final service = FakeService();
    var opened = 0;
    await open(tester, service, onEditRange: () async => opened++);
    await tester.tap(find.text('Edit range'));
    await tester.pumpAndSettle();
    expect(opened, 1);

    await tester.tap(find.text('Edit wait and gain'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '0');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('1 to 24, whole hours'), findsOneWidget);
    expect(service.calls, isEmpty);
    await tester.enterText(find.byType(TextFormField).first, '2');
    await tester.enterText(find.byType(TextFormField).last, '80');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(service.calls, ['settings 2 80.0']);
  });

  testWidgets('log of the automatic control', (tester) async {
    Map<String, dynamic> event(String kind, [Map<String, dynamic> more = const {}]) =>
        {'id': 1, 'pump': null, 'kind': kind, 'source': 'auto', 'status': null, 'created_at': '2026-12-28T15:00:03+08:00', ...more};
    await open(tester, FakeService()..events = [
      event('SKIP', {'reason': 'Photo time (19:50 to 20:20).'}),
      event('WOULD_DOSE', {'source': 'simulation', 'reason': 'Would dose A 2 s + B 2.5 s.'}),
      event('SESSION_START'), event('SESSION_STOP'), event('GAIN'), event('NO_RISE'), event('AUTO_ON'), event('AUTO_OFF'),
      event('RANGE', {'requested_by': 'staff', 'reason': 'Old: 900 to 1200. New: 950 to 1250.'}),
      event('DOSE', {'pump': 'B', 'status': 'CANCELLED', 'seconds': 2.5, 'ml': 100}),
      event('DOSE', {'pump': 'A', 'status': 'DONE', 'seconds': 2.0, 'ml': 100, 'ec_before': 880.0, 'gain': 75.0}),
    ]);
    for (final text in ['No dose', 'Photo time (19:50 to 20:20).', 'Would dose (auto is off)', 'Session started', 'Session stopped',
      'Gain', 'EC did not rise', 'Auto switched on', 'Auto switched off', 'EC range changed', 'Old: 900 to 1200. New: 950 to 1250.', 'B  \u00B7  Dose cancelled', 'A  \u00B7  Dose 100 ml']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('Simulation'), findsOneWidget);
    expect(find.text('28/12 15:00  \u00B7  Auto  \u00B7  2 s'), findsOneWidget);
    expect(find.text('EC before 880  \u00B7  Gain +75'), findsOneWidget);
  });

  testWidgets('status line opens the page', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: FertilizerStatusLine(card: const {'state': 'off', 'title': 'Auto is off'}, onTap: () => taps++)),
    ));
    await tester.tap(find.text('Fertilizer: Auto is off'));
    expect(taps, 1);
  });

  test('alert titles', () {
    for (final type in ['REBOOT', 'NO_RISE', 'AUTO_OFF', 'DAILY_CAP', 'PUMP']) {
      final alert = {'sensor_type': 'FERTILIZER', 'alert_type': type};
      expect(isFertilizerAlert(alert), isTrue);
      expect(fertilizerAlertTitle(alert), isNot('Fertilizer'));
    }
    expect(isFertilizerAlert({'sensor_type': 'EC', 'alert_type': 'LOW'}), isFalse);
  });
}
