import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/address_selection.dart';
import '../../core/constants.dart';
import '../../core/helpers.dart';
import '../../models/boarding_house.dart';
import '../../models/room.dart';
import '../../models/room_payment_methods.dart';
import '../../models/tenant_snapshot.dart';
import '../../providers/boarding_house_provider.dart';
import '../../providers/rooms_provider.dart';
import '../../services/room_service.dart';
import '../../widgets/psgc_address_fields.dart';
import '../../widgets/room_basics_fields.dart';
import '../../widgets/room_house_fields.dart';
import '../../widgets/room_payment_fields.dart';
import '../../widgets/room_photo_picker.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/success_dialog.dart';

class RoomFormScreen extends StatefulWidget {
  const RoomFormScreen({
    super.key,
    required this.ownerId,
    this.room,
    this.houseId,
  });

  final String ownerId;
  final Room? room;

  /// Defaults to the selected house when adding a room.
  final String? houseId;

  @override
  State<RoomFormScreen> createState() => _RoomFormScreenState();
}

class _RoomFormScreenState extends State<RoomFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _rateController = TextEditingController();
  final TextEditingController _depositController = TextEditingController();
  final TextEditingController _capacityController = TextEditingController();
  final TextEditingController _amenitiesController = TextEditingController();
  final TextEditingController _rulesController = TextEditingController();

  late List<String> _photos;
  late AddressSelection _address;
  late RoomPaymentMethods _paymentMethods;
  late String _houseId;
  bool _saving = false;

  bool get _isEditing => widget.room != null;

  @override
  void initState() {
    super.initState();
    final room = widget.room;
    _nameController.text = room?.name ?? '';
    _descriptionController.text = room?.description ?? '';
    _rateController.text = _numberText(room?.monthlyRate ?? 0);
    _depositController.text = _numberText(room?.deposit ?? 0);
    _capacityController.text = '${room?.capacity ?? 1}';
    _amenitiesController.text = room?.amenities.join(', ') ?? '';
    _rulesController.text = room?.rules ?? '';
    _photos = List<String>.of(room?.photos ?? const <String>[]);
    _paymentMethods = room?.paymentMethods ?? const RoomPaymentMethods();
    final houses = context.read<BoardingHouseProvider>();
    final selectedHouse = houses.house;
    _houseId =
        (room?.effectiveHouseId.isNotEmpty ?? false
            ? room!.effectiveHouseId
            : widget.houseId?.trim().isNotEmpty == true
            ? widget.houseId!.trim()
            : selectedHouse?.id) ??
        '';
    _address = AddressSelection(
      province: room?.province ?? selectedHouse?.province ?? '',
      city: room?.city ?? selectedHouse?.city ?? '',
      barangay: room?.barangay ?? selectedHouse?.barangay ?? '',
      street: room?.street ?? selectedHouse?.street ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _rateController.dispose();
    _depositController.dispose();
    _capacityController.dispose();
    _amenitiesController.dispose();
    _rulesController.dispose();
    super.dispose();
  }

  String _numberText(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  BoardingHouse? _houseById(List<BoardingHouse> houses) {
    for (final house in houses) {
      if (house.id == _houseId) return house;
    }
    return houses.isEmpty ? null : houses.first;
  }

  List<String> _parseAmenities(String value) {
    return value
        .split(RegExp(r'[,\n]'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_address.isComplete) {
      _showError('Select a province, city, barangay, and street address.');
      return;
    }
    if (_houseId.trim().isEmpty) {
      _showError('Choose the boarding house for this room.');
      return;
    }
    final amenities = _parseAmenities(_amenitiesController.text);
    if (amenities.length > AppConstants.maxAmenities) {
      _showError('Add at most ${AppConstants.maxAmenities} amenities.');
      return;
    }

    final existing = widget.room;
    final room = Room(
      id: existing?.id ?? '',
      ownerId: existing?.ownerId ?? widget.ownerId,
      houseId: _houseId.trim(),
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      monthlyRate: double.parse(
        _rateController.text.trim().replaceAll(',', ''),
      ),
      deposit: double.parse(_depositController.text.trim().replaceAll(',', '')),
      capacity: int.parse(_capacityController.text.trim()),
      amenities: amenities,
      rules: _rulesController.text.trim(),
      photos: List<String>.unmodifiable(_photos),
      status: existing?.status ?? RoomStatus.available,
      province: _address.province,
      city: _address.city,
      barangay: _address.barangay,
      street: _address.street.trim(),
      tenantId: existing?.tenantId,
      tenantSnapshot: existing?.tenantSnapshot ?? const TenantSnapshot(),
      paymentMethods: _paymentMethods,
      createdAt: existing?.createdAt ?? DateTime.now(),
      updatedAt: existing == null ? null : DateTime.now(),
    );

    setState(() => _saving = true);
    try {
      final provider = context.read<RoomsProvider>();
      if (existing == null) {
        await provider.createRoom(room);
      } else {
        await provider.updateRoom(room);
      }
      if (!mounted) return;
      await SuccessDialog.show(
        context,
        title: existing == null ? 'Room added!' : 'Room updated!',
        message: existing == null
            ? 'Tenants can now find and reserve this room.'
            : 'Your room details are up to date.',
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on RoomFailure catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Could not save the room. Check your connection and retry.');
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
    final room = widget.room;
    final houseProvider = context.watch<BoardingHouseProvider>();
    final houses = houseProvider.houses;
    final selectedHouse = _houseById(houses);
    // The house list can finish loading after the form opens. Adopt the first
    // available house once so the form never silently saves without one.
    if (room == null &&
        _houseId.trim().isEmpty &&
        selectedHouse != null &&
        houses.any((house) => house.id == selectedHouse.id)) {
      _houseId = selectedHouse.id;
      if (!_address.isComplete) {
        _address = AddressSelection(
          province: selectedHouse.province,
          city: selectedHouse.city,
          barangay: selectedHouse.barangay,
          street: selectedHouse.street,
        );
      }
    }
    final canChangeHouse = room == null;
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit room' : 'Add room')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: <Widget>[
            const SectionHeader(
              title: 'Boarding house',
              subtitle: 'Rooms always belong to one of your houses',
            ),
            const SizedBox(height: 12),
            if (houses.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Add a boarding house before creating rooms.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: houses.any((house) => house.id == _houseId)
                    ? _houseId
                    : selectedHouse?.id,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'House',
                  prefixIcon: Icon(Icons.apartment_rounded),
                  helperText: 'Switch houses from the dashboard at any time.',
                ),
                items: houses
                    .map(
                      (house) => DropdownMenuItem<String>(
                        value: house.id,
                        child: Text(
                          house.name.isEmpty ? 'Unnamed house' : house.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: canChangeHouse && !_saving
                    ? (value) {
                        if (value == null) return;
                        setState(() {
                          _houseId = value;
                          final house = _houseById(houses);
                          if (house != null) {
                            _address = AddressSelection(
                              province: house.province,
                              city: house.city,
                              barangay: house.barangay,
                              street: house.street,
                            );
                          }
                        });
                      }
                    : null,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Choose a boarding house'
                    : null,
              ),
            const SizedBox(height: 22),
            RoomBasicsFields(
              nameController: _nameController,
              descriptionController: _descriptionController,
              rateController: _rateController,
              depositController: _depositController,
              capacityController: _capacityController,
            ),
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Location',
              subtitle: 'Address details from the PSGC directory',
            ),
            const SizedBox(height: 12),
            PsgcAddressFields(
              key: ValueKey<String>('room-address-$_houseId'),
              enabled: !_saving,
              initialProvince: _address.province,
              initialCity: _address.city,
              initialBarangay: _address.barangay,
              initialStreet: _address.street,
              onChanged: (value) => _address = value,
            ),
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Photos',
              subtitle: 'Upload clear photos of the room and building',
            ),
            const SizedBox(height: 12),
            RoomPhotoPicker(
              photos: _photos,
              onChanged: (value) => setState(() => _photos = value),
            ),
            const SizedBox(height: 22),
            RoomHouseFields(
              amenitiesController: _amenitiesController,
              rulesController: _rulesController,
            ),
            const SizedBox(height: 22),
            RoomPaymentFields(
              initial: _paymentMethods,
              onChanged: (value) => _paymentMethods = value,
            ),
            if (room != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: <Widget>[
                      StatusChip.room(room.status),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Status changes automatically when you approve a '
                          'reservation or mark a room available.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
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
              label: Text(_saving ? 'Saving...' : 'Save room'),
            ),
          ],
        ),
      ),
    );
  }
}
