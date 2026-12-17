import 'package:flutter/material.dart';

import '../../../../core/navigation/app_bottom_navigation.dart';
import '../../../../core/navigation/app_navigation.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../widgets/staff_portal_body.dart';
import '../widgets/overdue_alert_controller.dart';

class StaffDashboardPage extends StatelessWidget {
  const StaffDashboardPage({
    required this.authRepository,
    required this.api,
    this.isWarden = false,
    super.key,
  });

  final AuthRepository authRepository;
  final MountainHutApi api;
  final bool isWarden;

  @override
  Widget build(BuildContext context) {
    return OverdueAlertController(
      api: api,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('DINING'),
          actions: [
            IconButton(
              icon: const Icon(Icons.bar_chart),
              tooltip: 'Occupancy',
              onPressed: () => AppNavigation.navigatorKey.currentState?.push(
                AppNavigation.occupancyDashboard(
                  authRepository: authRepository,
                  api: api,
                  isWarden: isWarden,
                ),
              ),
            ),
          ],
        ),
        body: StaffPortalBody(api: api, isWarden: isWarden),
        bottomNavigationBar: AppBottomNavigation(
          role: isWarden
              ? AppNavigationRole.warden
              : AppNavigationRole.employee,
          selectedTab: AppNavigationTab.staffPortal,
          onActiveHikes: () =>
              AppNavigation.navigatorKey.currentState?.pushReplacement(
                AppNavigation.activeHikes(
                  authRepository: authRepository,
                  api: api,
                  isWarden: isWarden,
                ),
              ),
          onAccount: () =>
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
              ),
        ),
      ),
    );
  }
}
