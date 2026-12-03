// MH-23 Register party members — E2E (real app + real backend)
// As a hiker I want to provide the number and details of the people in my party,
// so that the hut knows who is taking part in the hike.
// The party size may be omitted, and the details may cover only some of the members.
//
// The staff see a hike in Active Hikes only once its departure time has passed, and the
// server refuses departures in the past. All hikes therefore start at the same time T0,
// a few minutes after the start of the file, and the staff tests wait for T0 once.
import 'dart:math';

import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/hike_registration/presentation/widgets/my_hike_card.dart';
import 'package:client/features/staff_portal/presentation/widgets/active_hikes_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers/e2e.dart';

final _tag = Random().nextInt(1 << 20).toRadixString(36);
final _formHike = 'Party Lake $_tag';
final _refusedHike = 'Refused Col $_tag';
final _sizeOnlyHike = 'Size Peak $_tag';
final _noPartyHike = 'Solo Pass $_tag';

String _at(DateTime t) => '${ymd(t)} ${two(t.hour)}:${two(t.minute)}';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late DateTime t0;
  late Hiker marco;
  late Hiker anna;
  late int sizeOnlyHikeId;

  Map<String, dynamic> hikeAt(String destination, {Map<String, dynamic> party = const {}}) => {
        'destination': destination,
        'route': 'via the east ridge',
        'departure_time': _at(t0),
        'expected_return': _at(t0.add(const Duration(hours: 6))),
        ...party,
      };

  setUpAll(() async {
    await checkBackend();
    final now = DateTime.now();
    t0 = DateTime(now.year, now.month, now.day, now.hour, now.minute + 3);
    marco = await newHiker('Marco $_tag');
    anna = await newHiker('Anna $_tag');

    sizeOnlyHikeId = await asUser(anna.email, (api) async {
      final hike = await api.registerHike(hikeAt(_sizeOnlyHike, party: {'party_size': 3}));
      return (hike['hID'] as num).toInt();
    });
    await asUser(anna.email, (api) => api.registerHike(hikeAt(_noPartyHike)));
  });

  Future<void> waitUntil(WidgetTester tester, DateTime moment) async {
    final end = moment.add(const Duration(seconds: 3));
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(seconds: 1));
      await tester.pump();
    }
  }

  Future<void> openForm(WidgetTester tester) async {
    await launchApp(tester);
    await signInFromNavigation(tester, marco.email);
    await tap(tester, find.text('Hikes'));
    await tap(tester, find.text('Register a Planned Hike'));
    await waitFor(tester, find.text('Register a Hike'));
  }

  Future<void> addMember(WidgetTester tester, String name, [String? phone]) async {
    await tap(tester, find.text('Add Party Member'));
    await tester.enterText(fieldWithHint('Party member name').last, name);
    if (phone != null) await tester.enterText(fieldWithHint('Phone (optional)').last, phone);
    await tester.pumpAndSettle();
  }

  Future<List<Map<String, dynamic>>> hikesOf(Hiker hiker, String destination) async =>
      (await asUser(hiker.email, (api) => api.myOpenHikes())).where((h) => h['destination'] == destination).toList();

  Finder inDialog(Finder finder) => find.descendant(of: find.byType(AlertDialog), matching: finder);

  Future<void> openPartyOf(WidgetTester tester, String destination) async {
    final inList = find.descendant(of: find.byType(ActiveHikesSection), matching: find.text(destination));
    await tester.scrollUntilVisible(inList, 300,
        scrollable: find.descendant(of: find.byType(ActiveHikesSection), matching: find.byType(Scrollable)).first);
    final card = find.ancestor(of: inList, matching: find.byType(Card));
    await tap(tester, find.descendant(of: card, matching: find.text('View party')));
    await waitFor(tester, inDialog(find.textContaining('PARTY MEMBERS')));
  }

  Future<void> openActiveHikes(WidgetTester tester) async {
    await waitUntil(tester, t0);
    await launchApp(tester);
    await signInFromNavigation(tester, staffEmail);
    await tap(tester, find.text('Dining'));
    await tap(tester, find.text('Active Hikes'));
    await waitUntilGone(tester, find.byType(CircularProgressIndicator));
  }

  testWidgets('MH-23: a hiker registers the party size and only some of the members', (tester) async {
    await openForm(tester);
    await type(tester, fieldWithHint('e.g. Monte Viso Base'), _formHike);
    await type(tester, fieldWithHint('e.g. via the Chiaretto lake'), 'via the Chiaretto lake');
    await tap(tester, find.ancestor(of: find.byIcon(Icons.schedule), matching: find.byType(InkWell)).first);
    await typeInDatePicker(tester, t0);
    await typeInTimePicker(tester, t0.hour, t0.minute);
    await type(tester, fieldWithHint('Number of hikers'), '4');
    await addMember(tester, 'Sara Verdi', '3331112222');
    await addMember(tester, 'Luca Neri');
    expect(DateTime.now().isBefore(t0), isTrue, reason: 'the form must be sent before the departure time');

    await tap(tester, find.text('Register Hike'));
    await waitFor(tester, find.text('Hike Registered'));
    expect(find.text('PARTY MEMBERS · 4'), findsOneWidget);
    expect(find.text('2 of 4 listed'), findsOneWidget);
    expect(find.text('Sara Verdi · 3331112222'), findsOneWidget);
    expect(find.text('Luca Neri'), findsOneWidget);

    final saved = (await hikesOf(marco, _formHike)).single;
    expect(saved['party_size'], 4);
    expect(saved['participants'], [
      {'position': 1, 'name': 'Sara Verdi', 'phone': '3331112222'},
      {'position': 2, 'name': 'Luca Neri'},
    ]);
  });

  testWidgets('MH-23: a party size smaller than the listed members is refused and nothing is saved',
      (tester) async {
    await openForm(tester);
    await type(tester, fieldWithHint('e.g. Monte Viso Base'), _refusedHike);
    await type(tester, fieldWithHint('e.g. via the Chiaretto lake'), 'via the Chiaretto lake');
    await type(tester, fieldWithHint('Number of hikers'), '1');
    await addMember(tester, 'Sara Verdi');
    await addMember(tester, 'Luca Neri');

    await tap(tester, find.text('Register Hike'));
    expect(find.text('Party size cannot be smaller than the number of listed members.'), findsWidgets);
    expect(find.text('Hike Registered'), findsNothing);
    expect(await hikesOf(marco, _refusedHike), isEmpty);
  });

  testWidgets('MH-23: the hiker sees the registered party in My Hikes', (tester) async {
    await launchApp(tester);
    await signInFromNavigation(tester, marco.email);
    await tap(tester, find.text('Hikes'));
    await waitFor(tester, find.text(_formHike));

    final card = find.ancestor(of: find.text(_formHike), matching: find.byType(MyHikeCard));
    for (final text in ['PARTY MEMBERS · 4', '2 of 4 listed', 'Sara Verdi · 3331112222', 'Luca Neri']) {
      expect(find.descendant(of: card, matching: find.text(text)), findsOneWidget, reason: text);
    }
  });

  testWidgets('MH-23: the hut sees who is taking part in an active hike', (tester) async {
    await openActiveHikes(tester);
    await openPartyOf(tester, _formHike);

    expect(inDialog(find.text('Party of Marco $_tag')), findsOneWidget);
    expect(inDialog(find.text('PARTY MEMBERS · 4')), findsOneWidget);
    expect(inDialog(find.text('2 of 4 listed')), findsOneWidget);
    expect(inDialog(find.text('Sara Verdi · 3331112222')), findsOneWidget);
    expect(inDialog(find.text('Luca Neri')), findsOneWidget);

    await tap(tester, inDialog(find.text('Close')));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('MH-23: the hut sees when only the size, or nothing, was given about the party', (tester) async {
    await openActiveHikes(tester);

    await openPartyOf(tester, _sizeOnlyHike);
    expect(inDialog(find.text('PARTY MEMBERS · 3')), findsOneWidget);
    expect(inDialog(find.text('No member details provided')), findsOneWidget);
    await tap(tester, inDialog(find.text('Close')));

    await openPartyOf(tester, _noPartyHike);
    expect(inDialog(find.text('Not specified')), findsOneWidget);
  });

  testWidgets('MH-23: another hiker cannot read the party of a hike', (tester) async {
    await expectLater(
      asUser(marco.email, (api) => api.hikeDetails(sizeOnlyHikeId)),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
    );
  });
}
