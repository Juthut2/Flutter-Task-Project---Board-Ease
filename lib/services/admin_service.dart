import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../models/app_user.dart';
import '../models/boarding_house.dart';
import '../models/maintenance_request.dart';
import '../models/payment.dart';
import '../models/reservation.dart';
import '../models/review.dart';
import '../models/room.dart';

/// Read-only, platform-wide data for the administrator dashboard.
///
/// Admin accounts are created only through the Firebase console; the app never
/// offers public administrator registration. The security rules allow admin
/// reads but no admin writes, so this service has no mutation methods.
class AdminService {
  AdminService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Stream<List<AppUser>> watchUsers() {
    return _firestore
        .collection(AppConstants.usersCollection)
        .snapshots()
        .map(
          (snapshot) => parseDocuments(
            _entries(snapshot.docs),
            fromMap: AppUser.fromMap,
            timestamp: (user) => user.createdAt,
          ),
        );
  }

  Stream<List<BoardingHouse>> watchHouses() {
    return _firestore
        .collection(AppConstants.boardingHousesCollection)
        .snapshots()
        .map(
          (snapshot) => parseDocuments(
            _entries(snapshot.docs),
            fromMap: BoardingHouse.fromMap,
            timestamp: (house) => house.createdAt,
          ),
        );
  }

  Stream<List<Room>> watchRooms() {
    return _firestore
        .collection(AppConstants.roomsCollection)
        .snapshots()
        .map(
          (snapshot) => parseDocuments(
            _entries(snapshot.docs),
            fromMap: Room.fromMap,
            timestamp: (room) => room.createdAt,
          ),
        );
  }

  Stream<List<Reservation>> watchReservations() {
    return _firestore
        .collection(AppConstants.reservationsCollection)
        .snapshots()
        .map(
          (snapshot) => parseDocuments(
            _entries(snapshot.docs),
            fromMap: Reservation.fromMap,
            timestamp: (reservation) => reservation.createdAt,
          ),
        );
  }

  Stream<List<Payment>> watchPayments() {
    return _firestore
        .collection(AppConstants.paymentsCollection)
        .snapshots()
        .map(
          (snapshot) => parseDocuments(
            _entries(snapshot.docs),
            fromMap: Payment.fromMap,
            timestamp: (payment) => payment.createdAt,
          ),
        );
  }

  Stream<List<MaintenanceRequest>> watchMaintenance() {
    return _firestore
        .collection(AppConstants.maintenanceCollection)
        .snapshots()
        .map(
          (snapshot) => parseDocuments(
            _entries(snapshot.docs),
            fromMap: MaintenanceRequest.fromMap,
            timestamp: (request) => request.createdAt,
          ),
        );
  }

  Stream<List<Review>> watchReviews() {
    return _firestore
        .collection(AppConstants.reviewsCollection)
        .snapshots()
        .map(
          (snapshot) => parseDocuments(
            _entries(snapshot.docs),
            fromMap: Review.fromMap,
            timestamp: (review) => review.updatedAt,
          ),
        );
  }

  /// Parses and sorts one Firestore collection snapshot. Kept generic so the
  /// collection-to-model mapping can be exercised without Firebase plugins.
  static List<T> parseDocuments<T>(
    Iterable<MapEntry<String, Map<String, dynamic>>> entries, {
    required T Function(String id, Map<String, dynamic> data) fromMap,
    required DateTime Function(T item) timestamp,
  }) {
    final items = entries
        .map((entry) => fromMap(entry.key, entry.value))
        .toList();
    items.sort((a, b) => timestamp(b).compareTo(timestamp(a)));
    return items;
  }

  static Iterable<MapEntry<String, Map<String, dynamic>>> _entries(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
  ) => documents.map((document) => MapEntry(document.id, document.data()));
}
