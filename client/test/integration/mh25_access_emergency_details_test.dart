// MH-25 Access emergency details — integration tests (warden pages, emergency details and hiker registration, fake API)
import 'package:client/core/constants/hut_information.dart';
import 'package:client/core/navigation/app_navigation.dart';
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/account/presentation/pages/account_page.dart';
import 'package:client/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:client/features/auth/domain/entities/auth_context.dart';
import 'package:client/features/auth/presentation/pages/auth_screen.dart';
import 'package:client/features/explore/presentation/pages/explore_page.dart';
import 'package:client/features/staff_portal/presentation/pages/active_hikes_page.dart';
import 'package:client/features/staff_portal/presentation/pages/emergency_details_page.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

const _warden = {'uID': 5, 'name': 'Walter Warden', 'email': 'warden@hut.it', 'role': 'warden'};

Map<String, dynamic> _activeHike(int id, String hiker, {required bool overdue}) => {
  'hID': id,
  'hiker_name': hiker,
  'destination': 'Monte Rosa',
  'route': 'South ridge',
  'departure_time': '2026-12-01 08:00',
  'expected_return': '2026-12-01 14:00',
  'overdue': overdue,
  'waypoints': <Map<String, dynamic>>[],
};

class WardenApi extends FakeApi {
  Map<String, dynamic> emergency = {
    'hID': 7,
    'destination': 'Monte Rosa',
    'route': 'South ridge',
    'departure_time': '2026-12-01 08:00',
    'expected_return': '2026-12-01 14:00',
    'overdue': true,
    'hiker': {'uID': 2, 'name': 'Marco Bianchi', 'email': 'marco@mail.it', 'phone': '3332220000'},
    'waypoints': [
      {'position': 1, 'name': 'Blue lake'},
      {'position': 2, 'name': 'Old bridge'},
    ],
    'party_size': 3,
    'participants': [
      {'position': 1, 'name': 'Sara', 'phone': '3335550000'},
      {'position': 2, 'name': 'Luca'},
    ],
  };
  Object? emergencyError;
  ApiException? logoutError;

  @override
  Future<Map<String, dynamic>> hikeEmergencyDetails(int id) async {
    calls.add(Call('hikeEmergencyDetails', {'id': id}));
    if (emergencyError != null) throw emergencyError!;
    return emergency;
  }

  @override
  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String? notes,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) async {
    calls.add(Call('register', {
      'name': name,
      'notes': notes,
      'emergencyContactName': emergencyContactName,
      'emergencyContactPhone': emergencyContactPhone,
    }));
    return {'uID': 2, 'name': name, 'role': 'hiker'};
  }

  @override
  Future<List<Map<String, dynamic>>> hikeAlerts({int after = 0}) async => [];

  @override
  Future<void> logout() async {
    calls.add(Call('logout'));
    if (logoutError != null) throw logoutError!;
    user = null;
  }
}

class WardenAuth extends FakeAuthRepository {
  WardenAuth(this.api);

  final WardenApi api;

  @override
  Future<Map<String, dynamic>> signIn({required String email, required String password}) async =>
      api.user = _warden;
}

