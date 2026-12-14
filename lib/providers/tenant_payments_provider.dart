import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/payment.dart';
import '../models/tenant_snapshot.dart';
import '../services/data_errors.dart';
import '../services/payment_service.dart';

/// Live payment history and submission state for the signed-in tenant.
class TenantPaymentsProvider extends ChangeNotifier {
  TenantPaymentsProvider({PaymentService? service})
    // ignore: prefer_initializing_formals
    : _service = service;

  PaymentService? _service;

  /// Created on first use so the provider is safe to construct before
  /// Firebase is initialised (for example in widget tests).
  PaymentService get _client => _service ??= PaymentService();

  StreamSubscription<List<Payment>>? _subscription;
  List<Payment> _payments = const <Payment>[];
  bool _isLoading = true;
  String? _errorMessage;
  String? _tenantId;
  AppUser? _user;
  int _generation = 0;
  bool _disposed = false;

  List<Payment> get payments => _payments;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// The tenant uid currently being watched, if any.
  String? get tenantId => _tenantId;

  /// Re-subscribes whenever the authenticated tenant changes and clears every
  /// cached payment on sign-out or when an owner is signed in.
  void syncWithUser(AppUser? user) {
    if (user == null || !user.isTenant || user.uid.isEmpty) {
      _user = null;
      _clear();
      return;
    }
    _user = user;
    if (user.uid == _tenantId) return;
    _payments = const <Payment>[];
    _tenantId = user.uid;
    _start(user.uid);
  }

  void watchMine(String tenantId, {bool force = false}) {
    if (tenantId.isEmpty) return;
    if (!force && _tenantId == tenantId && _subscription != null) return;
    if (_tenantId != tenantId) _payments = const <Payment>[];
    _tenantId = tenantId;
    _start(tenantId);
  }

  void retry() {
    final tenantId = _tenantId;
    if (tenantId == null) return;
    watchMine(tenantId, force: true);
  }

  void _start(String tenantId) {
    _subscription?.cancel();
    final generation = ++_generation;
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    _subscription = _client
        .watchTenantPayments(tenantId)
        .listen(
          (items) {
            if (generation != _generation) return;
            _payments = items;
            _isLoading = false;
            _errorMessage = null;
            _safeNotify();
          },
          onError: (Object error) {
            if (generation != _generation) return;
            logDataError(error);
            _subscription = null;
            _errorMessage = friendlyDataMessage(error);
            _isLoading = false;
            _safeNotify();
          },
          onDone: () {
            if (generation != _generation) return;
            _subscription = null;
            _isLoading = false;
            _safeNotify();
          },
        );
  }

  void _clear() {
    if (_tenantId == null &&
        _subscription == null &&
        _payments.isEmpty &&
        !_isLoading &&
        _errorMessage == null) {
      return;
    }
    _tenantId = null;
    _user = null;
    _subscription?.cancel();
    _subscription = null;
    _generation++;
    _payments = const <Payment>[];
    _isLoading = false;
    _errorMessage = null;
    _safeNotify();
  }

  Future<void> submit({
    required String roomId,
    required String houseId,
    required String ownerId,
    required double amount,
    required String month,
    required PaymentType paymentType,
    required PaymentMethod method,
    String? proofUrl,
    double? rentAmount,
    double? depositAmount,
    int rentMonths = 0,
    String? reservationId,
  }) {
    final tenantId = _tenantId;
    final user = _user;
    if (tenantId == null || user == null) {
      throw const PaymentFailure('Sign in again to submit a payment.');
    }
    return _client.submitPayment(
      Payment(
        roomId: roomId,
        houseId: houseId,
        ownerId: ownerId,
        tenantId: tenantId,
        tenantSnapshot: TenantSnapshot.fromUser(user),
        amount: amount,
        month: month,
        paymentType: paymentType,
        method: method,
        proofUrl: proofUrl,
        rentAmount: rentAmount,
        depositAmount: depositAmount,
        rentMonths: rentMonths,
        reservationId: reservationId,
        status: PaymentStatus.pending,
        createdAt: DateTime.now(),
      ),
    );
  }

  List<Payment> forRoom(String roomId) {
    return _payments.where((payment) => payment.roomId == roomId).toList();
  }

  /// Cancels the live stream and drops cached rows, e.g. on sign-out.
  void stop() => _clear();

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}
