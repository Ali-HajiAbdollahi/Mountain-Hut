import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

typedef AlertRecord = Map<String, dynamic>;
typedef AcknowledgeAlertCallback = Future<void> Function(int alertId);

Future<void> showOverdueAlertModal(
  BuildContext context, {
  required List<AlertRecord> alerts,
  required AcknowledgeAlertCallback onAcknowledge,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        OverdueAlertModal(alerts: alerts, onAcknowledge: onAcknowledge),
  );
}

/// Hours after the expected return at which the alert was raised (2 to 6).
int thresholdOf(AlertRecord alert) =>
    (alert['threshold_hours'] as num?)?.toInt() ?? 2;

String overdueLabel(AlertRecord alert) =>
    'More than ${thresholdOf(alert)}h overdue';

Color escalationColor(AlertRecord alert) =>
    thresholdOf(alert) >= 4 ? const Color(0xFF7B0000) : AppColors.danger;

class OverdueAlertModal extends StatefulWidget {
  const OverdueAlertModal({
    required this.alerts,
    required this.onAcknowledge,
    super.key,
  });

  final List<AlertRecord> alerts;
  final AcknowledgeAlertCallback onAcknowledge;

  @override
  State<OverdueAlertModal> createState() => _OverdueAlertModalState();
}

class _OverdueAlertModalState extends State<OverdueAlertModal> {
  final Set<int> _acknowledging = {};
  final Set<int> _acknowledged = {};
  String? _error;

  int _idOf(AlertRecord alert) => (alert['alert_id'] as num?)?.toInt() ?? 0;

  Future<void> _acknowledge(int id) async {
    final navigator = Navigator.of(context);
    setState(() {
      _acknowledging.add(id);
      _error = null;
    });
    try {
      await widget.onAcknowledge(id);
      if (!mounted) return;
      setState(() {
        _acknowledging.remove(id);
        _acknowledged.add(id);
      });
      if (_acknowledged.length == widget.alerts.length) navigator.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _acknowledging.remove(id);
        _error = 'The alert could not be acknowledged. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final pending = widget.alerts
        .where((a) => !_acknowledged.contains(_idOf(a)))
        .toList();

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radiusCard),
      ),
      clipBehavior: Clip.antiAlias,
      backgroundColor: AppColors.surface,
      titlePadding: EdgeInsets.zero,
      contentPadding: EdgeInsets.zero,
      actionsPadding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingSm,
      ),
      title: Container(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        color: AppColors.errorSurface,
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.danger,
              size: 24,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'OVERDUE HIKER ALERT',
                style: textTheme.titleMedium?.copyWith(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight:
              MediaQuery.sizeOf(context).height *
              AppConstants.dialogBodyHeightFactor,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppConstants.spacingMd,
                    AppConstants.spacingSm,
                    AppConstants.spacingMd,
                    0,
                  ),
                  child: Text(
                    _error!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spacingMd,
                    vertical: AppConstants.spacingSm,
                  ),
                  itemCount: pending.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppColors.lightBorder),
                  itemBuilder: (_, index) => _AlertTile(
                    alert: pending[index],
                    busy: _acknowledging.contains(_idOf(pending[index])),
                    onAcknowledge: () => _acknowledge(_idOf(pending[index])),
                  ),
                ),
              ),
              const Divider(height: 1, color: AppColors.lightBorder),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({
    required this.alert,
    required this.busy,
    required this.onAcknowledge,
  });

  final AlertRecord alert;
  final bool busy;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = escalationColor(alert);
    final route = alert['route'] as String?;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.15),
                ),
                child: Icon(Icons.person, size: 20, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert['hiker_name'] as String? ?? 'Unknown hiker',
                      style: textTheme.labelLarge,
                    ),
                    Container(
                      margin: const EdgeInsets.only(
                        top: AppConstants.spacingXs,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppConstants.spacingSm,
                        vertical: AppConstants.spacingXs,
                      ),
                      decoration: const ShapeDecoration(
                        color: AppColors.errorSurface,
                        shape: StadiumBorder(),
                      ),
                      child: Text(
                        overdueLabel(alert),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Container(
            padding: const EdgeInsets.all(AppConstants.spacingCozy),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppConstants.radiusMd),
              border: Border.all(color: AppColors.lightBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailRow(
                  label: 'Destination',
                  value: alert['destination'] as String? ?? '—',
                ),
                const SizedBox(height: 4),
                if (route != null && route.isNotEmpty) ...[
                  _DetailRow(label: 'Route', value: route),
                  const SizedBox(height: 4),
                ],
                _DetailRow(
                  label: 'Expected return',
                  value: alert['expected_return'] as String? ?? '—',
                  valueColor: color,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spacingCozy),
          ElevatedButton.icon(
            onPressed: busy ? null : onAcknowledge,
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              padding: const EdgeInsets.symmetric(
                vertical: AppConstants.spacingCozy,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppConstants.radiusMd),
              ),
            ),
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check, size: 18),
            label: const Text('Acknowledge & Dismiss'),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}
