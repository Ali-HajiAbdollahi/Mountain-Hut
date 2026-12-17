import 'package:flutter/material.dart';

import '../../features/staff_portal/presentation/widgets/overdue_alert_controller.dart';
import '../../features/staff_portal/presentation/widgets/overdue_badge.dart';
import '../theme/app_colors.dart';

enum AppNavigationRole { anonymous, hiker, employee, warden }

enum AppNavigationTab { explore, bookings, account, staffPortal, activeHikes }

class AppBottomNavigation extends StatelessWidget {
  const AppBottomNavigation({
    required this.role,
    required this.selectedTab,
    this.onExplore,
    this.onBookings,
    this.onAccount,
    this.onStaffPortal,
    this.onActiveHikes,
    super.key,
  });

  final AppNavigationRole role;
  final AppNavigationTab selectedTab;
  final VoidCallback? onExplore;
  final VoidCallback? onBookings;
  final VoidCallback? onAccount;
  final VoidCallback? onStaffPortal;
  final VoidCallback? onActiveHikes;

  /// The icon of [item]; for staff, Active Hikes shows how many hikers are overdue.
  Widget _icon(_Item item) {
    final icon = Icon(
      item.icon,
      size: 22,
      color: item.tab == selectedTab
          ? AppColors.primary
          : AppColors.textSecondary,
    );
    final isStaff =
        role == AppNavigationRole.employee || role == AppNavigationRole.warden;
    if (!isStaff || item.tab != AppNavigationTab.activeHikes) {
      return icon;
    }
    return ListenableBuilder(
      listenable: OverdueAlerts.instance,
      builder: (context, _) =>
          OverdueBadge(count: OverdueAlerts.instance.count, child: icon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = switch (role) {
      AppNavigationRole.anonymous => [
        _Item(Icons.home_outlined, 'Home', AppNavigationTab.explore, onExplore),
        _Item(Icons.login, 'Log In', AppNavigationTab.account, onAccount),
      ],
      AppNavigationRole.hiker => [
        _Item(Icons.home_outlined, 'Home', AppNavigationTab.explore, onExplore),
        _Item(
          Icons.calendar_month_outlined,
          'My Bookings',
          AppNavigationTab.bookings,
          onBookings,
        ),
        _Item(
          Icons.person_outline,
          'Account',
          AppNavigationTab.account,
          onAccount,
        ),
      ],
      // Employees: dining (slots, tables, menus, bookings), hikes, account.
      AppNavigationRole.employee => [
        _Item(
          Icons.restaurant,
          'Dining',
          AppNavigationTab.staffPortal,
          onStaffPortal,
        ),
        _Item(
          Icons.hiking,
          'Active Hikes',
          AppNavigationTab.activeHikes,
          onActiveHikes,
        ),
        _Item(
          Icons.person_outline,
          'Account',
          AppNavigationTab.account,
          onAccount,
        ),
      ],
      // Wardens: the same areas as the employees.
      AppNavigationRole.warden => [
        _Item(
          Icons.restaurant,
          'Dining',
          AppNavigationTab.staffPortal,
          onStaffPortal,
        ),
        _Item(
          Icons.hiking,
          'Active Hikes',
          AppNavigationTab.activeHikes,
          onActiveHikes,
        ),
        _Item(
          Icons.person_outline,
          'Account',
          AppNavigationTab.account,
          onAccount,
        ),
      ],
    };

    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 78,
          child: Row(
            children: [
              for (final item in items)
                Expanded(
                  child: InkWell(
                    onTap: item.onPressed,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _icon(item),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          style: TextStyle(
                            color: item.tab == selectedTab
                                ? AppColors.primary
                                : AppColors.textSecondary,
                            fontSize: 13,
                            fontWeight: item.tab == selectedTab
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Item {
  const _Item(this.icon, this.label, this.tab, this.onPressed);

  final IconData icon;
  final String label;
  final AppNavigationTab tab;
  final VoidCallback? onPressed;
}
