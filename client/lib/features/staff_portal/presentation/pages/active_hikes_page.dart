import 'package:flutter/material.dart';

import '../../../../core/navigation/app_bottom_navigation.dart';
import '../../../../core/navigation/app_navigation.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../widgets/active_hikes_section.dart';
import '../widgets/overdue_alert_controller.dart';
import '../widgets/overdue_hikers_list.dart';

/// The hikes area of the staff (MH-21), reached from its own button in the
/// bottom navigation, apart from the Dining area. A warden ([isWarden]) also
/// gets the emergency details of overdue hikes.
class ActiveHikesPage extends StatelessWidget {
  const ActiveHikesPage({
    required this.authRepository,
    required this.api,
    this.isWarden = false,
    super.key,
  });

  final AuthRepository authRepository;
  final MountainHutApi api;
  final bool isWarden;

  void _openStaffPortal() =>
      AppNavigation.navigatorKey.currentState?.pushReplacement(
        AppNavigation.staffPortal(
          authRepository: authRepository,
          api: api,
          isWarden: isWarden,
        ),
      );

  void _openAccount() =>
      AppNavigation.navigatorKey.currentState?.pushReplacement(
        isWarden
            ? AppNavigation.wardenAccount(
                authRepository: authRepository,
                api: api,
              )
            : AppNavigation.staffAccount(
                authRepository: authRepository,
                api: api,
              ),
      );

  @override
  Widget build(BuildContext context) {
    return OverdueAlertController(
      api: api,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('ACTIVE HIKES'),
        ),
        body: ActiveHikesSection(
          api: api,
          isWarden: isWarden,
          header: ListenableBuilder(
            listenable: OverdueAlerts.instance,
            builder: (context, _) =>
                OverdueHikersList(hikers: OverdueAlerts.instance.hikes),
          ),
        ),
        bottomNavigationBar: AppBottomNavigation(
          role: isWarden
              ? AppNavigationRole.warden
              : AppNavigationRole.employee,
          selectedTab: AppNavigationTab.activeHikes,
          onStaffPortal: _openStaffPortal,
          onAccount: _openAccount,
        ),
      ),
    );
  }
}
