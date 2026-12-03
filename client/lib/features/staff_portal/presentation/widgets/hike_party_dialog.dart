import 'package:flutter/material.dart';

import '../../../../core/network/mountain_hut_api.dart';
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
      title: Text('Party of ${widget.hikerName}'),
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
