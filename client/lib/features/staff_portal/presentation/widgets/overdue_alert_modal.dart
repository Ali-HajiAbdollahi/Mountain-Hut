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
    builder: (_) => OverdueAlertModal(
      alerts: alerts,
      onAcknowledge: onAcknowledge,
    ),
  );
}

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

  DateTime? _parseReturnTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  }

  String _timeLabel(String? raw) {
    if (raw == null || raw.length < 16) return raw ?? '—';
    return raw.substring(11, 16);
  }

  String _overdueLabel(String? raw) {
    final expected = _parseReturnTime(raw);
    if (expected == null) return 'Overdue';
    final diff = DateTime.now().difference(expected);
    if (diff.isNegative) return 'Just overdue';
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    if (hours == 0) return '$minutes' 'm overdue';
    return '$hours' 'h $minutes' 'm overdue';
  }

  Color _escalationColor(String? raw) {
    final expected = _parseReturnTime(raw);
    if (expected == null) return AppColors.danger;
    final hours = DateTime.now().difference(expected).inHours;
    if (hours >= 4) return const Color(0xFF7B0000);
    if (hours >= 2) return AppColors.danger;
    return Colors.orange;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      shape: const RoundedRectangleBorder(),
      backgroundColor: AppColors.surface,
      titlePadding: EdgeInsets.zero,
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
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: widget.alerts.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, index) {
            final alert = widget.alerts[index];
            final id = (alert['alertID'] as num?)?.toInt() ?? 0;
            final expectedRaw = alert['expected_return_time'] as String?;
            final escalationColor = _escalationColor(expectedRaw);
            final isAcking = _acknowledging.contains(id);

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
                          color: escalationColor.withValues(alpha: 0.15),
                        ),
                        child: Icon(
                          Icons.person,
                          size: 20,
                          color: escalationColor,
                        ),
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
                            Text(
                              _overdueLabel(expectedRaw),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: escalationColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    color: AppColors.background,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DetailRow(
                          label: 'Expected return',
                          value: _timeLabel(expectedRaw),
                          valueColor: escalationColor,
                        ),
                        const SizedBox(height: 4),
                        _DetailRow(
                          label: 'Hiker phone',
                          value: alert['hiker_phone'] as String? ?? '—',
                        ),
                        _DetailRow(
                          label: 'Emergency contact',
                          value: alert['emergency_contact'] as String? ?? '—',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: isAcking
                        ? null
                        : () async {
                            final navigator = Navigator.of(context);
                            setState(() => _acknowledging.add(id));
                            await widget.onAcknowledge(id);
                            if (!mounted) return;
                            if (_acknowledging.length == widget.alerts.length) {
                              navigator.pop();
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: escalationColor,
                    ),
                    icon: isAcking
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
          },
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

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
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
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