void main() {
  late WardenApi api;

  setUp(() {
    OverdueAlerts.instance.reset();
    api = WardenApi()
      ..activeHikes = [
        _activeHike(7, 'Marco Bianchi', overdue: true),
        _activeHike(8, 'Sara Verdi', overdue: false),
      ];
  });
  tearDown(OverdueAlerts.instance.reset);

  Future<void> pumpApp(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => HutInformation.asset);
    await tester.pumpWidget(MaterialApp(navigatorKey: AppNavigation.navigatorKey, home: page));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openActiveHikes(WidgetTester tester, {bool isWarden = true}) => pumpApp(
    tester,
    ActiveHikesPage(authRepository: WardenAuth(api), api: api, isWarden: isWarden),
  );

  Future<void> openDetails(WidgetTester tester) =>
      pumpApp(tester, EmergencyDetailsPage(api: api, hikeId: 7));

  Finder inSection(String name, Finder finder) =>
      find.descendant(of: find.byKey(ValueKey('emergency-$name-section')), matching: finder);

  group('Active hikes', () {
    testWidgets('the warden opens the details of an overdue hike and comes back', (tester) async {
      await openActiveHikes(tester);
      await tap(tester, find.text('View emergency details'));
      expect(find.text('EMERGENCY DETAILS'), findsOneWidget);
      expect(api.called('hikeEmergencyDetails').single.args, {'id': 7});

      await tap(tester, find.byType(BackButton));
      expect(find.text('ACTIVE HIKES'), findsOneWidget);
      expect(api.called('listActiveHikes'), hasLength(2));
    });

    testWidgets('the details are offered only for overdue hikes', (tester) async {
      await openActiveHikes(tester);
      expect(find.byKey(const ValueKey('view-emergency-details-7')), findsOneWidget);
      expect(find.byKey(const ValueKey('view-emergency-details-8')), findsNothing);
      expect(find.text('OVERDUE'), findsOneWidget);
    });

    testWidgets('an employee who is not the warden is not offered the details', (tester) async {
      await openActiveHikes(tester, isWarden: false);
      expect(find.text('OVERDUE'), findsOneWidget);
      expect(find.text('View emergency details'), findsNothing);
    });
  });

  group('Emergency details', () {
    testWidgets('show the route, the party and how to contact the hiker', (tester) async {
      await openDetails(tester);
      expect(find.text('Expected return 01/12/2026 14:00'), findsOneWidget);
      for (final text in ['Marco Bianchi', '3332220000', 'marco@mail.it']) {
        expect(inSection('contact', find.text(text)), findsOneWidget);
      }
      for (final text in [
        'Monte Rosa', 'South ridge', '01/12/2026 08:00', '01/12/2026 14:00', '1. Blue lake', '2. Old bridge',
      ]) {
        expect(inSection('route', find.text(text)), findsOneWidget);
      }
      for (final text in ['3', '1. Sara', '3335550000', '2. Luca', 'Phone not provided']) {
        expect(inSection('party', find.text(text)), findsOneWidget);
      }
    });

    testWidgets('show the notes and the emergency contact of the hiker', (tester) async {
      api.emergency = {
        ...api.emergency,
        'hiker': {...api.emergency['hiker'] as Map<String, dynamic>, 'notes': 'Mountain guide'},
        'emergency_contact': {'name': 'Giulia Bianchi', 'phone': '3339990000'},
      };
      await openDetails(tester);
      expect(inSection('contact', find.text('Mountain guide')), findsOneWidget);
      expect(inSection('person', find.text('Giulia Bianchi')), findsOneWidget);
      expect(inSection('person', find.text('3339990000')), findsOneWidget);
    });

    testWidgets('say which information was not given', (tester) async {
      api.emergency = {
        ...api.emergency,
        'hiker': {'uID': 2, 'name': 'Marco Bianchi', 'email': 'marco@mail.it', 'phone': null},
        'waypoints': <Map<String, dynamic>>[],
        'party_size': null,
        'participants': <Map<String, dynamic>>[],
      };
      await openDetails(tester);
      expect(inSection('contact', find.text('Not provided')), findsOneWidget);
      expect(inSection('contact', find.text('Notes')), findsNothing);
      expect(inSection('person', find.text('No emergency contact provided')), findsOneWidget);
      expect(inSection('route', find.text('No waypoints recorded')), findsOneWidget);
      expect(inSection('party', find.text('Not specified')), findsOneWidget);
      expect(inSection('party', find.text('No additional participants listed')), findsOneWidget);
    });

    testWidgets('are no longer shown if the hiker returns in the meantime', (tester) async {
      await openActiveHikes(tester);
      await tap(tester, find.text('View emergency details'));
      const message = 'Emergency details are only available for overdue hikes';
      api.emergencyError = const ApiException(409, 'CONFLICT', message);
      await tap(tester, find.byTooltip('Refresh'));
      expect(find.text(message), findsOneWidget);
      expect(find.text('3332220000'), findsNothing);
      expect(find.text('Retry'), findsNothing);

      await tap(tester, find.text('Back'));
      expect(find.text('ACTIVE HIKES'), findsOneWidget);
    });

    testWidgets('are refused to who is not the warden, without offering a retry', (tester) async {
      api.emergencyError = const ApiException(403, 'FORBIDDEN', 'Warden required');
      await openDetails(tester);
      expect(find.text('Back'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.byKey(const ValueKey('emergency-contact-section')), findsNothing);
    });

    testWidgets('can be requested again after an error', (tester) async {
      api.emergencyError = const ApiException(404, 'NOT_FOUND', 'technical');
      await openDetails(tester);
      expect(find.text('Hike not found.'), findsOneWidget);

      api.emergencyError = Exception('offline');
      await tap(tester, find.text('Retry'));
      expect(find.textContaining('offline'), findsNothing);

      api.emergencyError = null;
      await tap(tester, find.text('Retry'));
      expect(inSection('contact', find.text('Marco Bianchi')), findsOneWidget);
    });
  });

  group('Hiker registration', () {
    Finder field(String hint) => find.widgetWithText(TextFormField, hint);
    final notes = field('e.g. Registered mountain guide');
    final contactName = field('Anna Rostova');
    final contactPhone = field('+43 664 7654321');

    Future<void> openForm(WidgetTester tester) async {
      await pumpApp(
        tester,
        AuthScreen(authContext: AuthContext.tableReservation, authRepository: AuthRepositoryImpl(api)),
      );
      await tester.enterText(field('Elena Rostova'), 'Marco Bianchi');
      await tester.enterText(field('elena.rostova@alps.org'), 'marco@mail.it');
      await tester.enterText(field('+43 664 1234567'), '3332220000');
      await tester.enterText(field('••••••••••••'), 'password123');
    }

    Future<void> submit(WidgetTester tester) => tap(tester, find.text('Create Account & Continue Booking'));

    testWidgets('sends the notes and the emergency contact', (tester) async {
      await openForm(tester);
      await tester.enterText(notes, 'Mountain guide');
      await tester.enterText(contactName, ' Giulia Bianchi ');
      await tester.enterText(contactPhone, '3339990000');
      await submit(tester);
      expect(api.called('register').single.args, {
        'name': 'Marco Bianchi',
        'notes': 'Mountain guide',
        'emergencyContactName': 'Giulia Bianchi',
        'emergencyContactPhone': '3339990000',
      });
    });

    testWidgets('does not require them', (tester) async {
      await openForm(tester);
      await submit(tester);
      expect(api.called('register').single.args, {
        'name': 'Marco Bianchi',
        'notes': null,
        'emergencyContactName': null,
        'emergencyContactPhone': null,
      });
    });

    testWidgets('asks for the missing half of the emergency contact', (tester) async {
      await openForm(tester);
      await tester.enterText(contactName, 'Giulia Bianchi');
      await submit(tester);
      expect(find.text('Add the phone of your emergency contact'), findsOneWidget);

      await tester.enterText(contactName, '');
      await tester.enterText(contactPhone, '3339990000');
      await submit(tester);
      expect(find.text('Add the name of your emergency contact'), findsOneWidget);
      expect(api.called('register'), isEmpty);
    });

    testWidgets('refuses notes that are too long', (tester) async {
      await openForm(tester);
      await tester.enterText(notes, 'x' * 501);
      await submit(tester);
      expect(find.text('Notes must be at most 500 characters'), findsOneWidget);
      expect(api.called('register'), isEmpty);
    });
  });

  group('Warden session', () {
    Future<void> openHome(WidgetTester tester) =>
        pumpApp(tester, ExplorePage(authRepository: WardenAuth(api), api: api));

    testWidgets('after signing in the warden finds the overdue hikes', (tester) async {
      await openHome(tester);
      await tap(tester, find.text('Log In'));
      await tester.enterText(find.widgetWithText(TextFormField, 'hiker@domain.com'), 'warden@hut.it');
      await tester.enterText(find.widgetWithText(TextFormField, '••••••••••••'), 'password123');
      await tap(tester, find.widgetWithText(ElevatedButton, 'Sign In'));
      expect(find.text('View emergency details'), findsOneWidget);
    });

    testWidgets('an open session is restored, with the account and the logout', (tester) async {
      api.user = _warden;
      await openHome(tester);
      expect(find.text('View emergency details'), findsOneWidget);

      await tap(tester, find.text('Account'));
      expect(find.text('WARDEN ACCOUNT'), findsOneWidget);
      expect(find.text('HUT WARDEN'), findsOneWidget);
      expect(find.text('warden@hut.it'), findsOneWidget);

      await tap(tester, find.text('Active Hikes'));
      expect(find.text('View emergency details'), findsOneWidget);

      await tap(tester, find.text('Account'));
      await tester.tap(find.text('LOG OUT'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(api.called('logout'), hasLength(1));
      expect(find.text('Log In'), findsOneWidget);
    });
  });

  group('Account', () {
    for (final (role, title, badge) in [
      ('employee', 'STAFF ACCOUNT', 'HUT STAFF'),
      ('hiker', 'HIKER ACCOUNT', 'REGISTERED HIKER'),
    ]) {
      testWidgets('is not shown as a warden account to: $role', (tester) async {
        api.user = {'name': 'Elena Rossi', 'email': 'elena@hut.it', 'phone': '3331110000', 'role': role};
        await pumpApp(tester, AccountPage(api: api));
        expect(find.text(title), findsOneWidget);
        expect(find.text(badge), findsOneWidget);
        expect(find.textContaining('WARDEN'), findsNothing);
      });
    }

    testWidgets('an employee goes from the active hikes to the account and back', (tester) async {
      api.user = {..._warden, 'role': 'employee'};
      await openActiveHikes(tester, isWarden: false);
      await tap(tester, find.text('Account'));
      expect(find.text('STAFF ACCOUNT'), findsOneWidget);
      await tap(tester, find.text('Active Hikes'));
      expect(find.text('ACTIVE HIKES'), findsOneWidget);
      expect(find.text('View emergency details'), findsNothing);
    });

    testWidgets('shows an error if the logout fails', (tester) async {
      api
        ..user = _warden
        ..logoutError = const ApiException(500, 'INTERNAL', 'Logout failed');
      await pumpApp(tester, AccountPage(api: api));
      await tap(tester, find.text('LOG OUT'));
      expect(find.text('Logout failed'), findsOneWidget);
    });
  });
}
