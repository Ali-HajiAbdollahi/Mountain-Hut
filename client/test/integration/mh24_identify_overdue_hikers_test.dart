// MH-24 Identify overdue hikers — integration tests (pop-up, badge, list, alert controller and
// staff pages, fake API)
import 'dart:async';

import 'package:client/core/navigation/app_bottom_navigation.dart';
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/presentation/pages/active_hikes_page.dart';
import 'package:client/features/staff_portal/presentation/pages/staff_dashboard_page.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_controller.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_modal.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_badge.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_hikers_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

Map<String, dynamic> _alert({
  int id = 42,
  int hID = 7,
  int hours = 2,
  String hiker = 'Marco Rossi',
  String destination = 'Mountain Pass',
  String? route = 'North trail',
}) => {
  'alert_id': id,
  'hID': hID,
  'threshold_hours': hours,
  'created_at': '2026-12-01T15:00:00.000Z',
  'hiker_name': hiker,
  'destination': destination,
  'route': route,
  'departure_time': '2026-12-01 09:00',
  'expected_return': '2026-12-01 14:00',
};

/// Fake API answering the overdue alert endpoints like the server.
class AlertsApi extends FakeApi {
  List<Map<String, dynamic>> alerts = [];
  Object? alertsError;
  Object? ackError;
  Completer<void>? ackGate;
  final acknowledged = <int>[];
  int polls = 0;

  @override
  Future<List<Map<String, dynamic>>> hikeAlerts({int after = 0}) async {
    polls++;
    if (alertsError != null) throw alertsError!;
    return alerts.where((a) => !acknowledged.contains(a['alert_id'])).toList();
  }

  @override
  Future<void> acknowledgeHikeAlert(int id) async {
    if (ackGate != null) await ackGate!.future;
    if (ackError != null) throw ackError!;
    acknowledged.add(id);
  }
}

