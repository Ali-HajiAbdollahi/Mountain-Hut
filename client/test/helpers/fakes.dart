// Test doubles shared by the frontend tests: no backend and no network.
import 'dart:async';

import 'package:client/core/constants/hut_information.dart';
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/auth/domain/repositories/auth_repository.dart';
import 'package:client/features/booking/domain/entities/booking_allocation.dart';
import 'package:client/features/booking/domain/repositories/booking_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records every call as "method" plus its arguments.
class Call {
  Call(this.method, [this.args = const {}]);

  final String method;
  final Map<String, Object?> args;
}

/// Fake MountainHutApi: each method returns the configured answer, or throws
/// the configured ApiException. Methods not overridden throw UnimplementedError.
class FakeApi extends Fake implements MountainHutApi {
  final calls = <Call>[];

  Map<String, dynamic>? user; // null = no session (401)
  List<Map<String, dynamic>> slots = [];
  ApiException? slotsError;
  Map<String, dynamic> availability = {'available': false, 'allocation': []};
  ApiException? availabilityError;
  Map<String, dynamic> bookResponse = {};
  ApiException? bookError;
  List<Map<String, dynamic>> bookings = [];
  ApiException? bookingsError;
  ApiException? updateError;
  ApiException? cancelError;
  Map<String, dynamic> updateNotification = {'status': 'accepted'};

  /// Slots per date ('YYYY-MM-DD'); when a date is missing, [slots] is used.
  Map<String, List<Map<String, dynamic>>> slotsByDate = {};
  Map<String, dynamic> createdSlot = {'tsID': 99};
  ApiException? createSlotError;
  ApiException? defineTablesError;
  List<Map<String, dynamic>> hikers = [];
  ApiException? hikersError;
  Map<String, dynamic> staffBookingResponse = {'booking': {'bID': 12, 'reference': 'MH-12'}};
  ApiException? staffBookingError;
  int repeatedSlots = 3;
  ApiException? repeatWeekError;
  /// Errors for single target weeks ('YYYY-MM-DD' of the Monday), to copy some weeks and refuse others.
  Map<String, ApiException> repeatWeekErrorsByTarget = {};
  List<Map<String, dynamic>> recentMenuRows = [];
  ApiException? recentMenusError;
  ApiException? publishMenuError;
  Object? registerHikeError;
  Completer<void>? registerHikeGate;
  List<Map<String, dynamic>> activeHikes = [];
  Object? activeHikesError;
  Completer<void>? activeHikesGate;
  Map<int, Map<String, dynamic>> hikeDetailsById = {};
  Object? hikeDetailsError;

  Map<String, dynamic> slotDetails = {'tables': <Map<String, dynamic>>[]};
  Object? slotDetailsError;
  List<Map<String, dynamic>> staffBookings = [];
  Object? staffBookingsError;
  Object? updateStaffBookingError;

  Iterable<Call> called(String method) => calls.where((c) => c.method == method);

  @override
  Future<int> repeatWeek({required String sourceWeek, required String targetWeek}) async {
    calls.add(Call('repeatWeek', {'sourceWeek': sourceWeek, 'targetWeek': targetWeek}));
    if (repeatWeekError != null) throw repeatWeekError!;
    final targetError = repeatWeekErrorsByTarget[targetWeek];
    if (targetError != null) throw targetError;
    return repeatedSlots;
  }

  @override
  Future<List<Map<String, dynamic>>> recentMenus(String before) async {
    calls.add(Call('recentMenus', {'before': before}));
    if (recentMenusError != null) throw recentMenusError!;
    return [...recentMenuRows];
  }

  @override
  Future<Map<String, dynamic>> publishSlotMenu(int slotId, String menu) async {
    calls.add(Call('publishSlotMenu', {'slotId': slotId, 'menu': menu}));
    if (publishMenuError != null) throw publishMenuError!;
    return {'tsID': slotId, 'menu': menu};
  }

