import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/mountain_hut_api.dart';

const Duration kOverduePollInterval = Duration(seconds: 60);
const Duration kOverdueRetriggerInterval = Duration(hours: 1);
const Duration kOverdueMaxEscalation = Duration(hours: 6);

typedef AlertItem = Map<String, dynamic>;
typedef AlertsFetcher = Future<List<AlertItem>> Function(int after);
typedef AlertsCallback = Future<void> Function(List<AlertItem> alerts);
typedef AlertAckCallback = Future<void> Function(int alertId);
typedef ShowAlertsModalCallback = Future<void> Function(
  BuildContext context, {
  required List<AlertItem> alerts,
  required AlertAckCallback onAcknowledge,
});

class OverdueAlertController extends StatefulWidget {
  const OverdueAlertController({
    required this.api,
    required this.child,
    this.fetchAlerts,
    this.onAlertsFetched,
    this.onAcknowledgeAlert,
    this.onShowAlertsModal,
    this.autoShowModal = true,
    super.key,
  });

  final MountainHutApi api;
  final Widget child;
  final AlertsFetcher? fetchAlerts;
  final AlertsCallback? onAlertsFetched;
  final AlertAckCallback? onAcknowledgeAlert;
  final ShowAlertsModalCallback? onShowAlertsModal;
  final bool autoShowModal;

  @override
  State<OverdueAlertController> createState() =>
      _OverdueAlertControllerState();
}

class _OverdueAlertControllerState extends State<OverdueAlertController>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _lastSeenId = 0;
  bool _isPolling = false;
  bool _modalOpen = false;
  final Map<int, DateTime> _dismissedAt = {};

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
    if (state == AppLifecycleState.resumed) {
      _poll();
    }
  }

  DateTime? _parseReturnTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  }

  bool _shouldTrigger(AlertItem alert, DateTime now) {
    final expected = _parseReturnTime(alert['expected_return_time'] as String?);
    if (expected != null && now.difference(expected) > kOverdueMaxEscalation) {
      return false;
    }

    final id = (alert['alertID'] as num?)?.toInt() ?? 0;
    final dismissed = _dismissedAt[id];
    if (dismissed == null) return true;

    return now.difference(dismissed) >= kOverdueRetriggerInterval;
  }

  Future<void> _acknowledge(int alertId) async {
    _dismissedAt[alertId] = DateTime.now();
    if (widget.onAcknowledgeAlert != null) {
      try {
        await widget.onAcknowledgeAlert!(alertId);
      } catch (_) {
        // Mantiene il dismissal locale anche se la chiamata remota fallisce.
      }
    }
  }

  Future<void> _showModal(List<AlertItem> dueAlerts) async {
    if (widget.onShowAlertsModal != null) {
      await widget.onShowAlertsModal!(
        context,
        alerts: dueAlerts,
        onAcknowledge: _acknowledge,
      );
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final names = dueAlerts
            .map((a) => (a['hiker_name'] as String?) ?? 'Unknown hiker')
            .join(', ');
        return AlertDialog(
          title: const Text('Overdue Hiker Alert'),
          content: Text(names),
          actions: [
            TextButton(
              onPressed: () async {
                for (final alert in dueAlerts) {
                  final id = (alert['alertID'] as num?)?.toInt() ?? 0;
                  await _acknowledge(id);
                }
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Acknowledge'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _poll() async {
    if (!mounted || _isPolling) return;
    _isPolling = true;
    try {
      final alerts = widget.fetchAlerts != null
          ? await widget.fetchAlerts!(_lastSeenId)
          : const <AlertItem>[];
      if (!mounted) return;

      for (final alert in alerts) {
        final id = (alert['alertID'] as num?)?.toInt() ?? 0;
        if (id > _lastSeenId) {
          _lastSeenId = id;
        }
      }

      if (alerts.isNotEmpty && widget.onAlertsFetched != null) {
        await widget.onAlertsFetched!(alerts);
      }

      if (!mounted) return;
      final now = DateTime.now();
      final dueAlerts =
          alerts.where((alert) => _shouldTrigger(alert, now)).toList();

      if (widget.autoShowModal && dueAlerts.isNotEmpty && !_modalOpen) {
        setState(() => _modalOpen = true);
        await _showModal(dueAlerts);
        if (mounted) {
          setState(() => _modalOpen = false);
        }
      }
    } catch (_) {
      // Ignora errori transitori durante il polling in background.
    } finally {
      _isPolling = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
