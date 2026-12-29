import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_first_app/pages/shelves/fertilizer_page.dart';
import 'package:my_first_app/services/fertilizer_service.dart';

class FakeService extends FertilizerService {
  final List<String> calls = [];
  String? warning;
  Object? statusError;
  List<String> answers = ['SENT', 'DONE'];
  Map<String, dynamic> pumpA = {};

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
      'ec': {'now': 901.5, 'min': 900.0, 'max': 1200.0, 'target': 1050.0},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getEvents({required int siteId, required int shelfId, int? beforeId}) async => [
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

}

Future<void> open(WidgetTester tester, FakeService service, {String role = 'ADMIN'}) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: FertilizerPage(
        shelf: const {'id': 4, 'site_id': 5, 'name': 'old'},
        organisation: {'role': role},
        service: service,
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
    await open(tester, service, role: 'STAFF');
    expect(find.text('Dose 100 ml'), findsNothing);
    expect(find.text('Pump A'), findsOneWidget);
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
}