void main() {
  final store = OverdueAlerts.instance;
  setUp(store.reset);
  tearDown(store.reset);

  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(AlertDialog), matching: finder);

  group('OverdueBadge', () {
    Future<void> show(WidgetTester tester, int count) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: OverdueBadge(count: count, child: const Icon(Icons.hiking)),
          ),
        ),
      ),
    );

    testWidgets('shows nothing on top of the icon when nobody is overdue', (
      tester,
    ) async {
      await show(tester, 0);
      expect(find.byIcon(Icons.hiking), findsOneWidget);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('shows how many hikers are overdue', (tester) async {
      await show(tester, 3);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('shows 99+ above 99', (tester) async {
      await show(tester, 120);
      expect(find.text('99+'), findsOneWidget);
    });
  });

  group('OverdueHikersList', () {
    Future<void> show(
      WidgetTester tester,
      List<Map<String, dynamic>> hikers, {
      ValueChanged<Map<String, dynamic>>? onSelect,
    }) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OverdueHikersList(hikers: hikers, onSelectHiker: onSelect),
        ),
      ),
    );

    testWidgets('says so when nobody is overdue', (tester) async {
      await show(tester, []);
      expect(find.text('Overdue Hikers'), findsOneWidget);
      expect(find.text('No overdue hikers right now.'), findsOneWidget);
    });

    testWidgets(
      'shows each overdue hiker with destination, expected return and delay',
      (tester) async {
        await show(tester, [
          _alert(),
          _alert(
            id: 50,
            hID: 8,
            hours: 4,
            hiker: 'Sara Verdi',
            destination: 'Lake',
          ),
        ]);
        expect(find.text('Marco Rossi'), findsOneWidget);
        expect(
          find.text('Mountain Pass · expected back 2026-12-01 14:00'),
          findsOneWidget,
        );
        expect(find.text('More than 2h overdue'), findsOneWidget);
        expect(find.text('Sara Verdi'), findsOneWidget);
        expect(find.text('More than 4h overdue'), findsOneWidget);
        expect(
          find.text('2'),
          findsOneWidget,
          reason: 'badge with the number of hikers',
        );
      },
    );

    testWidgets('lets the employee select a hiker', (tester) async {
      Map<String, dynamic>? selected;
      await show(tester, [_alert()], onSelect: (h) => selected = h);
      await tester.tap(find.text('Marco Rossi'));
      expect(selected?['hID'], 7);
    });
  });

  group('OverdueAlertModal', () {
    late List<int> acked;
    late Future<void> Function(int) onAck;

    setUp(() {
      acked = [];
      onAck = (id) async => acked.add(id);
    });

    Future<void> open(
      WidgetTester tester,
      List<Map<String, dynamic>> alerts,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showOverdueAlertModal(
                  context,
                  alerts: alerts,
                  onAcknowledge: (id) => onAck(id),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'shows who is overdue, by how long, where they went and when they were expected',
      (tester) async {
        await open(tester, [_alert(hours: 3)]);
        expect(find.text('OVERDUE HIKER ALERT'), findsOneWidget);
        for (final text in [
          'Marco Rossi',
          'More than 3h overdue',
          'Mountain Pass',
          'North trail',
          '2026-12-01 14:00',
        ]) {
          expect(inDialog(find.text(text)), findsOneWidget, reason: text);
        }
      },
    );

    testWidgets('does not show contact details that the server does not send', (
      tester,
    ) async {
      await open(tester, [_alert()]);
      expect(find.text('Hiker phone'), findsNothing);
      expect(find.text('Emergency contact'), findsNothing);
    });

    testWidgets('leaves out the route when it is not known', (tester) async {
      await open(tester, [_alert(route: null)]);
      expect(find.text('Route'), findsNothing);
    });

    testWidgets('acknowledging one of two alerts keeps the other on screen', (
      tester,
    ) async {
      await open(tester, [
        _alert(id: 1),
        _alert(id: 2, hID: 8, hiker: 'Sara Verdi'),
      ]);
      await tester.tap(find.text('Acknowledge & Dismiss').first);
      await tester.pumpAndSettle();
      expect(acked, [1]);
      expect(inDialog(find.text('Marco Rossi')), findsNothing);
      expect(inDialog(find.text('Sara Verdi')), findsOneWidget);
    });

    testWidgets('closes once every alert is acknowledged', (tester) async {
      await open(tester, [_alert(id: 1)]);
      await tester.tap(find.text('Acknowledge & Dismiss'));
      await tester.pumpAndSettle();
      expect(acked, [1]);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('shows a loading indicator while the acknowledgement is sent', (
      tester,
    ) async {
      final gate = Completer<void>();
      onAck = (id) async {
        await gate.future;
        acked.add(id);
      };
      await open(tester, [_alert(id: 1)]);
      await tester.tap(find.text('Acknowledge & Dismiss'));
      await tester.pump();
      expect(inDialog(find.byType(CircularProgressIndicator)), findsOneWidget);
      expect(
        tester
            .widget<ElevatedButton>(inDialog(find.byType(ElevatedButton)))
            .onPressed,
        isNull,
      );
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets(
      'keeps the alert and explains the problem when the acknowledgement fails',
      (tester) async {
        onAck = (id) async =>
            throw const ApiException(500, 'INTERNAL_ERROR', 'boom');
        await open(tester, [_alert(id: 1)]);
        await tester.tap(find.text('Acknowledge & Dismiss'));
        await tester.pumpAndSettle();
        expect(
          find.text('The alert could not be acknowledged. Please try again.'),
          findsOneWidget,
        );
        expect(inDialog(find.text('Marco Rossi')), findsOneWidget);
        expect(
          tester
              .widget<ElevatedButton>(inDialog(find.byType(ElevatedButton)))
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets('Close dismisses the pop-up without acknowledging', (
      tester,
    ) async {
      await open(tester, [_alert(id: 1)]);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(acked, isEmpty);
    });
  });

  group('OverdueAlertController', () {
    late AlertsApi api;

    setUp(() => api = AlertsApi());

    Future<void> mount(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OverdueAlertController(
            api: api,
            child: const Scaffold(body: Text('staff page')),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'checks the alerts as soon as a staff page opens and shows them in a pop-up',
      (tester) async {
        api.alerts = [_alert()];
        await mount(tester);
        expect(api.polls, 1);
        expect(store.count, 1);
        expect(inDialog(find.text('Marco Rossi')), findsOneWidget);
      },
    );

    testWidgets('shows no pop-up when nobody is overdue', (tester) async {
      await mount(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(store.count, 0);
    });

    testWidgets('checks again every 60 seconds', (tester) async {
      await mount(tester);
      await tester.pump(kOverduePollInterval);
      await tester.pump(kOverduePollInterval);
      expect(api.polls, 3);
    });

    testWidgets(
      'shows each alert only once, even if it is still not acknowledged',
      (tester) async {
        api.alerts = [_alert()];
        await mount(tester);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        await tester.pump(kOverduePollInterval);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          store.count,
          1,
          reason: 'the alert stays in the list and in the badge',
        );
      },
    );

    testWidgets(
      'shows the next hourly alert of the same hike as a new pop-up',
      (tester) async {
        api.alerts = [_alert(id: 1, hours: 2)];
        await mount(tester);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        api.alerts = [_alert(id: 1, hours: 2), _alert(id: 5, hours: 3)];
        await tester.pump(kOverduePollInterval);
        await tester.pumpAndSettle();
        expect(inDialog(find.text('More than 3h overdue')), findsOneWidget);
        expect(inDialog(find.text('More than 2h overdue')), findsNothing);
      },
    );

    testWidgets(
      'acknowledges through the API and removes the alert from the list and the badge',
      (tester) async {
        api.alerts = [_alert(id: 1)];
        await mount(tester);
        await tester.tap(find.text('Acknowledge & Dismiss'));
        await tester.pumpAndSettle();
        expect(api.acknowledged, [1]);
        expect(store.count, 0);
        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets(
      'shows a hike with several alerts once and acknowledges them all together',
      (tester) async {
        api.alerts = [
          _alert(id: 1, hours: 2),
          _alert(id: 2, hours: 3),
          _alert(id: 3, hours: 4),
        ];
        await mount(tester);
        expect(inDialog(find.text('Marco Rossi')), findsOneWidget);
        expect(inDialog(find.text('More than 4h overdue')), findsOneWidget);

        await tester.tap(find.text('Acknowledge & Dismiss'));
        await tester.pumpAndSettle();
        expect(api.acknowledged, unorderedEquals([1, 2, 3]));
        expect(store.count, 0);
        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets('ignores a failed check and tries again at the next interval', (
      tester,
    ) async {
      api.alertsError = const ApiException(503, 'DATABASE_BUSY', 'busy');
      await mount(tester);
      expect(find.byType(AlertDialog), findsNothing);

      api.alertsError = null;
      api.alerts = [_alert()];
      await tester.pump(kOverduePollInterval);
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Marco Rossi')), findsOneWidget);
    });

    testWidgets('checks again when the app comes back to the foreground', (
      tester,
    ) async {
      await mount(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(api.polls, 2);
    });

    testWidgets('stops checking when the staff page is closed', (tester) async {
      await mount(tester);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(kOverduePollInterval * 3);
      expect(api.polls, 1);
    });
  });

  group('In the staff portal', () {
    late AlertsApi api;

    setUp(() => api = AlertsApi());

    testWidgets('the pop-up appears on the Dining page', (tester) async {
      api.alerts = [_alert()];
      await pumpPage(
        tester,
        StaffDashboardPage(authRepository: FakeAuthRepository(), api: api),
      );
      expect(inDialog(find.text('Marco Rossi')), findsOneWidget);
    });

    testWidgets(
      'Active Hikes lists the overdue hikers above the active hikes',
      (tester) async {
        api.alerts = [
          _alert(id: 1, hours: 2),
          _alert(id: 2, hours: 3),
          _alert(id: 3, hID: 8, hiker: 'Sara Verdi'),
        ];
        await pumpPage(
          tester,
          ActiveHikesPage(authRepository: FakeAuthRepository(), api: api),
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        expect(find.text('Overdue Hikers'), findsOneWidget);
        expect(
          find.text('Marco Rossi'),
          findsOneWidget,
          reason: 'one row per hike',
        );
        expect(find.text('More than 3h overdue'), findsOneWidget);
        expect(find.text('Sara Verdi'), findsOneWidget);
        expect(find.text('ACTIVE HIKES'), findsOneWidget);
      },
    );

    testWidgets(
      'the Active Hikes button of the bottom navigation shows the number of overdue hikers',
      (tester) async {
        api.alerts = [
          _alert(id: 1),
          _alert(id: 2, hID: 8, hiker: 'Sara Verdi'),
        ];
        await pumpPage(
          tester,
          StaffDashboardPage(authRepository: FakeAuthRepository(), api: api),
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        final nav = find.byType(AppBottomNavigation);
        expect(
          find.descendant(of: nav, matching: find.byType(OverdueBadge)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: nav, matching: find.text('2')),
          findsOneWidget,
        );
      },
    );

    testWidgets('the badge and the list update when an alert is acknowledged', (
      tester,
    ) async {
      api.alerts = [_alert(id: 1)];
      await pumpPage(
        tester,
        ActiveHikesPage(authRepository: FakeAuthRepository(), api: api),
      );
      await tester.tap(find.text('Acknowledge & Dismiss'));
      await tester.pumpAndSettle();

      expect(find.text('No overdue hikers right now.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBottomNavigation),
          matching: find.text('1'),
        ),
        findsNothing,
      );
    });

    testWidgets('the badge is not shown when nobody is overdue', (
      tester,
    ) async {
      await pumpPage(
        tester,
        StaffDashboardPage(authRepository: FakeAuthRepository(), api: api),
      );
      final badge = tester.widget<OverdueBadge>(
        find.descendant(
          of: find.byType(AppBottomNavigation),
          matching: find.byType(OverdueBadge),
        ),
      );
      expect(badge.count, 0);
    });
  });
}