  @override
  Future<Map<String, dynamic>> registerHike(Map<String, dynamic> hike) async {
    calls.add(Call('registerHike', {'hike': hike}));
    if (registerHikeGate != null) await registerHikeGate!.future;
    if (registerHikeError != null) throw registerHikeError!;
    return {'hID': 1, ...hike, 'returned_at': null, 'waypoints': hike['waypoints'] ?? []};
  }

  @override
  Future<List<Map<String, dynamic>>> listActiveHikes() async {
    calls.add(Call('listActiveHikes'));
    if (activeHikesGate != null) await activeHikesGate!.future;
    if (activeHikesError != null) throw activeHikesError!;
    return [...activeHikes];
  }

  @override
  Future<Map<String, dynamic>> hikeDetails(int id) async {
    calls.add(Call('hikeDetails', {'id': id}));
    if (hikeDetailsError != null) throw hikeDetailsError!;
    final hike = hikeDetailsById[id];
    if (hike == null) throw const ApiException(404, 'NOT_FOUND', 'Hike not found');
    return hike;
  }

  @override
  Future<Map<String, dynamic>> currentUser() async {
    calls.add(Call('currentUser'));
    if (user == null) {
      throw const ApiException(401, 'UNAUTHENTICATED', 'Login required');
    }
    return user!;
  }

  @override
  Future<List<Map<String, dynamic>>> listSlots(String date) async {
    calls.add(Call('listSlots', {'date': date}));
    if (slotsError != null) throw slotsError!;
    return slotsByDate[date] ?? slots;
  }

  @override
  Future<Map<String, dynamic>> createSlot({
    required String startTime,
    required String endTime,
    List<Map<String, dynamic>>? tables,
    int? copyFromTsId,
  }) async {
    calls.add(Call('createSlot', {
      'startTime': startTime,
      'endTime': endTime,
      'tables': tables,
      'copyFromTsId': copyFromTsId,
    }));
    if (createSlotError != null) throw createSlotError!;
    return createdSlot;
  }

  @override
  Future<Map<String, dynamic>> defineTables(
    int slotId, {
    List<Map<String, dynamic>>? tables,
    int? copyFromTsId,
  }) async {
    calls.add(Call('defineTables', {'slotId': slotId, 'tables': tables, 'copyFromTsId': copyFromTsId}));
    if (defineTablesError != null) throw defineTablesError!;
    return {'tsID': slotId};
  }

  @override
  Future<List<Map<String, dynamic>>> searchHikers(String query) async {
    calls.add(Call('searchHikers', {'query': query}));
    if (hikersError != null) throw hikersError!;
    return hikers;
  }

  @override
  Future<Map<String, dynamic>> createStaffBooking({
    required Map<String, dynamic> hiker,
    required int slotId,
    required int people,
    List<Map<String, dynamic>> requirements = const [],
  }) async {
    calls.add(Call('createStaffBooking',
        {'hiker': hiker, 'slotId': slotId, 'people': people, 'requirements': requirements}));
    if (staffBookingError != null) throw staffBookingError!;
    return staffBookingResponse;
  }

  @override
  Future<Map<String, dynamic>> getSlot(int id) async {
    calls.add(Call('getSlot', {'id': id}));
    if (slotDetailsError != null) throw slotDetailsError!;
    return slotDetails;
  }

  @override
  Future<List<Map<String, dynamic>>> listStaffBookings({required String date}) async {
    calls.add(Call('listStaffBookings', {'date': date}));
    if (staffBookingsError != null) throw staffBookingsError!;
    return [...staffBookings];
  }

  @override
  Future<Map<String, dynamic>> updateStaffBooking(
    int id, {
    int? people,
    List<Map<String, dynamic>>? requirements,
    List<Map<String, dynamic>>? tables,
  }) async {
    calls.add(Call('updateStaffBooking',
        {'id': id, 'people': people, 'requirements': requirements, 'tables': tables}));
    if (updateStaffBookingError != null) throw updateStaffBookingError!;
    return {'booking': {}, 'notification': updateNotification};
  }

