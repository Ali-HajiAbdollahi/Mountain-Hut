import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/error_messages.dart';
import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_date_format.dart';
import '../../../../core/utils/validators.dart';
import '../../domain/entities/hike_draft.dart';
import '../widgets/party_members_field.dart';
import '../widgets/party_members_summary.dart';
import '../widgets/passage_points_field.dart';

class HikeRegistrationPage extends StatefulWidget {
  const HikeRegistrationPage({required this.api, super.key});

  final MountainHutApi api;

  @override
  State<HikeRegistrationPage> createState() => _HikeRegistrationPageState();
}

class _HikeRegistrationPageState extends State<HikeRegistrationPage> {
  final _formKey = GlobalKey<FormState>();

  final _destinationCtrl = TextEditingController();
  final _routeCtrl = TextEditingController();
  final _partySizeCtrl = TextEditingController();

  List<String> _passagePoints = const [];
  List<HikeParticipant> _participants = const [];
  DateTime _departureTime = DateTime.now().add(const Duration(hours: 1));
  DateTime _expectedReturn = DateTime.now().add(const Duration(hours: 5));

  bool _submitting = false;
  Map<String, dynamic>? _registeredHike;
  String? _errorMessage;

  @override
  void dispose() {
    _destinationCtrl.dispose();
    _routeCtrl.dispose();
    _partySizeCtrl.dispose();
    super.dispose();
  }

  String _fmtDt(DateTime dt) => AppDateFormat.dateTime(dt);

  Future<void> _pickDateTime({required bool isDeparture}) async {
    final initial = isDeparture ? _departureTime : _expectedReturn;
    final now = DateTime.now();

    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (time == null || !mounted) return;

    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    setState(() {
      if (isDeparture) {
        _departureTime = picked;
        if (!_expectedReturn.isAfter(_departureTime)) {
          _expectedReturn = _departureTime.add(const Duration(hours: 4));
        }
      } else {
        _expectedReturn = picked;
      }
    });
  }

