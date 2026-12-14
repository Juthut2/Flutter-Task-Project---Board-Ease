import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/review.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/services/admin_service.dart';

void main() {
  final earlier = DateTime(2026, 1, 1);
  final later = DateTime(2026, 2, 1);

  group('AdminService collection parsing', () {
    test('users preserve the Admin role and sort newest first', () {
      final users = AdminService.parseDocuments<AppUser>(
        <MapEntry<String, Map<String, dynamic>>>[
          MapEntry('tenant-1', <String, dynamic>{
            'name': 'Tenant',
            'email': 'tenant@example.com',
            'role': 'tenant',
            'createdAt': earlier,
          }),
          MapEntry('admin-1', <String, dynamic>{
            'name': 'Admin',
            'email': 'admin@example.com',
            'role': 'admin',
            'createdAt': later,
          }),
        ],
        fromMap: AppUser.fromMap,
        timestamp: (user) => user.createdAt,
      );

      expect(users.map((user) => user.uid), <String>['admin-1', 'tenant-1']);
      expect(users.first.role, UserRole.admin);
      expect(users.last.role, UserRole.tenant);
    });

    test('houses and rooms map document IDs into their models', () {
      final houses = AdminService.parseDocuments<BoardingHouse>(
        <MapEntry<String, Map<String, dynamic>>>[
          MapEntry('house-1', <String, dynamic>{
            'ownerId': 'owner-1',
            'name': 'House One',
            'createdAt': earlier,
          }),
        ],
        fromMap: BoardingHouse.fromMap,
        timestamp: (house) => house.createdAt,
      );
      final rooms = AdminService.parseDocuments<Room>(
        <MapEntry<String, Map<String, dynamic>>>[
          MapEntry('room-1', <String, dynamic>{
            'ownerId': 'owner-1',
            'houseId': 'house-1',
            'name': 'Room One',
            'createdAt': later,
          }),
        ],
        fromMap: Room.fromMap,
        timestamp: (room) => room.createdAt,
      );

      expect(houses.single.id, 'house-1');
      expect(houses.single.ownerId, 'owner-1');
      expect(rooms.single.id, 'room-1');
      expect(rooms.single.houseId, 'house-1');
    });

    test('reservation and maintenance records preserve their references', () {
      final reservations = AdminService.parseDocuments<Reservation>(
        <MapEntry<String, Map<String, dynamic>>>[
          MapEntry('reservation-1', <String, dynamic>{
            'roomId': 'room-1',
            'houseId': 'house-1',
            'ownerId': 'owner-1',
            'tenantId': 'tenant-1',
            'status': 'approved',
            'moveInDate': earlier,
            'createdAt': later,
          }),
        ],
        fromMap: Reservation.fromMap,
        timestamp: (reservation) => reservation.createdAt,
      );
      final requests = AdminService.parseDocuments<MaintenanceRequest>(
        <MapEntry<String, Map<String, dynamic>>>[
          MapEntry('maintenance-1', <String, dynamic>{
            'roomId': 'room-1',
            'houseId': 'house-1',
            'ownerId': 'owner-1',
            'tenantId': 'tenant-1',
            'title': 'Leaking tap',
            'description': 'The tap leaks.',
            'status': 'pending',
            'createdAt': earlier,
          }),
        ],
        fromMap: MaintenanceRequest.fromMap,
        timestamp: (request) => request.createdAt,
      );

      expect(reservations.single.id, 'reservation-1');
      expect(reservations.single.status, ReservationStatus.approved);
      expect(requests.single.id, 'maintenance-1');
      expect(requests.single.roomId, 'room-1');
    });

    test('legacy payments and reviews retain their audit fields', () {
      final payments = AdminService.parseDocuments<Payment>(
        <MapEntry<String, Map<String, dynamic>>>[
          MapEntry('legacy-payment', <String, dynamic>{
            'roomId': 'room-1',
            'tenantId': 'tenant-1',
            'amount': 5000,
            'month': '2026-01',
            'status': 'verified',
            'createdAt': earlier,
          }),
        ],
        fromMap: Payment.fromMap,
        timestamp: (payment) => payment.createdAt,
      );
      final reviews = AdminService.parseDocuments<Review>(
        <MapEntry<String, Map<String, dynamic>>>[
          MapEntry('tenant-1__house__house-1', <String, dynamic>{
            'targetType': 'house',
            'houseId': 'house-1',
            'ownerId': 'owner-1',
            'tenantId': 'tenant-1',
            'reservationId': 'reservation-1',
            'stars': 5,
            'comment': 'Great place.',
            'createdAt': earlier,
            'updatedAt': later,
          }),
        ],
        fromMap: Review.fromMap,
        timestamp: (review) => review.updatedAt,
      );

      expect(payments.single.paymentType, PaymentType.monthly);
      expect(payments.single.verifiedAt, isNull);
      expect(reviews.single.id, 'tenant-1__house__house-1');
      expect(reviews.single.stars, 5);
      expect(reviews.single.updatedAt, later);
    });
  });
}
