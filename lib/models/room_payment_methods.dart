/// Payment options the owner accepts for a room.
///
/// Stored as a nested map on the room document so old rooms that do not have
/// payment details keep working (they simply parse to an empty configuration).
class RoomPaymentMethods {
  const RoomPaymentMethods({
    this.gcash = const GcashPaymentInfo(),
    this.bank = const BankPaymentInfo(),
    this.cash = const CashPaymentInfo(),
  });

  final GcashPaymentInfo gcash;
  final BankPaymentInfo bank;
  final CashPaymentInfo cash;

  bool get hasAny => gcash.enabled || bank.enabled || cash.enabled;

  int get enabledCount =>
      (gcash.enabled ? 1 : 0) + (bank.enabled ? 1 : 0) + (cash.enabled ? 1 : 0);

  List<String> get enabledLabels => <String>[
    if (gcash.enabled) 'GCash',
    if (bank.enabled) 'Bank transfer',
    if (cash.enabled) 'Cash',
  ];

  factory RoomPaymentMethods.fromMap(Object? value) {
    final map = _asMap(value);
    return RoomPaymentMethods(
      gcash: GcashPaymentInfo.fromMap(map['gcash']),
      bank: BankPaymentInfo.fromMap(map['bank']),
      cash: CashPaymentInfo.fromMap(map['cash']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'gcash': gcash.toMap(),
      'bank': bank.toMap(),
      'cash': cash.toMap(),
    };
  }

  RoomPaymentMethods copyWith({
    GcashPaymentInfo? gcash,
    BankPaymentInfo? bank,
    CashPaymentInfo? cash,
  }) {
    return RoomPaymentMethods(
      gcash: gcash ?? this.gcash,
      bank: bank ?? this.bank,
      cash: cash ?? this.cash,
    );
  }
}

/// GCash account details shown to tenants before they upload proof.
class GcashPaymentInfo {
  const GcashPaymentInfo({
    this.enabled = false,
    this.accountName = '',
    this.mobileNumber = '',
    this.qrUrl = '',
  });

  final bool enabled;
  final String accountName;
  final String mobileNumber;
  final String qrUrl;

  bool get hasQr => qrUrl.isNotEmpty;

  factory GcashPaymentInfo.fromMap(Object? value) {
    final map = _asMap(value);
    return GcashPaymentInfo(
      enabled: _asBool(map['enabled']),
      accountName: _asString(map['accountName']),
      mobileNumber: _asString(map['mobileNumber']),
      qrUrl: _asString(map['qrUrl']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'enabled': enabled,
      'accountName': accountName.trim(),
      'mobileNumber': mobileNumber.trim(),
      'qrUrl': qrUrl.trim(),
    };
  }

  GcashPaymentInfo copyWith({
    bool? enabled,
    String? accountName,
    String? mobileNumber,
    String? qrUrl,
  }) {
    return GcashPaymentInfo(
      enabled: enabled ?? this.enabled,
      accountName: accountName ?? this.accountName,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      qrUrl: qrUrl ?? this.qrUrl,
    );
  }
}

/// Bank transfer details shown to tenants before they upload proof.
class BankPaymentInfo {
  const BankPaymentInfo({
    this.enabled = false,
    this.bankName = '',
    this.accountName = '',
    this.accountNumber = '',
    this.instructions = '',
  });

  final bool enabled;
  final String bankName;
  final String accountName;
  final String accountNumber;
  final String instructions;

  factory BankPaymentInfo.fromMap(Object? value) {
    final map = _asMap(value);
    return BankPaymentInfo(
      enabled: _asBool(map['enabled']),
      bankName: _asString(map['bankName']),
      accountName: _asString(map['accountName']),
      accountNumber: _asString(map['accountNumber']),
      instructions: _asString(map['instructions']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'enabled': enabled,
      'bankName': bankName.trim(),
      'accountName': accountName.trim(),
      'accountNumber': accountNumber.trim(),
      'instructions': instructions.trim(),
    };
  }

  BankPaymentInfo copyWith({
    bool? enabled,
    String? bankName,
    String? accountName,
    String? accountNumber,
    String? instructions,
  }) {
    return BankPaymentInfo(
      enabled: enabled ?? this.enabled,
      bankName: bankName ?? this.bankName,
      accountName: accountName ?? this.accountName,
      accountNumber: accountNumber ?? this.accountNumber,
      instructions: instructions ?? this.instructions,
    );
  }
}

/// Cash payment details shown to tenants before they upload proof.
class CashPaymentInfo {
  const CashPaymentInfo({this.enabled = false, this.instructions = ''});

  final bool enabled;
  final String instructions;

  factory CashPaymentInfo.fromMap(Object? value) {
    final map = _asMap(value);
    return CashPaymentInfo(
      enabled: _asBool(map['enabled']),
      instructions: _asString(map['instructions']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'enabled': enabled,
      'instructions': instructions.trim(),
    };
  }

  CashPaymentInfo copyWith({bool? enabled, String? instructions}) {
    return CashPaymentInfo(
      enabled: enabled ?? this.enabled,
      instructions: instructions ?? this.instructions,
    );
  }
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map(
      (key, mapValue) => MapEntry<String, dynamic>(key.toString(), mapValue),
    );
  }
  return const <String, dynamic>{};
}

String _asString(Object? value) => value is String ? value.trim() : '';

bool _asBool(Object? value) => value is bool && value;