  Future<void> _submit() async {
    final formIsValid = _formKey.currentState?.validate() ?? false;
    if (_participants.any(
      (person) =>
          person.name.trim().length > HikeDraft.maxParticipantNameLength ||
          (person.phone?.trim().length ?? 0) >
              HikeDraft.maxParticipantPhoneLength ||
          (person.name.trim().isEmpty &&
              (person.phone?.trim().isNotEmpty ?? false)),
    )) {
      setState(
        () => _errorMessage =
            'Please check the party member names and phone numbers.',
      );
      return;
    }
    final sizeError = _validatePartySize(_partySizeCtrl.text);
    if (sizeError != null) {
      setState(() => _errorMessage = sizeError);
      return;
    }
    if (!formIsValid) return;

    if (!_expectedReturn.isAfter(_departureTime)) {
      setState(
        () => _errorMessage = 'Expected return must be after departure time.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final draft = HikeDraft(
      destination: _destinationCtrl.text.trim(),
      routeDescription: _routeCtrl.text.trim(),
      passagePoints: _passagePoints,
      departureTime: _departureTime,
      expectedReturnTime: _expectedReturn,
      participantDetails: _participants,
      partySize: int.tryParse(_partySizeCtrl.text.trim()),
    );

    try {
      final registeredHike = await widget.api.registerHike(draft.toJson());
      if (!mounted) return;
      setState(() => _registeredHike = registeredHike);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            error is ApiException &&
                error.status >= 400 &&
                error.status < 500 &&
                error.code != 'INVALID_RESPONSE' &&
                error.code != 'TIMEOUT' &&
                error.code != 'DATABASE_BUSY' &&
                error.message.trim().isNotEmpty
            ? error.message.trim()
            : ErrorMessages.resolve(
                error,
                fallback: error is ApiException && error.status != 0
                    ? UserMessages.hikeRegistrationFailed
                    : UserMessages.hikeRegistrationConnection,
              ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _validatePartySize(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final size = int.tryParse(text);
    if (size == null || size < 1 || size > HikeDraft.maxParticipants) {
      return 'Enter a party size between 1 and ${HikeDraft.maxParticipants}.';
    }
    if (size <
        _participants.where((person) => person.name.trim().isNotEmpty).length) {
      return 'Party size cannot be smaller than the number of listed members.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Register a Hike'),
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
      ),
      body: _registeredHike != null
          ? _successView(_registeredHike!)
          : _formView(),
    );
  }

  Widget _successView(Map<String, dynamic> hike) {
    final theme = Theme.of(context).textTheme;
    final destination = _summaryText(hike['destination']);
    final waypoints = hike['waypoints'];
    final pointNames = <String>[
      if (waypoints is List)
        for (final point in waypoints)
          if (point is Map &&
              point['name'] is String &&
              (point['name'] as String).trim().isNotEmpty)
            (point['name'] as String).trim(),
    ];
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(AppConstants.spacingMd),
                decoration: const BoxDecoration(
                  color: AppColors.successBadge,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle,
                  color: AppColors.success,
                  size: AppConstants.iconSizeXl,
                ),
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              'Hike Registered',
              style: theme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              'Your planned hike to $destination has been '
              'recorded. Stay safe on the trail!',
              textAlign: TextAlign.center,
              style: theme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spacingMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _summaryRow('DESTINATION', Icons.place, destination),
                    _summaryRow(
                      'ROUTE DESCRIPTION',
                      Icons.route,
                      _summaryText(hike['route']),
                    ),
                    _summaryRow(
                      'DEPARTURE TIME',
                      Icons.play_circle_outline,
                      _summaryTime(hike['departure_time']),
                    ),
                    _summaryRow(
                      'EXPECTED RETURN TIME',
                      Icons.flag_outlined,
                      _summaryTime(hike['expected_return']),
                    ),
                    if (pointNames.isNotEmpty)
                      _summaryRow(
                        'INTERMEDIATE PASSAGE POINTS',
                        Icons.location_on_outlined,
                        pointNames.join(' → '),
                      ),
                    const Divider(color: AppColors.lightBorder),
                    PartyMembersSummary(hike: hike, showNotSpecified: true),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back, size: AppConstants.iconSizeMd),
              label: const Text('Back to Explore'),
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _summaryText(Object? value) =>
      value is String && value.trim().isNotEmpty
      ? value.trim()
      : AppConstants.emptyValue;

  String _summaryTime(Object? value) {
    final time = AppDateFormat.parseServerTime(value);
    return time == null ? AppConstants.emptyValue : _fmtDt(time);
  }

  Widget _summaryRow(String label, IconData icon, String value) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel(label, icon),
          const SizedBox(height: AppConstants.spacingXs),
          Text(value, style: textTheme.bodyMedium),
        ],
      ),
    );
  }

  Widget _formView() {
    final textTheme = Theme.of(context).textTheme;

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        children: [
          // Info banner
          Container(
            padding: const EdgeInsets.all(AppConstants.spacingCozy),
            color: AppColors.infoBadge,
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: AppColors.primary,
                  size: AppConstants.iconSizeMd,
                ),
                const SizedBox(width: AppConstants.spacingSm),
                Expanded(
                  child: Text(
                    'Register your planned hike so the hut warden '
                    'can monitor your safety on the trail.',
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),

          // Destination
          _sectionLabel('DESTINATION', Icons.place),
          const SizedBox(height: AppConstants.spacingTight),
          TextFormField(
            controller: _destinationCtrl,
            decoration: const InputDecoration(hintText: 'e.g. Monte Viso Base'),
            textInputAction: TextInputAction.next,
            validator: (v) => Validators.required(v, fieldName: 'Destination'),
          ),
          const SizedBox(height: AppConstants.spacingMd),

          // Route Description
          _sectionLabel('ROUTE DESCRIPTION', Icons.route),
          const SizedBox(height: AppConstants.spacingTight),
          TextFormField(
            controller: _routeCtrl,
            decoration: const InputDecoration(
              hintText: 'e.g. via the Chiaretto lake',
            ),
            textInputAction: TextInputAction.next,
            maxLines: 2,
            validator: (v) =>
                Validators.required(v, fieldName: 'Route description'),
          ),
          const SizedBox(height: AppConstants.spacingMd),

          // Passage Points
          _sectionLabel(
            'INTERMEDIATE PASSAGE POINTS',
            Icons.location_on_outlined,
          ),
          const SizedBox(height: AppConstants.spacingTight),
          PassagePointsField(
            points: _passagePoints,
            onChanged: (pts) => setState(() => _passagePoints = pts),
          ),
          const SizedBox(height: AppConstants.spacingMd),

          _sectionLabel('PARTY SIZE (OPTIONAL)', Icons.groups_outlined),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            'Include yourself in the total.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          TextFormField(
            controller: _partySizeCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              hintText: 'Number of hikers',
              errorMaxLines: AppConstants.validationMessageMaxLines,
            ),
            validator: _validatePartySize,
          ),
          const SizedBox(height: AppConstants.spacingMd),

          _sectionLabel('PARTY MEMBERS (OPTIONAL)', Icons.group_outlined),
          const SizedBox(height: AppConstants.spacingSm),
          PartyMembersField(
            onChanged: (people) => setState(() => _participants = people),
          ),
          const SizedBox(height: AppConstants.spacingMd),

          // Departure Time
          _sectionLabel('DEPARTURE TIME', Icons.play_circle_outline),
          const SizedBox(height: AppConstants.spacingTight),
          InkWell(
            onTap: () => _pickDateTime(isDeparture: true),
            child: InputDecorator(
              decoration: const InputDecoration(
                suffixIcon: Icon(Icons.schedule),
              ),
              child: Text(_fmtDt(_departureTime)),
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),

          // Expected Return
          _sectionLabel('EXPECTED RETURN TIME', Icons.flag_outlined),
          const SizedBox(height: AppConstants.spacingTight),
          InkWell(
            onTap: () => _pickDateTime(isDeparture: false),
            child: InputDecorator(
              decoration: const InputDecoration(
                suffixIcon: Icon(Icons.schedule),
              ),
              child: Text(_fmtDt(_expectedReturn)),
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),

          // Error
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(AppConstants.spacingCozy),
              color: AppColors.errorSurface,
              child: Text(
                _errorMessage!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
          ],

          // Submit
          ElevatedButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? const SizedBox(
                    width: AppConstants.iconSizeMd,
                    height: AppConstants.iconSizeMd,
                    child: CircularProgressIndicator(
                      strokeWidth: AppConstants.progressStrokeWidth,
                    ),
                  )
                : const Icon(Icons.hiking, size: AppConstants.iconSizeMd),
            label: Text(_submitting ? 'Registering…' : 'Register Hike'),
          ),
          const SizedBox(height: AppConstants.spacingLg),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: AppConstants.iconSizeSm, color: AppColors.primary),
        const SizedBox(width: AppConstants.spacingTight),
        Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: AppColors.secondary),
        ),
      ],
    );
  }
}
