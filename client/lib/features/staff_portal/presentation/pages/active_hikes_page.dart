import 'package:flutter/material.dart';

import '../../../../core/navigation/app_bottom_navigation.dart';
import '../../../../core/navigation/app_navigation.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../widgets/active_hikes_section.dart';
import '../widgets/overdue_alert_controller.dart';
import '../widgets/overdue_hikers_list.dart';

/// The hikes area of the employees (MH-21), reached from its own button in the
/// bottom navigation, apart from the Dining area.
class ActiveHikesPage extends StatelessWidget {
  const ActiveHikesPage({
    required this.authRepository,
    required this.api,
    super.key,
  });

  final AuthRepository authRepository;
  final MountainHutApi api;

  @override
  Widget build(BuildContext context) {
    return OverdueAlertController(
      api: api,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('ACTIVE HIKES'),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListenableBuilder(
              listenable: OverdueAlerts.instance,
              builder: (context, _) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: OverdueHikersList(hikers: OverdueAlerts.instance.hikes),
              ),
            ),
            Expanded(child: ActiveHikesSection(api: api)),
          ],
        ),
        bottomNavigationBar: AppBottomNavigation(
          role: AppNavigationRole.employee,
          selectedTab: AppNavigationTab.activeHikes,
          onStaffPortal: () =>
              AppNavigation.navigatorKey.currentState?.pushReplacement(
                AppNavigation.staffPortal(
                  authRepository: authRepository,
                  api: api,
                ),
              ),
          onAccount: () =>
              AppNavigation.navigatorKey.currentState?.pushReplacement(
                AppNavigation.staffAccount(
                  authRepository: authRepository,
                  api: api,
                ),
              ),
        ),
      ),
    );
  }
}
