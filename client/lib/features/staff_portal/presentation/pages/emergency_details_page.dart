import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/error_messages.dart';
import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_date_format.dart';
import '../../domain/entities/emergency_details.dart';
import '../widgets/overdue_tag.dart';

/// Warden view of the contact, route and party details of an overdue hike.
class EmergencyDetailsPage extends StatefulWidget {
  const EmergencyDetailsPage({
    required this.api,
    required this.hikeId,
    super.key,
  });

  final MountainHutApi api;
  final int hikeId;

  @override
  State<EmergencyDetailsPage> createState() => _EmergencyDetailsPageState();
}

class _EmergencyDetailsPageState extends State<EmergencyDetailsPage> {
  bool _loading = true;
  String? _error;
  bool _canRetry = true;
  EmergencyDetails? _details;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final json = await widget.api.hikeEmergencyDetails(widget.hikeId);
      final details = EmergencyDetails.fromJson(json);
      if (!mounted) return;
      setState(() {
        _details = details;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final status = error is ApiException ? error.status : 0;
      setState(() {
        _error = ErrorMessages.resolve(
          error,
          notFound: UserMessages.hikeNotFound,
          conflict: error is ApiException ? error.message : null,
        );
        // 403 and 409 would fail again, so only Back is offered.
        _canRetry = status != 403 && status != 409;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: const Text('EMERGENCY DETAILS'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final details = _details;
    if (_error != null || details == null) return _errorView();
    return RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppConstants.myBookingsContentMaxWidth,
          ),
          child: ListView(
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            children: [
              _SummaryBanner(details: details),
              _ContactSection(hiker: details.hiker),
              _EmergencyContactSection(contact: details.emergencyContact),
              _RouteSection(details: details),
              _PartySection(details: details),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              color: AppColors.danger,
              size: AppConstants.iconSizeXl,
            ),
            const SizedBox(height: AppConstants.spacingCozy),
            Text(_error ?? '', textAlign: TextAlign.center),
            const SizedBox(height: AppConstants.spacingCozy),
            _canRetry
                ? ElevatedButton(onPressed: _load, child: const Text('Retry'))
                : ElevatedButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('Back'),
                  ),
          ],
        ),
      ),
    );
  }
}

String _time(String value) {
  final parsed = AppDateFormat.parseServerTime(value);
  return parsed == null ? value : AppDateFormat.dateTime(parsed);
}

class _SummaryBanner extends StatelessWidget {
  const _SummaryBanner({required this.details});

  final EmergencyDetails details;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppConstants.spacingCozy),
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: AppColors.errorSurface,
        borderRadius: BorderRadius.circular(AppConstants.radiusMd),
        border: Border.all(color: AppColors.danger),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OverdueTag(),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            details.destination,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            'Expected return ${_time(details.expectedReturn)}',
            style: const TextStyle(
              color: AppColors.danger,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.sectionKey,
    required this.title,
    required this.children,
  });

  final Key sectionKey;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: sectionKey,
      margin: const EdgeInsets.only(bottom: AppConstants.spacingCozy),
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radiusMd),
        side: const BorderSide(color: AppColors.lightBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: AppConstants.spacingCozy),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingCozy),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: AppConstants.detailLabelWidth,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactSection extends StatelessWidget {
  const _ContactSection({required this.hiker});

  final EmergencyHiker hiker;

  @override
  Widget build(BuildContext context) {
    return _Section(
      sectionKey: const ValueKey('emergency-contact-section'),
      title: 'LEAD HIKER',
      children: [
        _Field('Name', hiker.name),
        _Field('Phone', hiker.phone ?? 'Not provided'),
        _Field('Email', hiker.email),
        if (hiker.notes != null) _Field('Notes', hiker.notes!),
      ],
    );
  }
}

/// The optional emergency contact the lead hiker gave at registration (MH-25).
class _EmergencyContactSection extends StatelessWidget {
  const _EmergencyContactSection({required this.contact});

  final EmergencyContact? contact;

  @override
  Widget build(BuildContext context) {
    final contact = this.contact;
    return _Section(
      sectionKey: const ValueKey('emergency-person-section'),
      title: 'EMERGENCY CONTACT',
      children: contact == null
          ? const [
              Text(
                'No emergency contact provided',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ]
          : [_Field('Name', contact.name), _Field('Phone', contact.phone)],
    );
  }
}

class _RouteSection extends StatelessWidget {
  const _RouteSection({required this.details});

  final EmergencyDetails details;

  @override
  Widget build(BuildContext context) {
    return _Section(
      sectionKey: const ValueKey('emergency-route-section'),
      title: 'ROUTE INFORMATION',
      children: [
        _Field('Destination', details.destination),
        _Field('Route', details.route),
        _Field('Departure', _time(details.departureTime)),
        _Field('Expected return', _time(details.expectedReturn)),
        const Text(
          'Waypoints',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppConstants.spacingTight),
        if (details.waypoints.isEmpty)
          const Text('No waypoints recorded')
        else
          for (final waypoint in details.waypoints)
            Padding(
              padding: const EdgeInsets.only(bottom: AppConstants.spacingXs),
              child: Text('${waypoint.position}. ${waypoint.name}'),
            ),
      ],
    );
  }
}

class _PartySection extends StatelessWidget {
  const _PartySection({required this.details});

  final EmergencyDetails details;

  @override
  Widget build(BuildContext context) {
    return _Section(
      sectionKey: const ValueKey('emergency-party-section'),
      title: 'PARTY & PARTICIPANTS',
      children: [
        _Field('Party size', details.partySize?.toString() ?? 'Not specified'),
        const Text(
          'Participants',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppConstants.spacingTight),
        if (details.participants.isEmpty)
          const Text('No additional participants listed')
        else
          for (final participant in details.participants)
            Padding(
              padding: const EdgeInsets.only(bottom: AppConstants.spacingCozy),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${participant.position}. ${participant.name}',
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SelectableText(
                    participant.phone ?? 'Phone not provided',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
