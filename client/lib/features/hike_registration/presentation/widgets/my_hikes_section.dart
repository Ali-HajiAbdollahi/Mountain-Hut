import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/error_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_date_format.dart';
import 'my_hike_card.dart';

class MyHikesSection extends StatefulWidget {
  /// The hikes are loaded again whenever [refreshToken] changes.
  const MyHikesSection({required this.api, this.refreshToken = 0, super.key});
  final MountainHutApi api;
  final int refreshToken;
  @override
  State<MyHikesSection> createState() => _MyHikesSectionState();
}

class _MyHikesSectionState extends State<MyHikesSection> {
  static const _loadFailed = "We couldn't load your hikes. Please try again.";
  static const _invalidHike =
      "We couldn't identify this hike. Refresh your hikes and try again.";
  static const _confirmFailed =
      "We couldn't confirm your safe arrival. Please try again.";
  static const _cancelFailed =
      "We couldn't cancel this hike. Please try again.";
  static const _hikeNotFound =
      'This hike could not be found. It may already be closed, so refresh your hikes.';
  static const _arrivalConfirmed = 'Your safe arrival has been confirmed.';
  static const _hikeCancelled = 'Your hike has been cancelled.';
  static const _noOpenHikes = 'No open hikes.';
  static const _retryLabel = 'Retry';

  List<Map<String, dynamic>> _hikes = [];
  bool _loading = true;
  bool _hasLoaded = false;
  int _loadSequence = 0;
  int? _busy;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MyHikesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _load();
  }

  Future<void> _load() async {
    final sequence = ++_loadSequence;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.myOpenHikes();
      if (!mounted || sequence != _loadSequence) return;
      setState(() {
        _hikes = result;
        _hasLoaded = true;
      });
    } catch (e) {
      if (!mounted || sequence != _loadSequence) return;
      final message = ErrorMessages.resolve(e, fallback: _loadFailed);
      // Hikes already on screen stay visible when only the refresh fails.
      if (_hasLoaded) {
        _showMessage(message);
      } else {
        setState(() => _error = message);
      }
    } finally {
      if (mounted && sequence == _loadSequence) {
        setState(() => _loading = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// The hike id as a positive integer, or null when the server data is malformed.
  int? _idOf(Map<String, dynamic> hike) {
    final id = hike['hID'];
    if (id is! num || !id.isFinite || id != id.truncate() || id <= 0) {
      return null;
    }
    return id.toInt();
  }

  /// An unreadable departure time counts as started.
  bool _notStartedYet(Map<String, dynamic> hike) {
    final departure = AppDateFormat.parseServerTime(hike['departure_time']);
    return departure != null && departure.isAfter(DateTime.now());
  }

  Future<bool> _askConfirmation({
    required bool cancelling,
    required Object? destination,
  }) async {
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppConstants.radiusMd),
    );
    const buttonPadding = EdgeInsets.symmetric(
      horizontal: AppConstants.spacingSm,
    );
    final where = destination is String && destination.trim().isNotEmpty
        ? ' to ${destination.trim()}'
        : '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        ),
        title: Text(cancelling ? 'Cancel this hike?' : 'Confirm safe arrival?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              cancelling
                  ? 'Your hike$where hasn\'t started yet. '
                        'Cancelling it will let the hut know not to expect you.'
                  : 'Let the hut know you\'ve safely finished your hike$where '
                        'and no follow-up is needed.',
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      shape: buttonShape,
                      padding: buttonPadding,
                    ),
                    child: Text(
                      cancelling ? 'Keep Hike' : 'Keep Open',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSm),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      shape: buttonShape,
                      padding: buttonPadding,
                      backgroundColor: cancelling ? AppColors.danger : null,
                    ),
                    child: Text(
                      cancelling ? 'Cancel Hike' : 'Confirm',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return confirmed == true;
  }

  Future<void> _confirm(Map<String, dynamic> hike) async {
    if (_busy != null) return;
    final id = _idOf(hike);
    if (id == null) {
      _showMessage(_invalidHike);
      return;
    }
    final cancelling = _notStartedYet(hike);
    final confirmed = await _askConfirmation(
      cancelling: cancelling,
      destination: hike['destination'],
    );
    if (!mounted || !confirmed) return;
    setState(() => _busy = id);
    try {
      await widget.api.confirmSafeArrival(id);
      if (!mounted) return;
      setState(() => _hikes.removeWhere((h) => _idOf(h) == id));
      _showMessage(cancelling ? _hikeCancelled : _arrivalConfirmed);
    } catch (e) {
      if (mounted) {
        _showMessage(
          ErrorMessages.resolve(
            e,
            fallback: cancelling ? _cancelFailed : _confirmFailed,
            notFound: _hikeNotFound,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('My Hikes', style: textTheme.titleLarge)),
                IconButton(
                  onPressed: _loading || _busy != null ? null : _load,
                  tooltip: 'Refresh hikes',
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(
                  AppConstants.spacingSm + AppConstants.spacingXs,
                ),
                color: AppColors.errorSurface,
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
              TextButton(
                onPressed: _loading ? null : _load,
                child: const Text(_retryLabel),
              ),
            ] else if (_hasLoaded && _hikes.isEmpty)
              Text(
                _noOpenHikes,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              )
            else
              for (final hike in _hikes)
                Padding(
                  padding: const EdgeInsets.only(top: AppConstants.spacingMd),
                  child: MyHikeCard(
                    hike: hike,
                    upcoming: _notStartedYet(hike),
                    overdue: hike['overdue'] == true,
                    busy: _busy != null && _busy == _idOf(hike),
                    actionEnabled: _busy == null,
                    onAction: () => _confirm(hike),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
