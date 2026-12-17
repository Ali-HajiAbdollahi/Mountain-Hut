import 'package:flutter/material.dart';

import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import 'slot_capacity_section.dart';
import 'walk_in_booking_section.dart';
import 'staff_bookings_section.dart';

/// The Dining area of the staff; active hikes have their own page.
enum _StaffTab { capacity, booking, reservations }

class StaffPortalBody extends StatefulWidget {
  const StaffPortalBody({required this.api, this.isWarden = false, super.key});

  final MountainHutApi api;
  final bool isWarden;

  @override
  State<StaffPortalBody> createState() => _StaffPortalBodyState();
}

class _StaffPortalBodyState extends State<StaffPortalBody> {
  _StaffTab _tab = _StaffTab.capacity;

  // Bumped after a reservation changed, so that the free seats shown by the
  // other tabs are loaded again when they are opened.
  bool _seatsStale = false;
  int _seatsVersion = 0;

  void _select(_StaffTab tab) => setState(() {
    if (_seatsStale && tab != _StaffTab.reservations) {
      _seatsStale = false;
      _seatsVersion++;
    }
    _tab = tab;
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Container(
            padding: const EdgeInsets.all(4),
            color: AppColors.background,
            child: Row(
              children: [
                Expanded(
                  child: _TabButton(
                    icon: Icons.event_note,
                    label: 'Planning',
                    selected: _tab == _StaffTab.capacity,
                    onTap: () => _select(_StaffTab.capacity),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _TabButton(
                    icon: Icons.phone_in_talk,
                    label: 'Phone / Walk-in Booking',
                    selected: _tab == _StaffTab.booking,
                    onTap: () => _select(_StaffTab.booking),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _TabButton(
                    icon: Icons.edit_calendar_outlined,
                    label: 'Reservations',
                    selected: _tab == _StaffTab.reservations,
                    onTap: () => _select(_StaffTab.reservations),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _tab.index,
            children: [
              SlotCapacitySection(
                key: ValueKey('capacity-$_seatsVersion'),
                api: widget.api,
              ),
              WalkInBookingSection(
                key: ValueKey('walk-in-$_seatsVersion'),
                api: widget.api,
              ),
              // Built when opened, so that the list is always up to date.
              if (_tab == _StaffTab.reservations)
                StaffBookingsSection(
                  api: widget.api,
                  isWarden: widget.isWarden,
                  onChanged: () => _seatsStale = true,
                )
              else
                const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        color: selected ? AppColors.primary : Colors.transparent,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
