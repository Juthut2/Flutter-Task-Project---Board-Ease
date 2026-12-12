import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/helpers.dart';
import 'room_payment_methods.dart';
import 'tenant_snapshot.dart';

enum RoomStatus {
  available('available', 'Available'),
  reserved('reserved', 'Reserved'),
  occupied('occupied', 'Occupied');

  const RoomStatus(this.value, this.label);

  final String value;
  final String label;

  static RoomStatus fromValue(String? value) {
    return values.firstWhere(
      (status) => status.value == value,
      orElse: () => RoomStatus.available,
    );
  }
}

class Room {
  const Room({
    this.id = '',
    required this.ownerId,
    this.houseId = '',
    required this.name,
    this.description = '',
    required this.monthlyRate,
    required this.deposit,
    required this.capacity,
    this.amenities = const <String>[],
    this.rules = '',
    this.photos = const <String>[],
    required this.status,
    this.province = '',
    this.city = '',
    this.barangay = '',
    this.street = '',
    this.tenantId,
    this.tenantSnapshot = const TenantSnapshot(),
    this.paymentMethods = const RoomPaymentMethods(),
    required this.createdAt,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  final String id;
  final String ownerId;
  final String houseId;
  final String name;
  final String description;
  final double monthlyRate;
  final double deposit;
  final int capacity;
  final List<String> amenities;
  final String rules;
  final List<String> photos;
  final RoomStatus status;
  final String province;
  final String city;
  final String barangay;
  final String street;
  final String? tenantId;
  final TenantSnapshot tenantSnapshot;
  final RoomPaymentMethods paymentMethods;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Schema alias for the room name.
  String get roomName => name;

  /// Migration-era rooms without `houseId` belong to their owner's only house.
  String get effectiveHouseId =>
      houseId.trim().isEmpty ? ownerId : houseId.trim();

  String get tenantName => tenantSnapshot.name;

  String get tenantPhone => tenantSnapshot.phone;

  String? get tenantPhotoUrl => tenantSnapshot.photoUrl;

  bool get isAvailable => status == RoomStatus.available;

  String get coverPhoto => photos.isEmpty ? '' : photos.first;

  String get fullAddress {
    final parts = <String>[
      street,
      barangay,
      city,
      province,
    ].where((part) => part.trim().isNotEmpty).toList();
    return parts.join(', ');
  }

  factory Room.fromMap(String id, Map<String, dynamic> map) {
    return Room(
      id: id,
      ownerId: (map['ownerId'] as String?)?.trim() ?? '',
      houseId:
          (map['houseId'] as String?)?.trim() ??
          (map['ownerId'] as String?)?.trim() ??
          '',
      name: (map['name'] as String?)?.trim() ?? '',
      description: (map['description'] as String?)?.trim() ?? '',
      monthlyRate: (map['monthlyRate'] as num?)?.toDouble() ?? 0,
      deposit: (map['deposit'] as num?)?.toDouble() ?? 0,
      capacity: (map['capacity'] as num?)?.toInt() ?? 1,
      amenities: _stringList(map['amenities']),
      rules: (map['rules'] as String?)?.trim() ?? '',
      photos: _stringList(map['photos']),
      status: RoomStatus.fromValue(map['status'] as String?),
      province: (map['province'] as String?)?.trim() ?? '',
      city: (map['city'] as String?)?.trim() ?? '',
      barangay: (map['barangay'] as String?)?.trim() ?? '',
      street: (map['street'] as String?)?.trim() ?? '',
      tenantId: (map['tenantId'] as String?)?.trim(),
      tenantSnapshot: TenantSnapshot.fromMap(map),
      paymentMethods: RoomPaymentMethods.fromMap(map['paymentMethods']),
      createdAt: AppHelpers.parseDate(map['createdAt']) ?? DateTime.now(),
      updatedAt: AppHelpers.parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'ownerId': ownerId,
      'houseId': effectiveHouseId,
      'name': name.trim(),
      'description': description.trim(),
      'monthlyRate': monthlyRate,
      'deposit': deposit,
      'capacity': capacity,
      'amenities': amenities,
      'rules': rules.trim(),
      'photos': photos,
      'status': status.value,
      'province': province.trim(),
      'city': city.trim(),
      'barangay': barangay.trim(),
      'street': street.trim(),
      'tenantId': tenantId,
      ...tenantSnapshot.toMap(),
      'paymentMethods': paymentMethods.toMap(),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Room copyWith({
    String? id,
    String? ownerId,
    String? houseId,
    String? name,
    String? description,
    double? monthlyRate,
    double? deposit,
    int? capacity,
    List<String>? amenities,
    String? rules,
    List<String>? photos,
    RoomStatus? status,
    String? province,
    String? city,
    String? barangay,
    String? street,
    String? tenantId,
    bool clearTenant = false,
    TenantSnapshot? tenantSnapshot,
    RoomPaymentMethods? paymentMethods,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Room(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      houseId: houseId ?? this.houseId,
      name: name ?? this.name,
      description: description ?? this.description,
      monthlyRate: monthlyRate ?? this.monthlyRate,
      deposit: deposit ?? this.deposit,
      capacity: capacity ?? this.capacity,
      amenities: amenities ?? this.amenities,
      rules: rules ?? this.rules,
      photos: photos ?? this.photos,
      status: status ?? this.status,
      province: province ?? this.province,
      city: city ?? this.city,
      barangay: barangay ?? this.barangay,
      street: street ?? this.street,
      tenantId: clearTenant ? null : (tenantId ?? this.tenantId),
      tenantSnapshot: tenantSnapshot ?? this.tenantSnapshot,
      paymentMethods: paymentMethods ?? this.paymentMethods,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

List<String> _stringList(Object? value) {
  if (value is! List) return const <String>[];
  return value
      .whereType<String>()
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList();
}
