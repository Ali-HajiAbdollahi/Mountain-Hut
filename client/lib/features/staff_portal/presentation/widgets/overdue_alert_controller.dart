import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/mountain_hut_api.dart';

const Duration kOverduePollInterval = Duration(seconds: 60);

typedef AlertItem = Map<String, dynamic>;
typedef AlertsFetcher = Future<List<AlertItem>> Function(int after);
typedef AlertsCallback = Future<void> Function(List<AlertItem> alerts);

class OverdueAlertController extends StatefulWidget {
  const OverdueAlertController({
    required this.api,
    required this.child,
    this.fetchAlerts,
    this.onAlertsFetched,
    super.key,
  });

  final MountainHutApi api;
  final Widget child;
  final AlertsFetcher? fetchAlerts;
  final AlertsCallback? onAlertsFetched;

  @override
  State<OverdueAlertController> createState() =>
      _OverdueAlertControllerState();
}

class _OverdueAlertControllerState extends State<OverdueAlertController>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _lastSeenId = 0;
  bool _isPolling = false;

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
    } catch (_) {
      // Ignora errori transitori durante il polling in background.
    } finally {
      _isPolling = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
