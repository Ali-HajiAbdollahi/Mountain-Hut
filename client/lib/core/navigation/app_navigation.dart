import 'package:flutter/material.dart';

import '../network/mountain_hut_api.dart';
import '../../features/auth/domain/entities/auth_context.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/pages/auth_screen.dart';
import '../../features/booking/data/repositories/booking_repository_impl.dart';
import '../../features/booking/domain/entities/booking_allocation.dart';
import '../../features/booking/presentation/pages/booking_page.dart';
import '../../features/booking/presentation/pages/booking_success_page.dart';
import '../../features/explore/presentation/pages/explore_page.dart';
import '../../features/hiker_portal/presentation/pages/my_bookings_page.dart';
import '../../features/account/presentation/pages/account_page.dart';
import '../../features/staff_portal/presentation/pages/active_hikes_page.dart';
import '../../features/staff_portal/presentation/pages/emergency_details_page.dart';
import '../../features/staff_portal/presentation/pages/staff_dashboard_page.dart';
import '../../features/hike_registration/presentation/pages/hike_registration_page.dart';
import '../../features/staff_portal/presentation/pages/occupancy_dashboard_page.dart';

class AppNavigation {
  const AppNavigation._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static Route<void> explore({
    required AuthRepository authRepository,
    required MountainHutApi api,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) =>
          ExplorePage(authRepository: authRepository, api: api),
    );
  }

  static Route<void> auth({
    required AuthRepository authRepository,
    required AuthContext authContext,
    ValueChanged<Map<String, dynamic>>? onSignIn,
    ValueChanged<Map<String, dynamic>>? onRegister,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => AuthScreen(
        authContext: authContext,
        authRepository: authRepository,
        onSignIn: onSignIn,
        onRegister: onRegister,
      ),
    );
  }

  static Route<void> booking({
    required MountainHutApi api,
    required BookingAllocation allocation,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => BookingPage(
        allocation: allocation,
        repository: BookingRepositoryImpl(api),
        api: api,
      ),
    );
  }

  static Route<void> bookingSuccess({
    required MountainHutApi api,
    required Map<String, dynamic> booking,
    required BookingAllocation allocation,
    required bool notificationSent,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) =>
          BookingSuccessPage(
            api: api,
            booking: booking,
            allocation: allocation,
            notificationSent: notificationSent,
          ),
    );
  }

  static Route<void> myBookings({
    required MountainHutApi api,
    AuthRepository? authRepository,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) =>
          MyBookingsPage(api: api, authRepository: authRepository),
    );
  }

  static Route<void> account({
    AuthRepository? authRepository,
    required MountainHutApi api,
    bool isWarden = false,
    VoidCallback? onExplore,
    VoidCallback? onBookings,
    VoidCallback? onStaffPortal,
    VoidCallback? onActiveHikes,
    VoidCallback? onLogout,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => AccountPage(
        api: api,
        authRepository: authRepository,
        isWarden: isWarden,
        onExplore: onExplore,
        onBookings: onBookings,
        onStaffPortal: onStaffPortal,
        onActiveHikes: onActiveHikes,
        onLogout: onLogout,
      ),
    );
  }

  /// The account page of a warden, linked to the active hikes.
  static Route<void> wardenAccount({
    required AuthRepository authRepository,
    required MountainHutApi api,
  }) {
    return account(
      authRepository: authRepository,
      api: api,
      isWarden: true,
      onStaffPortal: () => navigatorKey.currentState?.pushReplacement(
        staffPortal(authRepository: authRepository, api: api, isWarden: true),
      ),
      onActiveHikes: () => navigatorKey.currentState?.pushReplacement(
        activeHikes(authRepository: authRepository, api: api, isWarden: true),
      ),
      onLogout: () => navigatorKey.currentState?.pushAndRemoveUntil(
        explore(authRepository: authRepository, api: api),
        (route) => false,
      ),
    );
  }

  /// The account page of an employee, linked to the two staff areas.
  static Route<void> staffAccount({
    required AuthRepository authRepository,
    required MountainHutApi api,
  }) {
    return account(
      authRepository: authRepository,
      api: api,
      onStaffPortal: () => navigatorKey.currentState?.pushReplacement(
        staffPortal(authRepository: authRepository, api: api),
      ),
      onActiveHikes: () => navigatorKey.currentState?.pushReplacement(
        activeHikes(authRepository: authRepository, api: api),
      ),
    );
  }

  /// Dining area of the employees ("Dining" in the bottom navigation):
  /// slots, tables, menus and bookings. A warden ([isWarden]) can also cancel
  /// reservations (MH-15).
  static Route<void> staffPortal({
    required AuthRepository authRepository,
    required MountainHutApi api,
    bool isWarden = false,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) =>
          StaffDashboardPage(
            authRepository: authRepository,
            api: api,
            isWarden: isWarden,
          ),
    );
  }

  /// Hikes area of the staff: the hikers currently out (MH-21). Wardens also
  /// get the emergency details of overdue hikes (MH-74).
  static Route<void> activeHikes({
    required AuthRepository authRepository,
    required MountainHutApi api,
    bool isWarden = false,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => ActiveHikesPage(
        authRepository: authRepository,
        api: api,
        isWarden: isWarden,
      ),
    );
  }

  /// Emergency details of an overdue hike (warden only).
  static Route<void> emergencyDetails({
    required MountainHutApi api,
    required int hikeId,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) =>
          EmergencyDetailsPage(api: api, hikeId: hikeId),
    );
  }

  static Route<void> hikeRegistration({required MountainHutApi api}) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) =>
          HikeRegistrationPage(api: api),
    );
  }

  static Route<void> occupancyDashboard({
    required AuthRepository authRepository,
    required MountainHutApi api,
    bool isWarden = false,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) =>
          OccupancyDashboardPage(
            authRepository: authRepository,
            api: api,
            isWarden: isWarden,
          ),
    );
  }
}
