import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/address_selection.dart';
import '../../core/constants.dart';
import '../../core/helpers.dart';
import '../../core/validators.dart';
import '../../models/boarding_house.dart';
import '../../providers/auth_provider.dart';
import '../../providers/boarding_house_provider.dart';
import '../../services/boarding_house_service.dart';
import '../../widgets/house_rules_fields.dart';
import '../../widgets/photo_upload_field.dart';
import '../../widgets/psgc_address_fields.dart';
import '../../widgets/section_header.dart';
import '../../widgets/success_dialog.dart';

/// Onboarding and settings form for one owner's boarding house.
class OwnerHouseFormScreen extends StatefulWidget {
  const OwnerHouseFormScreen({
    super.key,
    required this.ownerId,
    this.house,
    this.isOnboarding = false,
  });

  final String ownerId;
  final BoardingHouse? house;
  final bool isOnboarding;

  @override
  State<OwnerHouseFormScreen> createState() => _OwnerHouseFormScreenState();
}

class _OwnerHouseFormScreenState extends State<OwnerHouseFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  late AddressSelection _address;
  late HouseRules _rules;
  String? _photoUrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final house = widget.house;
    _nameController.text = house?.name ?? '';
    _descriptionController.text = house?.description ?? '';
    _phoneController.text = house?.contactPhone ?? '';
    _photoUrl = house?.photoUrl;
    _rules = house?.rules ?? const HouseRules();
    _address = AddressSelection(
      province: house?.province ?? '',
      city: house?.city ?? '',
      barangay: house?.barangay ?? '',
      street: house?.street ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_address.isComplete) {
      _showError('Select a province, city, barangay, and street address.');
      return;
    }

    final existing = widget.house;
    final house = BoardingHouse(
      // New houses always receive an auto-generated Firestore document ID.
      id: existing?.id ?? '',
      ownerId: widget.ownerId,
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      contactPhone: _phoneController.text.trim(),
      province: _address.province,
      city: _address.city,
      barangay: _address.barangay,
      street: _address.street.trim(),
      photoUrl: _photoUrl,
      rules: _rules,
      createdAt: existing?.createdAt ?? DateTime.now(),
      setupComplete: true,
      isActive: existing?.isActive ?? true,
      // Round-trip server-written migration metadata. The rules require it to
      // stay unchanged when an owner edits a migrated house.
      archived: existing?.archived ?? false,
      migratedToHouseId: existing?.migratedToHouseId,
      migration: existing?.migration,
      migrationVersion: existing?.migrationVersion,
      needsReview: existing?.needsReview,
      reviewReasons: existing?.reviewReasons,
    );
    if (!house.isValid) {
      _showError('Check the house details and policy values before saving.');
      return;
    }

    setState(() => _saving = true);
    try {
      await context.read<BoardingHouseProvider>().saveHouse(house);
      if (!mounted) return;
      if (widget.isOnboarding) {
        AppHelpers.showSnackBar(context, 'Boarding house saved.');
        // Onboarding can be the AuthGate's home route or a form pushed over
        // the dashboard. Unwind to the root either way: the AuthGate rebuilds
        // from the completed provider state, and a pushed form cannot stay on
        // screen after a successful save.
        Navigator.of(context).popUntil((route) => route.isFirst);
        return;
      }
      await SuccessDialog.show(
        context,
        title: 'Boarding house updated!',
        message: 'Your house details and policies are up to date.',
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on BoardingHouseFailure catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError(
        'Could not save the boarding house. Check your connection and retry.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    AppHelpers.showSnackBar(context, message, isError: true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final editingIncompleteHouse = widget.isOnboarding && widget.house != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isOnboarding ? 'Set up your house' : 'Boarding house',
        ),
        actions: <Widget>[
          if (widget.isOnboarding)
            IconButton(
              tooltip: 'Sign out',
              onPressed: _saving
                  ? null
                  : () => context.read<AuthProvider>().signOut(),
              icon: const Icon(Icons.logout_rounded),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: <Widget>[
            if (widget.isOnboarding)
              Card(
                color: scheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        Icons.storefront_outlined,
                        color: scheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          editingIncompleteHouse
                              ? 'We restored your existing details. Review them '
                                    'and confirm your house policies to finish '
                                    'setting up.'
                              : 'Tell tenants about your boarding house. You can '
                                    'change these details later from Account.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (widget.isOnboarding) const SizedBox(height: 16),
            const SectionHeader(
              title: 'House details',
              subtitle: 'The name and contact tenants will see',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameController,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              maxLength: AppConstants.maxNameLength,
              decoration: const InputDecoration(
                labelText: 'Boarding house name',
                hintText: 'e.g. Rosalada Boarding House',
                prefixIcon: Icon(Icons.home_work_outlined),
              ),
              validator: (value) => Validators.required(
                value,
                field: 'Boarding house name',
                maxLength: AppConstants.maxNameLength,
              ),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _descriptionController,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 3,
              maxLength: AppConstants.maxDescriptionLength,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText:
                    'Describe the house, its surroundings, and house vibe',
                alignLabelWithHint: true,
              ),
              validator: (value) => Validators.optionalText(
                value,
                maxLength: AppConstants.maxDescriptionLength,
              ),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _phoneController,
              enabled: !_saving,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Contact phone',
                hintText: '09171234567',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: Validators.phone,
            ),
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Location',
              subtitle: 'Where tenants can find the boarding house',
            ),
            const SizedBox(height: 12),
            PsgcAddressFields(
              enabled: !_saving,
              initialProvince: _address.province,
              initialCity: _address.city,
              initialBarangay: _address.barangay,
              initialStreet: _address.street,
              onChanged: (value) => _address = value,
            ),
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'House photo',
              subtitle: 'Optional cover photo for your boarding house',
            ),
            const SizedBox(height: 12),
            PhotoUploadField(
              url: _photoUrl,
              onChanged: (value) => setState(() => _photoUrl = value),
              emptyLabel: 'Upload house photo',
              helperText: 'JPG, PNG, WebP, or HEIC. Maximum 5 MB.',
            ),
            const SizedBox(height: 22),
            HouseRulesFields(
              initial: _rules,
              enabled: !_saving,
              onChanged: (value) => _rules = value,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(
                _saving
                    ? 'Saving...'
                    : widget.isOnboarding
                    ? 'Finish setup'
                    : 'Save changes',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
