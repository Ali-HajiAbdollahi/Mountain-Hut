import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/hike_draft.dart';

class PartyMembersField extends StatefulWidget {
  const PartyMembersField({required this.onChanged, super.key});

  final ValueChanged<List<HikeParticipant>> onChanged;

  @override
  State<PartyMembersField> createState() => _PartyMembersFieldState();
}

class _PartyMemberEntry {
  String name = '';
  String phone = '';
}

class _PartyMembersFieldState extends State<PartyMembersField>
    with AutomaticKeepAliveClientMixin {
  final _entries = <_PartyMemberEntry>[];

  @override
  bool get wantKeepAlive => true;

  void _notify() {
    widget.onChanged([
      for (final entry in _entries)
        HikeParticipant(name: entry.name, phone: entry.phone),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'List any members you know — partial lists are fine.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        for (final entry in _entries)
          Padding(
            key: ObjectKey(entry),
            padding: const EdgeInsets.only(bottom: AppConstants.spacingMd),
            child: Container(
              padding: const EdgeInsets.all(AppConstants.spacingSm),
              decoration: BoxDecoration(
                color: AppColors.lightControl,
                borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                border: Border.all(color: AppColors.lightBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: AppConstants.spacingMd),
                    child: Icon(Icons.person_outline, color: AppColors.primary),
                  ),
                  const SizedBox(width: AppConstants.spacingSm),
                  Expanded(
                    child: Column(
                      children: [
                        TextFormField(
                          initialValue: entry.name,
                          autovalidateMode: AutovalidateMode.always,
                          decoration: const InputDecoration(
                            hintText: 'Party member name',
                            fillColor: AppColors.surface,
                            errorMaxLines:
                                AppConstants.validationMessageMaxLines,
                          ),
                          onChanged: (value) {
                            entry.name = value;
                            _notify();
                          },
                          validator: (value) {
                            final name = value?.trim() ?? '';
                            if (name.isEmpty && entry.phone.trim().isNotEmpty) {
                              return 'Enter a name for this phone number.';
                            }
                            if (name.length >
                                HikeDraft.maxParticipantNameLength) {
                              return 'Name must be at most ${HikeDraft.maxParticipantNameLength} characters.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppConstants.spacingTight),
                        TextFormField(
                          initialValue: entry.phone,
                          keyboardType: TextInputType.phone,
                          autovalidateMode: AutovalidateMode.always,
                          decoration: const InputDecoration(
                            hintText: 'Phone (optional)',
                            fillColor: AppColors.surface,
                            errorMaxLines:
                                AppConstants.validationMessageMaxLines,
                          ),
                          onChanged: (value) {
                            entry.phone = value;
                            _notify();
                          },
                          validator: (value) =>
                              (value?.trim().length ?? 0) >
                                  HikeDraft.maxParticipantPhoneLength
                              ? 'Phone must be at most ${HikeDraft.maxParticipantPhoneLength} characters.'
                              : null,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      color: AppColors.danger,
                    ),
                    tooltip: 'Remove party member',
                    onPressed: () {
                      setState(() => _entries.remove(entry));
                      _notify();
                    },
                  ),
                ],
              ),
            ),
          ),
        TextButton.icon(
          onPressed: _entries.length < HikeDraft.maxParticipants
              ? () {
                  setState(() => _entries.add(_PartyMemberEntry()));
                  _notify();
                }
              : null,
          icon: const Icon(Icons.add),
          label: const Text('Add Party Member'),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
          ),
        ),
        if (_entries.length == HikeDraft.maxParticipants)
          Text(
            'You can list up to ${HikeDraft.maxParticipants} participants.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
