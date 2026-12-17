import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/mountain_hut_api.dart';
import 'overdue_alert_modal.dart';

const Duration kOverduePollInterval = Duration(seconds: 60);

typedef AlertItem = Map<String, dynamic>;

int alertIdOf(AlertItem alert) => (alert['alert_id'] as num?)?.toInt() ?? 0;

/// One alert per hike: the one raised at the highest threshold.
List<AlertItem> latestPerHike(Iterable<AlertItem> alerts) {
  final latest = <Object?, AlertItem>{};
  for (final alert in alerts) {
    final current = latest[alert['hID']];
    final hours = (alert['threshold_hours'] as num?) ?? 0;
    final currentHours = (current?['threshold_hours'] as num?) ?? -1;
    if (current == null || hours > currentHours) latest[alert['hID']] = alert;
  }
  return latest.values.toList();
}

/// The overdue alerts not yet acknowledged by the signed-in employee (MH-24),
/// shared by the pop-up, the badge and the list of the staff portal.
///
/// The server creates a new alert 2, 3, 4, 5 and 6 hours after the expected
/// return of an open hike, and hides the alerts once they are acknowledged.
class OverdueAlerts extends ChangeNotifier {
  OverdueAlerts._();

  static final OverdueAlerts instance = OverdueAlerts._();

  List<AlertItem> _alerts = const [];
  final Set<int> _shown = {};

  List<AlertItem> get alerts => _alerts;

  /// One entry per overdue hike: its most recent alert.
  List<AlertItem> get hikes => latestPerHike(_alerts);

  /// The IDs of all the alerts of the same hike as [alertId].
  List<int> alertsOfSameHike(int alertId) {
    final alert = _alerts.where((a) => alertIdOf(a) == alertId).firstOrNull;
    if (alert == null) return [alertId];
    return _alerts
        .where((a) => a['hID'] == alert['hID'])
        .map(alertIdOf)
        .toList();
  }

  int get count => hikes.length;

  void update(List<AlertItem> alerts) {
    _alerts = List.unmodifiable(alerts);
    notifyListeners();
  }

  void remove(int alertId) {
    _alerts = List.unmodifiable(_alerts.where((a) => alertIdOf(a) != alertId));
    notifyListeners();
  }

  /// The alerts that have not been shown in a pop-up yet, marked as shown.
  List<AlertItem> takeUnseen() {
    final unseen = _alerts
        .where((a) => !_shown.contains(alertIdOf(a)))
        .toList();
    _shown.addAll(unseen.map(alertIdOf));
    return unseen;
  }

  void reset() {
    _alerts = const [];
    _shown.clear();
    notifyListeners();
  }
}

/// Checks the overdue alerts every minute, and when the app comes back to the
/// foreground, while a page of the staff portal is open. A pop-up shows each
/// new alert once, one entry per hike; the hike stays in the list and in the
/// badge until it is acknowledged.
class OverdueAlertController extends StatefulWidget {
  const OverdueAlertController({
    required this.api,
    required this.child,
    super.key,
  });

  final MountainHutApi api;
  final Widget child;

  @override
  State<OverdueAlertController> createState() => _OverdueAlertControllerState();
}

class _OverdueAlertControllerState extends State<OverdueAlertController>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _isPolling = false;
  bool _modalOpen = false;

  OverdueAlerts get _store => OverdueAlerts.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll();
    _timer = Timer.periodic(kOverduePollInterval, (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _poll();
  }

  /// Acknowledges every alert of the hike, since the pop-up shows each hike once.
  Future<void> _acknowledge(int alertId) async {
    for (final id in _store.alertsOfSameHike(alertId)) {
      await widget.api.acknowledgeHikeAlert(id);
      _store.remove(id);
    }
  }

  Future<void> _showModal(List<AlertItem> alerts) => showOverdueAlertModal(
    context,
    alerts: alerts,
    onAcknowledge: _acknowledge,
  );

  Future<void> _poll() async {
    if (!mounted || _isPolling) return;
    _isPolling = true;
    try {
      final alerts = await widget.api.hikeAlerts();
      if (!mounted) return;
      _store.update(alerts);

      if (_modalOpen) return;
      final unseen = _store.takeUnseen();
      if (unseen.isEmpty) return;
      _modalOpen = true;
      try {
        await _showModal(latestPerHike(unseen));
      } finally {
        _modalOpen = false;
      }
    } catch (_) {
      // A failed check is retried at the next interval.
    } finally {
      _isPolling = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
