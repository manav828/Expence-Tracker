import 'package:expense_tracker/models/split_models.dart';
import 'package:expense_tracker/services/push_notification_service.dart';
import 'package:expense_tracker/services/split_service.dart';
import 'package:flutter_test/flutter_test.dart';

SplitMember _member({
  required String id,
  required String name,
  String? userId,
}) {
  return SplitMember(
    id: id,
    groupId: 'group-1',
    userId: userId,
    name: name,
    joinedAt: DateTime(2026, 12, 1),
  );
}

void main() {
  group('SplitService.buildExpenseNotificationRecipients', () {
    test('notifies only involved linked members and excludes actor and uninvolved members', () {
      final members = [
        _member(id: 'm-actor', name: 'Manav', userId: 'uid-actor'),
        _member(id: 'm-involved', name: 'Pankti', userId: 'uid-pankti'),
        _member(id: 'm-uninvolved', name: 'Rahul', userId: 'uid-rahul'),
        _member(id: 'm-zero', name: 'Krupa', userId: 'uid-krupa'),
        _member(id: 'm-placeholder', name: 'Guest', userId: null),
      ];

      final recipients = SplitService.buildExpenseNotificationRecipients(
        members: members,
        shares: {
          'm-actor': 100.0,
          'm-involved': 150.0,
          'm-zero': 0.0,
          'm-placeholder': 50.0,
        },
        paidByMemberId: 'm-actor',
        addedByMemberId: 'm-actor',
        currentUserId: 'uid-actor',
      );

      expect(recipients, [
        {
          'user_id': 'uid-pankti',
          'share_amount': 150.0,
          'is_payer': false,
        },
      ]);
    });

    test('includes linked payer even when their own share is zero or omitted', () {
      final members = [
        _member(id: 'm-actor', name: 'Manav', userId: 'uid-actor'),
        _member(id: 'm-payer', name: 'Pankti', userId: 'uid-pankti'),
        _member(id: 'm-friend', name: 'Rahul', userId: 'uid-rahul'),
      ];

      final recipients = SplitService.buildExpenseNotificationRecipients(
        members: members,
        shares: {
          'm-actor': 200.0,
          'm-friend': 200.0,
        },
        paidByMemberId: 'm-payer',
        addedByMemberId: 'm-actor',
        currentUserId: 'uid-actor',
      );

      expect(recipients, hasLength(2));
      expect(recipients, containsAll([
        {'user_id': 'uid-pankti', 'share_amount': 0.0, 'is_payer': true},
        {'user_id': 'uid-rahul', 'share_amount': 200.0, 'is_payer': false},
      ]));
    });

    test('deduplicates user ids and merges share amounts and payer flag', () {
      final members = [
        _member(id: 'm-actor', name: 'Manav', userId: 'uid-actor'),
        _member(id: 'm-dup-1', name: 'Pankti Phone', userId: 'uid-pankti'),
        _member(id: 'm-dup-2', name: 'Pankti Web', userId: 'uid-pankti'),
      ];

      final recipients = SplitService.buildExpenseNotificationRecipients(
        members: members,
        shares: {
          'm-actor': 100.0,
          'm-dup-1': 75.0,
          'm-dup-2': 25.0,
        },
        paidByMemberId: 'm-dup-2',
        addedByMemberId: 'm-actor',
        currentUserId: 'uid-actor',
      );

      expect(recipients, [
        {
          'user_id': 'uid-pankti',
          'share_amount': 100.0,
          'is_payer': true,
        },
      ]);
    });

    test('excludes currentUserId even when addedByMemberId has no userId', () {
      final members = [
        _member(id: 'm-local', name: 'Local Alias', userId: null),
        _member(id: 'm-me-linked', name: 'Manav', userId: 'uid-actor'),
        _member(id: 'm-other', name: 'Pankti', userId: 'uid-pankti'),
      ];

      final recipients = SplitService.buildExpenseNotificationRecipients(
        members: members,
        shares: {
          'm-me-linked': 100.0,
          'm-other': 100.0,
        },
        paidByMemberId: 'm-local',
        addedByMemberId: 'm-local',
        currentUserId: 'uid-actor',
      );

      expect(recipients, [
        {
          'user_id': 'uid-pankti',
          'share_amount': 100.0,
          'is_payer': false,
        },
      ]);
    });
  });

  group('PushNotificationService.tabIndexForNotificationType', () {
    test('routes split_expense to Expenses tab and reminders to Settle tab', () {
      expect(
        PushNotificationService.tabIndexForNotificationType('split_expense'),
        0,
      );
      expect(
        PushNotificationService.tabIndexForNotificationType('settlement_reminder'),
        1,
      );
      expect(PushNotificationService.tabIndexForNotificationType(null), 1);
    });
  });
}
