import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../hike_registration/presentation/widgets/party_members_summary.dart';

Future<void> showHikePartyDialog(
  BuildContext context, {
  required MountainHutApi api,
  required int hikeId,
  required String hikerName,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      HikePartyDialog(api: api, hikeId: hikeId, hikerName: hikerName),
);

class HikePartyDialog extends StatefulWidget {
  const HikePartyDialog({
    required this.api,
    required this.hikeId,
    required this.hikerName,
    super.key,
  });

  final MountainHutApi api;
  final int hikeId;
  final String hikerName;

  @override
  State<HikePartyDialog> createState() => _HikePartyDialogState();
}

class _HikePartyDialogState extends State<HikePartyDialog> {
  late Future<Map<String, dynamic>> _hike;

  @override
  void initState() {
    super.initState();
    _hike = widget.api.hikeDetails(widget.hikeId);
  }

  void _retry() {
    final hike = widget.api.hikeDetails(widget.hikeId);
    setState(() {
      _hike = hike;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radiusCard),
      ),
      titlePadding: EdgeInsets.zero,
      title: Container(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.lightBorder)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppConstants.spacingSm),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.group_outlined,
                color: AppColors.primary,
                size: AppConstants.iconSizeLg,
              ),
            ),
            const SizedBox(width: AppConstants.spacingCozy),
            Expanded(
              child: Text(
                'Party of ${widget.hikerName}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        AppConstants.spacingMd,
        AppConstants.spacingMd,
        AppConstants.spacingXs,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        0,
        AppConstants.spacingMd,
        AppConstants.spacingXs,
      ),
      content: SizedBox(
        width: 360,
        child: FutureBuilder<Map<String, dynamic>>(
          future: _hike,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    error is ApiException
                        ? error.message
                        : 'Unable to load the party of this hike.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _retry, child: const Text('Retry')),
                ],
              );
            }
            return SingleChildScrollView(
              child: PartyMembersSummary(
                hike: snapshot.data!,
                showNotSpecified: true,
                showHeaderIcon: false,
                listLayout: true,
              ),
            );
          },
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