  @override
  Future<Map<String, dynamic>> checkAvailability({
    required String date,
    required String time,
    required int partySize,
  }) async {
    calls.add(Call('checkAvailability', {'date': date, 'time': time, 'partySize': partySize}));
    if (availabilityError != null) throw availabilityError!;
    return availability;
  }

  @override
  Future<Map<String, dynamic>> book({
    required int slotId,
    required int people,
    List<Map<String, dynamic>> requirements = const [],
  }) async {
    calls.add(Call('book', {'slotId': slotId, 'people': people, 'requirements': requirements}));
    if (bookError != null) throw bookError!;
    return bookResponse;
  }

  @override
  Future<List<Map<String, dynamic>>> myBookings() async {
    calls.add(Call('myBookings'));
    if (bookingsError != null) throw bookingsError!;
    return [...bookings];
  }

  @override
  Future<Map<String, dynamic>> updateBooking(
    int id, {
    int? slotId,
    int? people,
    List<Map<String, dynamic>>? requirements,
  }) async {
    calls.add(Call('updateBooking',
        {'id': id, 'slotId': slotId, 'people': people, 'requirements': requirements}));
    if (updateError != null) throw updateError!;
    return {'booking': {}, 'notification': updateNotification};
  }

  /// Like the backend: on success the booking disappears from [bookings].
  @override
  Future<void> cancelBooking(int id) async {
    calls.add(Call('cancelBooking', {'id': id}));
    if (cancelError != null) throw cancelError!;
    bookings.removeWhere((b) => b['bID'] == id);
  }
}

/// Booking repository that records what the page sends.
class FakeBookingRepository implements BookingRepository {
  final requests = <Map<String, Object?>>[];
  Map<String, dynamic> response = {};
  ApiException? error;

  @override
  Future<Map<String, dynamic>> createBooking({
    required int slotId,
    required int partySize,
    required List<Map<String, dynamic>> requirements,
  }) async {
    requests.add({'slotId': slotId, 'partySize': partySize, 'requirements': requirements});
    if (error != null) throw error!;
    return response;
  }
}

class FakeAuthRepository extends Fake implements AuthRepository {}

const allocation = BookingAllocation(
  date: '12/01/2026',
  slotId: 3,
  startTime: '12:00',
  endTime: '13:00',
  partySize: 4,
  seasonLabel: 'Winter Peak',
  seatingLabel: 'Lunch Seating',
  tablesLabel: 'Tables 2',
);

/// A booking as returned by the backend (GET /api/bookings).
Map<String, dynamic> bookingJson({
  int bID = 7,
  int tsID = 3,
  int people = 4,
  required DateTime start,
  List<Map<String, dynamic>> requirements = const [],
  List<Map<String, dynamic>> tables = const [{'table_no': 2, 'seats': 4}],
}) => {
  'bID': bID,
  'tsID': tsID,
  'reference': 'MH-$bID',
  'contact_name': 'Marco Bianchi',
  'n_people': people,
  'start_time': slotTime(start),
  'end_time': slotTime(start.add(const Duration(hours: 1))),
  'created_at': '2026-11-01 10:00:00',
  'tables': tables,
  'requirements': requirements,
};

/// 'YYYY-MM-DD HH:MM', the format used by the backend.
String slotTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

/// A slot as returned by the backend (GET /api/timeslots).
Map<String, dynamic> slotJson({
  required int tsID,
  required String start,
  required String end,
  List<Map<String, dynamic>> tables = const [],
}) {
  final capacity = tables.fold<int>(0, (n, t) => n + (t['seats'] as int));
  return {
    'tsID': tsID,
    'start_time': start,
    'end_time': end,
    'capacity': capacity,
    'free_seats': capacity,
    'tables': tables,
  };
}

/// Renders [page] on a tall screen so that whole pages fit without scrolling.
Future<void> pumpPage(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(() => HutInformation.asset);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}
