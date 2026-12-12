import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../core/helpers.dart';

/// Money and schedule policy for one boarding house.
///
/// Defaults match the Phase 0 migration and are intentionally conservative
/// until the owner confirms them in the onboarding/settings flow.
class HouseRules {
  const HouseRules({
    this.advanceMonths = 1,
    this.depositMonths = 1,
    this.dueDay = 5,
    this.graceDays = 3,
    this.lateFee = 0,
    this.policyNote = '',
  });

  static const int minPolicyMonths = 0;
  static const int maxPolicyMonths = 3;
  static const int minDueDay = 1;
  static const int maxDueDay = 28;
  static const int minGraceDays = 0;
  static const int maxGraceDays = 15;
  static const int maxPolicyNoteLength = 500;

  final int advanceMonths;
  final int depositMonths;
  final int dueDay;
  final int graceDays;
  final double lateFee;
  final String policyNote;

  /// Total cash a tenant must prepare before moving in.
  ///
  /// The advance payment and the deposit are both measured in monthly rent.
  double moveInCost(double monthlyRate) {
    return (advanceMonths * monthlyRate) + (depositMonths * monthlyRate);
  }

  bool get isValid =>
      advanceMonths >= minPolicyMonths &&
      advanceMonths <= maxPolicyMonths &&
      depositMonths >= minPolicyMonths &&
      depositMonths <= maxPolicyMonths &&
      dueDay >= minDueDay &&
      dueDay <= maxDueDay &&
      graceDays >= minGraceDays &&
      graceDays <= maxGraceDays &&
      lateFee >= 0 &&
      policyNote.trim().length <= maxPolicyNoteLength;

  factory HouseRules.fromMap(Object? value) {
    if (value is! Map) {
      return const HouseRules();
    }
    final map = Map<String, dynamic>.from(value);
    return HouseRules(
      advanceMonths: (map['advanceMonths'] as num?)?.toInt() ?? 1,
      depositMonths: (map['depositMonths'] as num?)?.toInt() ?? 1,
      dueDay: (map['dueDay'] as num?)?.toInt() ?? 5,
      graceDays: (map['graceDays'] as num?)?.toInt() ?? 3,
      lateFee: (map['lateFee'] as num?)?.toDouble() ?? 0,
      policyNote: (map['policyNote'] as String?)?.trim() ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'advanceMonths': advanceMonths,
      'depositMonths': depositMonths,
      'dueDay': dueDay,
      'graceDays': graceDays,
      'lateFee': lateFee,
      'policyNote': policyNote.trim(),
    };
  }

  HouseRules copyWith({
    int? advanceMonths,
    int? depositMonths,
    int? dueDay,
    int? graceDays,
    double? lateFee,
    String? policyNote,
  }) {
    return HouseRules(
      advanceMonths: advanceMonths ?? this.advanceMonths,
      depositMonths: depositMonths ?? this.depositMonths,
      dueDay: dueDay ?? this.dueDay,
      graceDays: graceDays ?? this.graceDays,
      lateFee: lateFee ?? this.lateFee,
      policyNote: policyNote ?? this.policyNote,
    );
  }
}

/// One boarding house owned by one owner.
///
/// A boarding house has its own auto-generated Firestore document ID. The
/// owner is identified by [ownerId], which may own several houses. Rooms,
/// reservations, payments, and maintenance documents carry the house document
/// ID in their `houseId` field.
class BoardingHouse {
  const BoardingHouse({
    this.id = '',
    required this.ownerId,
    this.name = '',
    this.description = '',
    this.contactPhone = '',
    this.province = '',
    this.city = '',
    this.barangay = '',
    this.street = '',
    this.photoUrl,
    this.rules = const HouseRules(),
    required this.createdAt,
    DateTime? updatedAt,
    this.setupComplete = false,
    this.isActive = true,
    this.archived = false,
    this.migratedToHouseId,
    this.migration,
    this.migrationVersion,
    this.needsReview,
    this.reviewReasons,
  }) : updatedAt = updatedAt ?? createdAt;

  final String id;
  final String ownerId;
  final String name;
  final String description;
  final String contactPhone;
  final String province;
  final String city;
  final String barangay;
  final String street;
  final String? photoUrl;
  final HouseRules rules;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool setupComplete;
  final bool isActive;

  /// Archived legacy documents are kept for history but hidden from the app.
  /// The Phase F.5 migration copies a legacy owner-ID house to a new document
  /// and marks the old one archived instead of deleting it.
  final bool archived;
  final String? migratedToHouseId;

  /// Migration metadata written by the Phase 0 / Phase F.5 scripts.
  ///
  /// It is kept opaque so a normal owner edit round-trips it unchanged instead
  /// of deleting the audit trail on save.
  final Map<String, dynamic>? migration;
  final int? migrationVersion;
  final bool? needsReview;
  final List<String>? reviewReasons;

  /// The document ID, exposed under the schema field name.
  String get houseId => id;

  String get fullAddress {
    final parts = <String>[
      street,
      barangay,
      city,
      province,
    ].where((part) => part.trim().isNotEmpty).toList();
    return parts.join(', ');
  }

  double moveInCost(double monthlyRate) => rules.moveInCost(monthlyRate);

