import 'dart:async';

import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/hike_registration/presentation/widgets/my_hikes_section.dart';
import 'package:client/features/hike_registration/presentation/widgets/my_hike_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class HikeApi extends Fake implements MountainHutApi {
  List<Map<String, dynamic>> rows = [];
  Object? loadError;
  Object? saveError;
  Completer<Map<String, dynamic>>? saveGate;
  Completer<List<Map<String, dynamic>>>? loadGate;
  final saved = <int>[];
  int loads = 0;
  @override
  Future<List<Map<String, dynamic>>> myOpenHikes() async {
    loads++;
    if (loadGate != null) return loadGate!.future;
    if (loadError != null) throw loadError!;
    return List.of(rows);
  }

  @override
  Future<Map<String, dynamic>> confirmSafeArrival(int id) async {
    saved.add(id);
    if (saveGate != null) return saveGate!.future;
    if (saveError != null) throw saveError!;
    return {'hID': id};
  }
}

Map<String, dynamic> hike({Object? id = 1, bool future = false}) => {
  'hID': id,
  'destination': 'Lake',
  'route': 'East ridge',
  'departure_time': future ? '2099-12-01 09:00' : '2000-12-01 09:00',
  'expected_return': '2099-12-01 17:00',
  'waypoints': [
    {'name': 'Pass'},
    {'name': 'Bridge'},
  ],
  'participants': [
    {'name': 'Marco'},
    {'name': 'Sara'},
  ],
  'party_size': 2,
};
Future<void> showSection(
  WidgetTester tester,
  HikeApi api, {
  int token = 0,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: MyHikesSection(api: api, refreshToken: token),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders details and dismisses arrival without submitting', (
    tester,
  ) async {
    final api = HikeApi()..rows = [hike()];
    await showSection(tester, api);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('East ridge'), findsOneWidget);
    expect(find.text('1. Pass'), findsOneWidget);
    expect(find.text('Marco'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MyHikeCard),
        matching: find.byIcon(Icons.person_outline),
      ),
      findsNWidgets(2),
    );
    await tapText(tester, 'Confirm Safe Arrival');
    expect(find.text('Confirm safe arrival?'), findsOneWidget);
    expect(api.saved, isEmpty);
    await tapText(tester, 'Keep Open');
    expect(api.saved, isEmpty);
    expect(find.text('Lake'), findsOneWidget);
  });
  for (final upcoming in [false, true]) {
    testWidgets('submits and removes hike, upcoming=$upcoming', (tester) async {
      final api = HikeApi()..rows = [hike(future: upcoming)];
      await showSection(tester, api);
      await tapText(tester, upcoming ? 'Cancel Hike' : 'Confirm Safe Arrival');
      expect(
        find.text(upcoming ? 'Cancel this hike?' : 'Confirm safe arrival?'),
        findsOneWidget,
      );
      await tapText(tester, upcoming ? 'Cancel Hike' : 'Confirm');
      expect(api.saved, [1]);
      expect(find.text('No open hikes.'), findsOneWidget);
      expect(
        find.text(
          upcoming
              ? 'Your hike has been cancelled.'
              : 'Your safe arrival has been confirmed.',
        ),
        findsOneWidget,
      );
    });
    testWidgets('retains hike on generic save failure, upcoming=$upcoming', (
      tester,
    ) async {
      final api = HikeApi()
        ..rows = [hike(future: upcoming)]
        ..saveError = StateError('secret');
      await showSection(tester, api);
      await tapText(tester, upcoming ? 'Cancel Hike' : 'Confirm Safe Arrival');
      await tapText(tester, upcoming ? 'Cancel Hike' : 'Confirm');
      expect(find.text('Lake'), findsOneWidget);
      expect(
        find.text(
          upcoming
              ? "We couldn't cancel this hike. Please try again."
              : "We couldn't confirm your safe arrival. Please try again.",
        ),
        findsOneWidget,
      );
    });
  }
  testWidgets('keeps upcoming hike when cancellation is dismissed', (
    tester,
  ) async {
    final api = HikeApi()..rows = [hike(future: true)];
    await showSection(tester, api);
    await tapText(tester, 'Cancel Hike');
    await tapText(tester, 'Keep Hike');
    expect(api.saved, isEmpty);
  });
  testWidgets('disables actions during save and recovers after a failure', (
    tester,
  ) async {
    final api = HikeApi()
      ..rows = [hike()]
      ..saveGate = Completer();
    await showSection(tester, api);
    await tapText(tester, 'Confirm Safe Arrival');
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Please wait…'), findsOneWidget);
    final refreshButton = find.widgetWithIcon(
      IconButton,
      Icons.refresh,
    );

    expect(
      tester.widget<IconButton>(refreshButton).onPressed,
      isNull,
    );
    api.saveGate!.completeError(
      const ApiException(404, 'NOT_FOUND', 'technical'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lake'), findsOneWidget);
    expect(
      find.textContaining('This hike could not be found.'),
      findsOneWidget,
    );
    expect(find.text('Confirm Safe Arrival'), findsOneWidget);
  });
  testWidgets('retries initial load and refreshes on token changes', (
    tester,
  ) async {
    final api = HikeApi()..loadError = StateError('secret');
    await showSection(tester, api);
    expect(
      find.text("We couldn't load your hikes. Please try again."),
      findsOneWidget,
    );
    api.loadError = null;
    api.rows = [hike()];
    await tapText(tester, 'Retry');
    expect(find.text('Lake'), findsOneWidget);
    api.rows = [];
    await showSection(tester, api, token: 1);
    expect(find.text('No open hikes.'), findsOneWidget);
    expect(api.loads, 3);
  });
  testWidgets('keeps cards when a refresh fails', (tester) async {
    final api = HikeApi()..rows = [hike()];
    await showSection(tester, api);
    api.loadError = StateError('secret');
    await tester.tap(find.byTooltip('Refresh hikes'));
    await tester.pumpAndSettle();
    expect(find.text('Lake'), findsOneWidget);
    expect(
      find.text("We couldn't load your hikes. Please try again."),
      findsOneWidget,
    );
  });
  for (final id in ['1', double.infinity, 1.5, 0]) {
    testWidgets('rejects malformed hike ID $id', (tester) async {
      final api = HikeApi()..rows = [hike(id: id)];
      await showSection(tester, api);
      await tapText(tester, 'Confirm Safe Arrival');
      expect(api.saved, isEmpty);
      expect(
        find.textContaining("We couldn't identify this hike."),
        findsOneWidget,
      );
    });
  }
  testWidgets('ignores stale load results', (tester) async {
    final gate = Completer<List<Map<String, dynamic>>>();
    final api = HikeApi()..loadGate = gate;
    await showSection(tester, api);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    api.loadGate = null;
    api.rows = [hike()];
    await showSection(tester, api, token: 1);
    gate.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('Lake'), findsOneWidget);
  });
  testWidgets('ignores load errors after disposal', (tester) async {
    final gate = Completer<List<Map<String, dynamic>>>();
    final api = HikeApi()..loadGate = gate;
    await showSection(tester, api);
    await tester.pumpWidget(const SizedBox());
    gate.completeError(StateError('late'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('ignores stale load failures after a successful refresh', (
    tester,
  ) async {
    final gate = Completer<List<Map<String, dynamic>>>();
    final api = HikeApi()..loadGate = gate;
    await showSection(tester, api);
    api.loadGate = null;
    api.rows = [hike()];
    await showSection(tester, api, token: 1);
    gate.completeError(StateError('late'));
    await tester.pumpAndSettle();
    expect(find.text('Lake'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
  testWidgets('handles missing destination and departure', (tester) async {
    final row = hike()
      ..remove('departure_time')
      ..remove('destination');
    final api = HikeApi()..rows = [row];
    await showSection(tester, api);
    await tapText(tester, 'Confirm Safe Arrival');
    expect(find.textContaining('finished your hike and'), findsOneWidget);
  });
  testWidgets('derives party size from participant names', (tester) async {
    final row = hike()..remove('party_size');
    final api = HikeApi()..rows = [row];
    await showSection(tester, api);
    expect(find.text('PARTY MEMBERS · 2'), findsOneWidget);
  });
  testWidgets('shows a known size with no details or a partial list', (tester) async {
    final row = hike()
      ..['party_size'] = 5
      ..['participants'] = <Map<String, dynamic>>[];
    final api = HikeApi()..rows = [row];
    await showSection(tester, api);
    expect(find.text('PARTY MEMBERS · 5'), findsOneWidget);
    expect(find.text('No member details provided'), findsOneWidget);

    row['participants'] = [{'name': 'Sara', 'phone': '123'}];
    await showSection(tester, api, token: 1);
    expect(find.text('1 of 5 listed'), findsOneWidget);
    expect(find.text('Sara · 123'), findsOneWidget);
  });
  testWidgets('handles optional fields and disables upcoming action', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MyHikeCard(
            hike: {
              'destination': ' ',
              'route': 3,
              'departure_time': 'invalid',
              'waypoints': [
                null,
                {'name': ' '},
                {'name': 1},
              ],
              'participants': 'invalid',
              'party_size': 0,
            },
            upcoming: true,
            busy: true,
            actionEnabled: false,
            onAction: () => fail('disabled'),
          ),
        ),
      ),
    );
    expect(find.text('Untitled hike'), findsOneWidget);
    expect(find.text('Please wait…'), findsOneWidget);
    expect(find.text('ROUTE DESCRIPTION'), findsNothing);
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
  });
}
