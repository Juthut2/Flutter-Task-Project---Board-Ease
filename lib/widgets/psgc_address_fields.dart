import 'package:material_ui/material_ui.dart';

import '../core/address_selection.dart';
import '../services/psgc_service.dart';
import 'psgc_address_form_view.dart';

/// Cascading PSGC province, city, and barangay dropdowns plus a street field.
class PsgcAddressFields extends StatefulWidget {
  const PsgcAddressFields({
    super.key,
    required this.onChanged,
    this.initialProvince = '',
    this.initialCity = '',
    this.initialBarangay = '',
    this.initialStreet = '',
    this.enabled = true,
  });

  final ValueChanged<AddressSelection> onChanged;
  final String initialProvince;
  final String initialCity;
  final String initialBarangay;
  final String initialStreet;
  final bool enabled;

  @override
  State<PsgcAddressFields> createState() => _PsgcAddressFieldsState();
}

class _PsgcAddressFieldsState extends State<PsgcAddressFields> {
  final PsgcService _service = PsgcService();
  final TextEditingController _streetController = TextEditingController();

  List<PsgcOption> _provinces = const <PsgcOption>[];
  List<PsgcOption> _cities = const <PsgcOption>[];
  List<PsgcOption> _barangays = const <PsgcOption>[];
  String? _provinceCode;
  String? _cityCode;
  String? _barangayCode;
  // The stored names are kept separately from the option lists. A migrated
  // house can have an address that the PSGC lookup has not resolved yet (or
  // cannot resolve offline), and editing the street must not wipe it.
  late String _provinceName;
  late String _cityName;
  late String _barangayName;
  bool _loadingProvinces = true;
  bool _loadingCities = false;
  bool _loadingBarangays = false;
  String? _error;
  int _cityRequest = 0;
  int _barangayRequest = 0;

  @override
  void initState() {
    super.initState();
    _provinceName = widget.initialProvince;
    _cityName = widget.initialCity;
    _barangayName = widget.initialBarangay;
    _streetController.text = widget.initialStreet;
    _loadProvinces(showLoading: false);
  }

  @override
  void dispose() {
    _streetController.dispose();
    super.dispose();
  }

  Future<void> _loadProvinces({bool showLoading = true}) async {
    _cityRequest++;
    _barangayRequest++;
    if (showLoading) {
      setState(() {
        _loadingProvinces = true;
        _error = null;
      });
    }
    try {
      final provinces = await _service.fetchProvinces();
      if (!mounted) return;
      final match = PsgcOption.matchByName(provinces, _provinceName);
      setState(() {
        _provinces = provinces;
        _provinceCode = match?.code;
        if (match != null) _provinceName = match.name;
        _cities = const <PsgcOption>[];
        _cityCode = null;
        _barangays = const <PsgcOption>[];
        _barangayCode = null;
        _loadingProvinces = false;
        _loadingCities = false;
        _loadingBarangays = false;
      });
      _emit();
      if (match != null) {
        await _loadCities(match.code);
      }
    } on PsgcFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loadingProvinces = false;
      });
    }
  }

  Future<void> _loadCities(String provinceCode) async {
    final request = ++_cityRequest;
    _barangayRequest++;
    setState(() {
      _loadingCities = true;
      _error = null;
      _cities = const <PsgcOption>[];
      _cityCode = null;
      _barangays = const <PsgcOption>[];
      _barangayCode = null;
    });
    _emit();
    try {
      final cities = await _service.fetchCities(provinceCode);
      if (!mounted || request != _cityRequest) return;
      final match = PsgcOption.matchByName(cities, _cityName);
      setState(() {
        _cities = cities;
        _cityCode = match?.code;
        if (match != null) _cityName = match.name;
        _loadingCities = false;
      });
      _emit();
      if (match != null) {
        await _loadBarangays(match.code);
      }
    } on PsgcFailure catch (error) {
      if (!mounted || request != _cityRequest) return;
      setState(() {
        _error = error.message;
        _loadingCities = false;
      });
    }
  }

  Future<void> _loadBarangays(String cityCode) async {
    final request = ++_barangayRequest;
    setState(() {
      _loadingBarangays = true;
      _error = null;
      _barangays = const <PsgcOption>[];
      _barangayCode = null;
    });
    _emit();
    try {
      final barangays = await _service.fetchBarangays(cityCode);
      if (!mounted || request != _barangayRequest) return;
      final match = PsgcOption.matchByName(barangays, _barangayName);
      setState(() {
        _barangays = barangays;
        _barangayCode = match?.code;
        if (match != null) _barangayName = match.name;
        _loadingBarangays = false;
      });
      _emit();
    } on PsgcFailure catch (error) {
      if (!mounted || request != _barangayRequest) return;
      setState(() {
        _error = error.message;
        _loadingBarangays = false;
      });
    }
  }

  void _onProvinceChanged(String? code) {
    _cityRequest++;
    _barangayRequest++;
    setState(() {
      _provinceCode = code;
      _provinceName = PsgcOption.nameFor(_provinces, code);
      _cities = const <PsgcOption>[];
      _cityCode = null;
      _cityName = '';
      _barangays = const <PsgcOption>[];
      _barangayCode = null;
      _barangayName = '';
      _loadingCities = false;
      _loadingBarangays = false;
    });
    _emit();
    if (code != null) _loadCities(code);
  }

  void _onCityChanged(String? code) {
    _barangayRequest++;
    setState(() {
      _cityCode = code;
      _cityName = PsgcOption.nameFor(_cities, code);
      _barangays = const <PsgcOption>[];
      _barangayCode = null;
      _barangayName = '';
      _loadingBarangays = false;
    });
    _emit();
    if (code != null) _loadBarangays(code);
  }

  void _onBarangayChanged(String? code) {
    setState(() {
      _barangayCode = code;
      _barangayName = PsgcOption.nameFor(_barangays, code);
    });
    _emit();
  }

  void _retry() {
    if (_provinces.isEmpty) {
      _loadProvinces();
    } else if (_provinceCode != null && _cities.isEmpty) {
      _loadCities(_provinceCode!);
    } else if (_cityCode != null && _barangays.isEmpty) {
      _loadBarangays(_cityCode!);
    } else {
      _loadProvinces();
    }
  }

  void _emit() {
    if (!mounted) return;
    widget.onChanged(
      AddressSelection(
        province: _provinceName,
        city: _cityName,
        barangay: _barangayName,
        street: _streetController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PsgcAddressFormView(
      provinces: _provinces,
      cities: _cities,
      barangays: _barangays,
      provinceCode: _provinceCode,
      cityCode: _cityCode,
      barangayCode: _barangayCode,
      loadingProvinces: _loadingProvinces,
      loadingCities: _loadingCities,
      loadingBarangays: _loadingBarangays,
      enabled: widget.enabled,
      streetController: _streetController,
      error: _error,
      onRetry: _retry,
      onProvinceChanged: _onProvinceChanged,
      onCityChanged: _onCityChanged,
      onBarangayChanged: _onBarangayChanged,
      onStreetChanged: (_) => _emit(),
    );
  }
}