  /// True when the details needed to show the house to tenants are present.
  bool get hasRequiredDetails =>
      name.trim().isNotEmpty &&
      contactPhone.trim().isNotEmpty &&
      province.trim().isNotEmpty &&
      city.trim().isNotEmpty &&
      barangay.trim().isNotEmpty &&
      street.trim().isNotEmpty;

  /// Houses shown to tenants: active, complete, and not archived.
  bool get isVisibleToTenants =>
      isActive && setupComplete && hasRequiredDetails && !archived;

  bool get isValid =>
      ownerId.trim().isNotEmpty &&
      hasRequiredDetails &&
      name.trim().length <= AppConstants.maxNameLength &&
      description.trim().length <= AppConstants.maxDescriptionLength &&
      contactPhone.trim().length <= 30 &&
      street.trim().length <= AppConstants.maxStreetLength &&
      (photoUrl == null || photoUrl!.trim().length <= 500) &&
      rules.isValid;

  factory BoardingHouse.fromMap(String id, Map<String, dynamic> map) {
    final createdAt = AppHelpers.parseDate(map['createdAt']) ?? DateTime.now();
    final ownerId = (map['ownerId'] as String?)?.trim() ?? '';
    return BoardingHouse(
      id: id,
      // Legacy single-house documents used the owner UID as the document ID
      // and may not have stored ownerId yet.
      ownerId: ownerId.isEmpty ? id : ownerId,
      name: (map['name'] as String?)?.trim() ?? '',
      description: (map['description'] as String?)?.trim() ?? '',
      contactPhone: (map['contactPhone'] as String?)?.trim() ?? '',
      province: (map['province'] as String?)?.trim() ?? '',
      city: (map['city'] as String?)?.trim() ?? '',
      barangay: (map['barangay'] as String?)?.trim() ?? '',
      street: (map['street'] as String?)?.trim() ?? '',
      photoUrl: _nullableString(map['photoUrl']),
      // `houseRules` is the Phase F.5 name. `rules` is kept for documents
      // written before the multi-house migration.
      rules: HouseRules.fromMap(map['houseRules'] ?? map['rules']),
      createdAt: createdAt,
      updatedAt: AppHelpers.parseDate(map['updatedAt']) ?? createdAt,
      setupComplete: map['setupComplete'] == true,
      isActive: map['isActive'] != false,
      archived: map['archived'] == true,
      migratedToHouseId: _nullableString(map['migratedToHouseId']),
      migration: map['migration'] is Map
          ? Map<String, dynamic>.from(map['migration'] as Map)
          : null,
      migrationVersion: (map['migrationVersion'] as num?)?.toInt(),
      needsReview: map['needsReview'] is bool
          ? map['needsReview'] as bool
          : null,
      reviewReasons: map['reviewReasons'] is List
          ? (map['reviewReasons'] as List).whereType<String>().toList(
              growable: false,
            )
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    final ruleMap = rules.toMap();
    return <String, dynamic>{
      'houseId': id,
      'ownerId': ownerId,
      'name': name.trim(),
      'description': description.trim(),
      'contactPhone': contactPhone.trim(),
      'province': province.trim(),
      'city': city.trim(),
      'barangay': barangay.trim(),
      'street': street.trim(),
      'photoUrl': photoUrl,
      'houseRules': ruleMap,
      // Retained so older clients and the pre-migration rules can still read
      // the policy until the migration is fully rolled out.
      'rules': ruleMap,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      'setupComplete': setupComplete,
      'isActive': isActive,
      if (archived) 'archived': true,
      if (migratedToHouseId != null) 'migratedToHouseId': migratedToHouseId,
      if (migration != null) 'migration': migration,
      if (migrationVersion != null) 'migrationVersion': migrationVersion,
      if (needsReview != null) 'needsReview': needsReview,
      if (reviewReasons != null) 'reviewReasons': reviewReasons,
    };
  }

  BoardingHouse copyWith({
    String? id,
    String? ownerId,
    String? name,
    String? description,
    String? contactPhone,
    String? province,
    String? city,
    String? barangay,
    String? street,
    String? photoUrl,
    bool clearPhoto = false,
    HouseRules? rules,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? setupComplete,
    bool? isActive,
    bool? archived,
    String? migratedToHouseId,
    Map<String, dynamic>? migration,
    int? migrationVersion,
    bool? needsReview,
    List<String>? reviewReasons,
  }) {
    return BoardingHouse(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      name: name ?? this.name,
      description: description ?? this.description,
      contactPhone: contactPhone ?? this.contactPhone,
      province: province ?? this.province,
      city: city ?? this.city,
      barangay: barangay ?? this.barangay,
      street: street ?? this.street,
      photoUrl: clearPhoto ? null : (photoUrl ?? this.photoUrl),
      rules: rules ?? this.rules,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      setupComplete: setupComplete ?? this.setupComplete,
      isActive: isActive ?? this.isActive,
      archived: archived ?? this.archived,
      migratedToHouseId: migratedToHouseId ?? this.migratedToHouseId,
      migration: migration ?? this.migration,
      migrationVersion: migrationVersion ?? this.migrationVersion,
      needsReview: needsReview ?? this.needsReview,
      reviewReasons: reviewReasons ?? this.reviewReasons,
    );
  }
}

String? _nullableString(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}
