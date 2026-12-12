import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/helpers.dart';
import '../core/validators.dart';

/// Shared gender dropdown and birthday picker for registration and editing.
///
/// The birthday is a read-only text field backed by the date picker, so the
/// label, value, and calendar icon never overlap.
class ProfileDetailsFields extends StatefulWidget {
  const ProfileDetailsFields({
    super.key,
    required this.gender,
    required this.onGenderChanged,
    required this.birthday,
    required this.onBirthdayChanged,
    this.enabled = true,
  });

  final String? gender;
  final ValueChanged<String> onGenderChanged;
  final DateTime? birthday;
  final ValueChanged<DateTime> onBirthdayChanged;
  final bool enabled;

  @override
  State<ProfileDetailsFields> createState() => _ProfileDetailsFieldsState();
}

class _ProfileDetailsFieldsState extends State<ProfileDetailsFields> {
  late final TextEditingController _birthdayController;
  final GlobalKey<FormFieldState<String>> _birthdayFieldKey =
      GlobalKey<FormFieldState<String>>();

  @override
  void initState() {
    super.initState();
    _birthdayController = TextEditingController(
      text: widget.birthday == null
          ? ''
          : AppHelpers.formatDate(widget.birthday),
    );
  }

  @override
  void didUpdateWidget(ProfileDetailsFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.birthday != widget.birthday) {
      _birthdayController.text = widget.birthday == null
          ? ''
          : AppHelpers.formatDate(widget.birthday);
    }
  }

  @override
  void dispose() {
    _birthdayController.dispose();
    super.dispose();
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final latest = DateTime(now.year, now.month, now.day);
    final earliest = DateTime(1900);
    var initial =
        widget.birthday ?? DateTime(now.year - AppConstants.minimumAge);
    if (initial.isBefore(earliest)) initial = earliest;
    if (initial.isAfter(latest)) initial = latest;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: earliest,
      lastDate: latest,
      helpText: 'Select your birthday',
    );
    if (picked == null) return;
    _birthdayController.text = AppHelpers.formatDate(picked);
    widget.onBirthdayChanged(picked);
    _birthdayFieldKey.currentState?.didChange(_birthdayController.text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DropdownButtonFormField<String>(
          // Rebuild the field when an external reset changes the selection.
          key: ValueKey<String>('gender-${widget.gender ?? 'none'}'),
          initialValue: widget.gender,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Gender',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
          items: AppConstants.genderOptions.entries
              .map(
                (entry) => DropdownMenuItem<String>(
                  value: entry.key,
                  child: Text(entry.value),
                ),
              )
              .toList(),
          onChanged: widget.enabled
              ? (value) {
                  if (value != null) widget.onGenderChanged(value);
                }
              : null,
          validator: (value) {
            if (value == null ||
                !AppConstants.genderOptions.containsKey(value)) {
              return 'Gender is required';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: _birthdayFieldKey,
          controller: _birthdayController,
          readOnly: true,
          enabled: widget.enabled,
          onTap: widget.enabled ? _pickBirthday : null,
          validator: (_) => Validators.birthday(widget.birthday),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: const InputDecoration(
            labelText: 'Birthday',
            hintText: 'Select your birthday',
            prefixIcon: Icon(Icons.cake_outlined),
            suffixIcon: Icon(Icons.calendar_today_rounded),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'You must be at least ${AppConstants.minimumAge} years old.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
