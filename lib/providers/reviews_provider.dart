import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/tenant_rental.dart';
import '../models/app_user.dart';
import '../models/review.dart';
import '../services/data_errors.dart';
import '../services/review_service.dart';

/// Live reviews shared by tenant, owner, and admin screens.
///
/// Reviews are public to signed-in users, so one live list is filtered in
/// memory by house, room, owner, or tenant. Only the tenant who wrote a review
/// can update it; the security rules enforce that as well.
class ReviewsProvider extends ChangeNotifier {
  // ignore: prefer_initializing_formals
  ReviewsProvider({ReviewService? service}) : _service = service;

  ReviewService? _service;

  ReviewService get _client => _service ??= ReviewService();

  StreamSubscription<List<Review>>? _subscription;
  List<Review> _reviews = const <Review>[];
  String? _userId;
  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;

  List<Review> get reviews => _reviews;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// Starts or stops the live review list for the signed-in account.
  void syncWithUser(AppUser? user) {
    final userId = user?.uid ?? '';
    if (userId == _userId) return;
    _userId = userId;
    if (userId.isEmpty) {
      stop();
      _reviews = const <Review>[];
      _errorMessage = null;
      _isLoading = false;
      _safeNotify();
      return;
    }
    watchAll(force: true);
  }

  void watchAll({bool force = false}) {
    if (_userId == null || _userId!.isEmpty) {
      _reviews = const <Review>[];
      _isLoading = false;
      _safeNotify();
      return;
    }
    if (!force && _subscription != null) return;
    _subscription?.cancel();
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    _subscription = _client.watchAllReviews().listen(
      (items) {
        _reviews = items;
        _isLoading = false;
        _errorMessage = null;
        _safeNotify();
      },
      onError: (Object error) {
        _errorMessage = friendlyDataMessage(error);
        _isLoading = false;
        _safeNotify();
      },
      onDone: () {
        _isLoading = false;
        _safeNotify();
      },
    );
  }

  void retry() => watchAll(force: true);

  List<Review> forHouse(String houseId) {
    if (houseId.trim().isEmpty) return const <Review>[];
    return _reviews
        .where(
          (review) =>
              review.targetType == ReviewTarget.house &&
              review.houseId == houseId.trim(),
        )
        .toList(growable: false);
  }

  List<Review> forRoom(String roomId) {
    if (roomId.trim().isEmpty) return const <Review>[];
    return _reviews
        .where(
          (review) =>
              review.targetType == ReviewTarget.room &&
              review.roomId == roomId.trim(),
        )
        .toList(growable: false);
  }

  List<Review> forOwner(String ownerId) {
    if (ownerId.trim().isEmpty) return const <Review>[];
    return _reviews
        .where((review) => review.ownerId == ownerId.trim())
        .toList(growable: false);
  }

  List<Review> byTenant(String tenantId) {
    if (tenantId.trim().isEmpty) return const <Review>[];
    return _reviews
        .where((review) => review.tenantId == tenantId.trim())
        .toList(growable: false);
  }

  Review? reviewByTenant({
    required String tenantId,
    required ReviewTarget targetType,
    required String houseId,
    String? roomId,
  }) {
    for (final review in _reviews) {
      if (review.tenantId != tenantId) continue;
      if (review.targetType != targetType) continue;
      if (review.houseId != houseId) continue;
      if (targetType == ReviewTarget.room && review.roomId != roomId) continue;
      return review;
    }
    return null;
  }

  RatingSummary houseSummary(String houseId) {
    return RatingSummary.fromStars(
      forHouse(houseId).map((review) => review.stars),
    );
  }

  RatingSummary roomSummary(String roomId) {
    return RatingSummary.fromStars(
      forRoom(roomId).map((review) => review.stars),
    );
  }

  RatingSummary ownerSummary(String ownerId) {
    return RatingSummary.fromStars(
      forOwner(ownerId).map((review) => review.stars),
    );
  }

  Future<Review> submit({
    required ReviewTarget targetType,
    required String houseId,
    String? roomId,
    required String ownerId,
    required String tenantId,
    required String tenantName,
    required String reservationId,
    required int stars,
    required String comment,
  }) async {
    final review = await _client.submitReview(
      targetType: targetType,
      houseId: houseId,
      roomId: roomId,
      ownerId: ownerId,
      tenantId: tenantId,
      tenantName: tenantName,
      reservationId: reservationId,
      stars: stars,
      comment: comment,
    );
    // The live stream will deliver the new row. Updating the local cache now
    // keeps the screen responsive if the stream is momentarily delayed.
    final next = <Review>[
      review,
      ..._reviews.where((item) => item.id != review.id),
    ];
    next.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _reviews = next;
    _errorMessage = null;
    _safeNotify();
    return review;
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
