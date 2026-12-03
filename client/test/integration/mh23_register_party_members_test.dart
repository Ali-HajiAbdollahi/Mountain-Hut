// MH-23 Register party members — integration tests (HikeRegistrationPage, MyHikeCard, ActiveHikesSection, fake API)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/hike_registration/presentation/pages/hike_registration_page.dart';
import 'package:client/features/hike_registration/presentation/widgets/my_hike_card.dart';
import 'package:client/features/staff_portal/presentation/widgets/active_hikes_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

const _destinationHint = 'e.g. Monte Viso Base';
const _routeHint = 'e.g. via the Chiaretto lake';

Map<String, dynamic> _hike({
  int hID = 1,
  String hiker = 'Marco Bianchi',
  Object? partySize,
  List<Map<String, dynamic>>? participants,
}) =>
    {
      'hID': hID,
      'hiker_name': hiker,
      'destination': 'Chiaretto Lake',
      'route': 'via the east ridge',
      'departure_time': '2000-12-01 09:00',
      'expected_return': '2099-12-01 17:30',
      'waypoints': [],
      'party_size': partySize,
      'participants': ?participants,
    };

void main() {
  late FakeApi api;

  setUp(() {
    api = FakeApi()..slots = [];
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String hint) => find.widgetWithText(TextFormField, hint);

  group('Registering the party with the hike', () {
    Future<void> openForm(WidgetTester tester) async {
      await pumpPage(tester, HikeRegistrationPage(api: api));
      await tester.enterText(field(_destinationHint), 'Chiaretto Lake');
      await tester.enterText(field(_routeHint), 'via the east ridge');
      await tester.pump();
    }

    Map<String, dynamic> sentHike() => api.called('registerHike').single.args['hike']! as Map<String, dynamic>;

    testWidgets('sends size with a partial list and shows the returned details', (tester) async {
      await openForm(tester);
      await tester.enterText(field('Number of hikers'), '5');
      await tap(tester, find.text('Add Party Member'));
      await tester.enterText(field('Party member name'), ' Sara ');
      await tester.enterText(field('Phone (optional)'), ' 123 ');
      await tap(tester, find.text('Register Hike'));

      expect(sentHike()['party_size'], 5);
      expect(sentHike()['participants'], [{'name': 'Sara', 'phone': '123'}]);
      expect(find.text('PARTY MEMBERS · 5'), findsOneWidget);
      expect(find.text('1 of 5 listed'), findsOneWidget);
      expect(find.text('Sara · 123'), findsOneWidget);
    });

    testWidgets('accepts a size without member details', (tester) async {
      await openForm(tester);
      await tester.enterText(field('Number of hikers'), '5');
      await tap(tester, find.text('Register Hike'));

      expect(sentHike()['party_size'], 5);
      expect(sentHike(), isNot(contains('participants')));
      expect(find.text('No member details provided'), findsOneWidget);
    });

    testWidgets('accepts a hike with no information about the party', (tester) async {
      await openForm(tester);
      await tap(tester, find.text('Register Hike'));

      expect(sentHike(), isNot(contains('party_size')));
      expect(sentHike(), isNot(contains('participants')));
      expect(find.text('Not specified'), findsOneWidget);
    });

    testWidgets('a removed member is not sent', (tester) async {
      await openForm(tester);
      await tap(tester, find.text('Add Party Member'));
      await tester.enterText(field('Party member name'), 'Sara');
      await tap(tester, find.text('Add Party Member'));
      await tester.enterText(field('Party member name').last, 'Luca');
      await tap(tester, find.byTooltip('Remove party member').first);

      expect(field('Party member name'), findsOneWidget);
      await tap(tester, find.text('Register Hike'));
      expect(sentHike()['participants'], [{'name': 'Luca'}]);
    });

    testWidgets('rejects invalid size, too many names and a phone without a name', (tester) async {
      await openForm(tester);
      final size = field('Number of hikers');
      await tester.enterText(size, '101');
      await tap(tester, find.text('Register Hike'));
      expect(find.text('Enter a party size between 1 and 100.'), findsWidgets);
      expect(api.called('registerHike'), isEmpty);

      await tester.enterText(size, '1');
      await tap(tester, find.text('Add Party Member'));
      await tester.enterText(field('Party member name'), 'Sara');
      await tap(tester, find.text('Add Party Member'));
      await tester.enterText(field('Party member name').last, 'Luca');
      await tap(tester, find.text('Register Hike'));
      expect(find.text('Party size cannot be smaller than the number of listed members.'), findsWidgets);
      expect(api.called('registerHike'), isEmpty);

      await tester.enterText(size, '');
      await tester.enterText(field('Party member name').last, '');
      await tester.enterText(field('Phone (optional)').last, '123');
      await tap(tester, find.text('Register Hike'));
      expect(find.text('Please check the party member names and phone numbers.'), findsOneWidget);
      expect(api.called('registerHike'), isEmpty);

      await tester.enterText(field('Party member name').last, 'Luca');
      await tester.enterText(field('Phone (optional)').last, '1' * 51);
      await tap(tester, find.text('Register Hike'));
      expect(find.text('Please check the party member names and phone numbers.'), findsOneWidget);
      expect(api.called('registerHike'), isEmpty);
    });
  });

  group('The hiker sees the party in My Hikes', () {
    Future<void> showCard(WidgetTester tester, Map<String, dynamic> hike) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MyHikeCard(
                hike: hike,
                upcoming: false,
                busy: false,
                actionEnabled: true,
                onAction: () {},
              ),
            ),
          ),
        ));

    testWidgets('derives the party size from the participant names', (tester) async {
      await showCard(tester, _hike(participants: [{'name': 'Marco'}, {'name': 'Sara'}]));
      expect(find.text('PARTY MEMBERS · 2'), findsOneWidget);
      expect(find.text('Marco'), findsOneWidget);
      expect(find.text('Sara'), findsOneWidget);
    });

    testWidgets('shows a known size with no details or with a partial list', (tester) async {
      await showCard(tester, _hike(partySize: 5, participants: []));
      expect(find.text('PARTY MEMBERS · 5'), findsOneWidget);
      expect(find.text('No member details provided'), findsOneWidget);

      await showCard(tester, _hike(partySize: 5, participants: [{'name': 'Sara', 'phone': '123'}]));
      expect(find.text('1 of 5 listed'), findsOneWidget);
      expect(find.text('Sara · 123'), findsOneWidget);
    });
  });

  group('The hut sees the party of an active hike', () {
    Future<void> openActiveHikes(WidgetTester tester) =>
        pumpPage(tester, Scaffold(body: ActiveHikesSection(api: api)));

    Finder inDialog(Finder finder) => find.descendant(of: find.byType(AlertDialog), matching: finder);

    testWidgets('"View party" shows the members registered by the hiker', (tester) async {
      api.activeHikes = [_hike(hID: 7)];
      api.hikeDetailsById[7] = _hike(
        hID: 7,
        partySize: 3,
        participants: [{'position': 1, 'name': 'Sara', 'phone': '123'}, {'position': 2, 'name': 'Luca'}],
      );
      await openActiveHikes(tester);
      await tap(tester, find.text('View party'));

      expect(api.called('hikeDetails').single.args['id'], 7);
      expect(inDialog(find.text('Party of Marco Bianchi')), findsOneWidget);
      expect(inDialog(find.text('PARTY MEMBERS · 3')), findsOneWidget);
      expect(inDialog(find.text('2 of 3 listed')), findsOneWidget);
      expect(inDialog(find.text('Sara · 123')), findsOneWidget);
      expect(inDialog(find.text('Luca')), findsOneWidget);

      await tap(tester, inDialog(find.text('Close')));
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('each card opens the party of its own hike', (tester) async {
      api.activeHikes = [_hike(hID: 7), _hike(hID: 8, hiker: 'Anna Neri')];
      api.hikeDetailsById[7] = _hike(hID: 7, partySize: 2);
      api.hikeDetailsById[8] = _hike(hID: 8, hiker: 'Anna Neri', partySize: 4);
      await openActiveHikes(tester);
      await tap(tester, find.text('View party').last);

      expect(api.called('hikeDetails').single.args['id'], 8);
      expect(inDialog(find.text('Party of Anna Neri')), findsOneWidget);
      expect(inDialog(find.text('PARTY MEMBERS · 4')), findsOneWidget);
    });

    testWidgets('a known size without details and a hike without party information', (tester) async {
      api.activeHikes = [_hike(hID: 7), _hike(hID: 8, hiker: 'Anna Neri')];
      api.hikeDetailsById[7] = _hike(hID: 7, partySize: 4, participants: []);
      api.hikeDetailsById[8] = _hike(hID: 8, hiker: 'Anna Neri');
      await openActiveHikes(tester);

      await tap(tester, find.text('View party').first);
      expect(inDialog(find.text('No member details provided')), findsOneWidget);
      await tap(tester, inDialog(find.text('Close')));

      await tap(tester, find.text('View party').last);
      expect(inDialog(find.text('Not specified')), findsOneWidget);
    });

    testWidgets('a failed request shows the error and can be retried', (tester) async {
      api.activeHikes = [_hike(hID: 7)];
      api.hikeDetailsById[7] = _hike(hID: 7, participants: [{'position': 1, 'name': 'Sara'}]);
      api.hikeDetailsError = const ApiException(404, 'NOT_FOUND', 'Hike not found');
      await openActiveHikes(tester);
      await tap(tester, find.text('View party'));

      expect(inDialog(find.text('Hike not found')), findsOneWidget);
      api.hikeDetailsError = null;
      await tap(tester, inDialog(find.text('Retry')));

      expect(api.called('hikeDetails'), hasLength(2));
      expect(inDialog(find.text('Sara')), findsOneWidget);
    });

    testWidgets('a hike without an ID has no "View party" button', (tester) async {
      api.activeHikes = [_hike()..remove('hID')];
      await openActiveHikes(tester);
      expect(find.text('Marco Bianchi'), findsOneWidget);
      expect(find.text('View party'), findsNothing);
    });
  });
}
