import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../core/errors/app_exception.dart';
import '../models/split_models.dart';
import 'database_service.dart';
import 'auth_service.dart';

enum SettlementReminderStatus {
  sent,
  noLinkedAccount,
  noDeviceTokens,
  notConfigured,
  alreadyRemindedToday,
  failed,
}

class SplitService {
  static final SplitService instance = SplitService._();
  SplitService._();

  SupabaseClient get _db => Supabase.instance.client;
  static const _uuid = Uuid();

  // Web in-memory fallback stores
  final Map<String, List<SplitMember>> _webMembers = {};
  final Map<String, List<SplitExpense>> _webExpenses = {};
  final Map<String, List<SplitShare>> _webShares = {};
  final Map<String, List<Settlement>> _webSettlements = {};
  final Map<String, List<SplitExpenseGroup>> _webExpenseGroups = {};
  final Map<String, List<SplitSettlementGroup>> _webSettlementGroups = {};

  Future<sqflite.Database> get _localDb async => await DatabaseService.instance.database;

  /// Deletes all local SQLite rows across split tables on logout / switch-user
  /// without deleting cloud Supabase tables.
  Future<void> clearLocalDatabaseOnly() async {
    if (kIsWeb) {
      _webMembers.clear();
      _webExpenses.clear();
      _webShares.clear();
      _webSettlements.clear();
      _webExpenseGroups.clear();
      _webSettlementGroups.clear();
      return;
    }
    try {
      final db = await _localDb;
      await db.delete('split_shares');
      await db.delete('split_expenses');
      await db.delete('settlements');
      await db.delete('split_members');
      await db.delete('split_groups');
      await db.delete('split_expense_groups');
      await db.delete('split_settlement_groups');
      await db.delete('split_sync_queue');
    } catch (e) {
      debugPrint('Split clearLocalDatabaseOnly error: $e');
    }
  }

  // Internet check helper
  Future<bool> _isOnline() async {
    if (kIsWeb) return true;
    try {
      final res = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 3));
      return res.isNotEmpty && res[0].rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // Sync Queue helper
  Future<void> _enqueue(String action, String tableName, String recordId, Map<String, dynamic>? payload) async {
    if (kIsWeb) return;
    try {
      final db = await _localDb;
      await db.insert('split_sync_queue', {
        'action': action,
        'table_name': tableName,
        'record_id': recordId,
        'payload': payload != null ? jsonEncode(payload) : null,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('Split _enqueue error: $e');
    }
  }

  bool _isSyncing = false;

  /// Sync all pending offline operations to Supabase
  Future<int> syncPendingData() async {
    if (_isSyncing || kIsWeb) return 0;
    _isSyncing = true;
    int syncedCount = 0;
    try {
      final online = await _isOnline();
      if (!online) {
        _isSyncing = false;
        return 0;
      }

      final db = await _localDb;
      final queue = await db.query('split_sync_queue', orderBy: 'id ASC');
      for (final item in queue) {
        final id = item['id'] as int;
        final action = item['action'] as String;
        final table = item['table_name'] as String;
        final recordId = item['record_id'] as String;
        final payloadStr = item['payload'] as String?;
        final payload = payloadStr != null ? jsonDecode(payloadStr) as Map<String, dynamic> : null;

        try {
          if (action == 'INSERT' || action == 'UPSERT') {
            if (payload != null) {
              try {
                await _db.from(table).upsert(payload);
              } catch (e) {
                if (table == 'split_groups' && (payload.containsKey('image_url') || payload.containsKey('user_id'))) {
                  final clean = Map<String, dynamic>.from(payload)
                    ..remove('image_url')
                    ..remove('user_id');
                  await _db.from(table).upsert(clean);
                } else if (table == 'split_members' && payload.containsKey('user_id')) {
                  final clean = Map<String, dynamic>.from(payload)..remove('user_id');
                  await _db.from(table).upsert(clean);
                } else {
                  rethrow;
                }
              }
            }
          } else if (action == 'UPDATE') {
            if (payload != null) {
              try {
                await _db.from(table).update(payload).eq('id', recordId);
              } catch (e) {
                if (table == 'split_groups' && payload.containsKey('image_url')) {
                  final clean = Map<String, dynamic>.from(payload)..remove('image_url');
                  await _db.from(table).update(clean).eq('id', recordId);
                } else {
                  rethrow;
                }
              }
            }
          } else if (action == 'DELETE') {
            await _db.from(table).delete().eq('id', recordId);
          }
          await db.delete('split_sync_queue', where: 'id = ?', whereArgs: [id]);
          syncedCount++;
        } catch (e) {
          debugPrint('Failed to sync queue item $id ($table): $e');
          break; // Stop on first network error to preserve operation order
        }
      }
    } catch (e) {
      debugPrint('Split syncPendingData error: $e');
    } finally {
      _isSyncing = false;
    }
    return syncedCount;
  }

  /// Get all group IDs that exist in the local SQLite database
  Future<List<String>> getAllLocalGroupIds() async {
    if (kIsWeb) return [];
    try {
      final db = await _localDb;
      final res = await db.query('split_groups', columns: ['id']);
      return res.map((r) => r['id'] as String).toList();
    } catch (_) {
      return [];
    }
  }

  /// Check if there are any pending offline items waiting to sync
  Future<bool> hasPendingSync() async {
    if (kIsWeb) return false;
    try {
      final db = await _localDb;
      final count = sqflite.Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(*) FROM split_sync_queue'),
      ) ?? 0;
      return count > 0;
    } catch (_) {
      return false;
    }
  }

  // --- Groups ---

  Future<SplitGroup> createGroup({
    required String name,
    String? description,
    String? imageUrl,
    required String createdBy,
  }) async {
    final id = _uuid.v4();
    final inviteCode = _uuid.v4().substring(0, 8).toUpperCase();
    final currentUser = Supabase.instance.client.auth.currentUser;
    final group = SplitGroup(
      id: id,
      userId: currentUser?.id,
      name: name,
      description: description,
      imageUrl: imageUrl,
      createdBy: createdBy,
      inviteCode: inviteCode,
      createdAt: DateTime.now(),
    );

    // Save locally
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.insert('split_groups', group.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      } catch (e) {
        debugPrint('Local createGroup error: $e');
      }
    }

    // Try cloud or queue
    try {
      await _db.from('split_groups').insert(group.toMap());
    } catch (e) {
      debugPrint('Cloud createGroup initial error: $e');
      bool cloudSuccess = false;
      try {
        final clean = Map<String, dynamic>.from(group.toMap())..remove('image_url');
        await _db.from('split_groups').insert(clean);
        cloudSuccess = true;
      } catch (e2) {
        debugPrint('Cloud createGroup without image_url error: $e2');
        try {
          final cleanNoUser = Map<String, dynamic>.from(group.toMap())
            ..remove('image_url')
            ..remove('user_id');
          await _db.from('split_groups').insert(cleanNoUser);
          cloudSuccess = true;
        } catch (e3) {
          debugPrint('Cloud createGroup without user_id error: $e3');
        }
      }
      if (!cloudSuccess) {
        await _enqueue('INSERT', 'split_groups', group.id, group.toMap());
      }
    }

    return group;
  }

  /// Fetches all groups for the authenticated user from Supabase DB,
  /// with automatic local SQLite offline caching.
  Future<List<SplitGroup>> fetchUserGroups({List<String>? localKnownIds}) async {
    final currentUser = Supabase.instance.client.auth.currentUser;
    final userId = currentUser?.id;

    List<SplitGroup> localGroups = [];
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final res = await db.query('split_groups', orderBy: 'created_at DESC');
        localGroups = res.map((m) => SplitGroup.fromMap(m)).toList();
      } catch (e) {
        debugPrint('Local fetchUserGroups error: $e');
      }
    }

    try {
      final Map<String, SplitGroup> cloudGroupsMap = {};
      final Set<String> groupIdsToFetch = {};
      final Set<String> verifiedMemberGroupIds = {};

      if (localKnownIds != null) {
        groupIdsToFetch.addAll(localKnownIds);
      }
      for (final g in localGroups) {
        groupIdsToFetch.add(g.id);
      }

      // Auto-claim any unowned legacy groups or creator member rows for this authenticated user
      if (userId != null && userId.isNotEmpty && groupIdsToFetch.isNotEmpty) {
        try {
          await _db.rpc('claim_user_groups', params: {'p_group_ids': groupIdsToFetch.toList()});
        } catch (e) {
          debugPrint('claim_user_groups RPC check: $e');
        }
      }

      // 1. Fetch groups created by this user_id in Supabase
      if (userId != null && userId.isNotEmpty) {
        try {
          final res = await _db.from('split_groups').select().eq('user_id', userId);
          for (final item in res as List) {
            final g = SplitGroup.fromMap(item);
            cloudGroupsMap[g.id] = g;
            groupIdsToFetch.add(g.id);
          }
        } catch (e) {
          debugPrint('fetchUserGroups by user_id error: $e');
        }

        // 2. Fetch all groups where this user is registered as a member
        try {
          final memberRows = await _db.from('split_members').select('group_id').eq('user_id', userId);
          for (final r in memberRows as List) {
            final gid = r['group_id'] as String;
            verifiedMemberGroupIds.add(gid);
            groupIdsToFetch.add(gid);
          }
        } catch (e) {
          debugPrint('fetchUserGroups by member user_id error: $e');
        }
      }

      // 3. Fetch any remaining IDs (e.g. from local storage for guest or invite joins)
      final remainingIds = groupIdsToFetch.where((id) => !cloudGroupsMap.containsKey(id)).toList();
      if (remainingIds.isNotEmpty) {
        try {
          final res = await _db.from('split_groups').select().inFilter('id', remainingIds);
          for (final item in res as List) {
            final g = SplitGroup.fromMap(item);
            // If user is authenticated, ensure they actually belong to this group as creator or member
            if (userId != null && userId.isNotEmpty) {
              if (g.userId == userId || verifiedMemberGroupIds.contains(g.id)) {
                // User is verified creator or verified member
                cloudGroupsMap[g.id] = g;
              } else {
                // For groups from local storage / deep link, safely check membership with list/limit (never maybeSingle)
                try {
                  final memberships = await _db
                      .from('split_members')
                      .select('id, user_id')
                      .eq('group_id', g.id);
                  bool isMember = false;
                  for (final m in (memberships as List)) {
                    final mUid = m['user_id'] as String?;
                    if (mUid == userId) {
                      isMember = true;
                      break;
                    }
                  }
                  if (isMember) {
                    cloudGroupsMap[g.id] = g;
                  }
                } catch (e) {
                  debugPrint('Membership check error for group ${g.id}: $e');
                }
              }
            } else {
              // Unauthenticated guest user on local device
              cloudGroupsMap[g.id] = g;
            }
          }
        } catch (e) {
          debugPrint('fetchUserGroups remaining IDs error: $e');
        }
      }

      // Cache all discovered cloud groups into local SQLite (isolated try-catch so it never drops cloud data)
      if (!kIsWeb && cloudGroupsMap.isNotEmpty) {
        try {
          final db = await _localDb;
          final batch = db.batch();
          for (final g in cloudGroupsMap.values) {
            batch.insert('split_groups', g.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        } catch (e) {
          debugPrint('Local SQLite cache error in fetchUserGroups: $e');
        }
      }

      // Merge local and cloud groups
      final map = <String, SplitGroup>{};
      for (final g in localGroups) {
        map[g.id] = g;
      }
      for (final g in cloudGroupsMap.values) {
        final local = map[g.id];
        if (local != null && local.imageUrl != null && g.imageUrl == null) {
          map[g.id] = g.copyWith(imageUrl: local.imageUrl);
        } else {
          map[g.id] = g;
        }
      }

      if (map.isNotEmpty) {
        final list = map.values.toList();
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      }
    } catch (e) {
      debugPrint('Cloud fetchUserGroups error: $e');
    }

    return localGroups;
  }

  Future<List<SplitGroup>> getGroupsByIds(List<String> groupIds) async {
    if (groupIds.isEmpty) return [];

    List<SplitGroup> localGroups = [];
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final placeholders = List.filled(groupIds.length, '?').join(',');
        final res = await db.query(
          'split_groups',
          where: 'id IN ($placeholders)',
          whereArgs: groupIds,
          orderBy: 'created_at DESC',
        );
        localGroups = res.map((m) => SplitGroup.fromMap(m)).toList();
      } catch (e) {
        debugPrint('Split local getGroupsByIds error: $e');
      }
    }

    try {
      final res = await _db
          .from('split_groups')
          .select()
          .inFilter('id', groupIds)
          .order('created_at', ascending: false);
      final cloudGroups = (res as List).map((m) => SplitGroup.fromMap(m)).toList();

      if (!kIsWeb && cloudGroups.isNotEmpty) {
        final db = await _localDb;
        final batch = db.batch();
        for (final g in cloudGroups) {
          batch.insert('split_groups', g.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
      }

      // MERGE: Combine local and cloud groups so local groups are never dropped
      final map = <String, SplitGroup>{};
      for (final g in localGroups) {
        map[g.id] = g;
      }
      for (final g in cloudGroups) {
        final local = map[g.id];
        if (local != null && local.imageUrl != null && g.imageUrl == null) {
          map[g.id] = g.copyWith(imageUrl: local.imageUrl);
        } else {
          map[g.id] = g;
        }
      }
      if (map.isNotEmpty) {
        final list = map.values.toList();
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      }
    } catch (e) {
      debugPrint('Cloud getGroupsByIds error, returning local cached: $e');
    }

    return localGroups;
  }

  Future<SplitGroup?> getGroupByInviteCode(String code) async {
    final cleanCode = code.trim().toUpperCase();

    // 1. Secure RPC lookup (works for users joining before membership is recorded)
    try {
      final rpcRes = await _db.rpc('get_group_by_invite_code', params: {'p_code': cleanCode});
      if (rpcRes != null) {
        final list = rpcRes is List ? rpcRes : [rpcRes];
        if (list.isNotEmpty && list.first != null) {
          final group = SplitGroup.fromMap(Map<String, dynamic>.from(list.first as Map));
          if (!kIsWeb) {
            final db = await _localDb;
            await db.insert('split_groups', group.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
          return group;
        }
      }
    } catch (e) {
      debugPrint('Cloud getGroupByInviteCode RPC fallback: $e');
    }

    // 2. Direct table SELECT fallback (for creator or existing members)
    try {
      final res = await _db
          .from('split_groups')
          .select()
          .eq('invite_code', cleanCode)
          .maybeSingle();
      if (res != null) {
        final group = SplitGroup.fromMap(res);
        if (!kIsWeb) {
          final db = await _localDb;
          await db.insert('split_groups', group.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
        }
        return group;
      }
    } catch (e) {
      debugPrint('Cloud getGroupByInviteCode error: $e');
    }

    // 3. Local SQLite fallback (offline)
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final res = await db.query(
          'split_groups',
          where: 'UPPER(invite_code) = ?',
          whereArgs: [cleanCode],
          limit: 1,
        );
        if (res.isNotEmpty) return SplitGroup.fromMap(res.first);
      } catch (e) {
        debugPrint('Local getGroupByInviteCode error: $e');
      }
    }
    return null;
  }

  Future<SplitGroup?> getGroupById(String id) async {
    try {
      final res = await _db.from('split_groups').select().eq('id', id).maybeSingle();
      if (res != null) {
        final group = SplitGroup.fromMap(res);
        if (!kIsWeb) {
          final db = await _localDb;
          await db.insert('split_groups', group.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
        }
        return group;
      }
    } catch (e) {
      debugPrint('Cloud getGroupById error: $e');
    }

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final res = await db.query('split_groups', where: 'id = ?', whereArgs: [id], limit: 1);
        if (res.isNotEmpty) return SplitGroup.fromMap(res.first);
      } catch (e) {
        debugPrint('Local getGroupById error: $e');
      }
    }
    return null;
  }

  Future<void> updateGroup(SplitGroup group) async {
    final updatePayload = {
      'name': group.name,
      'description': group.description,
      'image_url': group.imageUrl,
    };

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.update('split_groups', updatePayload, where: 'id = ?', whereArgs: [group.id]);
      } catch (e) {
        debugPrint('Local updateGroup error: $e');
      }
    }

    try {
      await _db.from('split_groups').update(updatePayload).eq('id', group.id);
    } catch (e) {
      debugPrint('Cloud updateGroup initial error: $e');
      bool cloudSuccess = false;
      if (updatePayload.containsKey('image_url')) {
        try {
          final clean = Map<String, dynamic>.from(updatePayload)..remove('image_url');
          await _db.from('split_groups').update(clean).eq('id', group.id);
          cloudSuccess = true;
        } catch (e2) {
          debugPrint('Cloud updateGroup without image_url error: $e2');
        }
      }
      if (!cloudSuccess) {
        await _enqueue('UPDATE', 'split_groups', group.id, updatePayload);
      }
    }
  }

  Future<void> deleteGroup(String groupId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw StateError('Sign in before deleting a group.');
    // Delete the parent once. PostgreSQL cascades dependent rows atomically.
    final removed = await _db.from('split_groups').delete()
        .eq('id', groupId).eq('user_id', uid).select('id').maybeSingle();
    if (removed == null) throw StateError('Only the group owner can delete it.');
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final expenses = await db.query('split_expenses', columns: ['id'], where: 'group_id = ?', whereArgs: [groupId]);
        for (final e in expenses) {
          await db.delete('split_shares', where: 'expense_id = ?', whereArgs: [e['id']]);
        }
        await db.delete('split_expenses', where: 'group_id = ?', whereArgs: [groupId]);
        await db.delete('settlements', where: 'group_id = ?', whereArgs: [groupId]);
        await db.delete('split_settlement_group_members', where: 'group_id = ?', whereArgs: [groupId]);
        await db.delete('split_settlement_groups', where: 'group_id = ?', whereArgs: [groupId]);
        final expenseGroups = await db.query('split_expense_groups', columns: ['id'], where: 'group_id = ?', whereArgs: [groupId]);
        for (final eg in expenseGroups) {
          await db.delete('split_expense_group_members', where: 'expense_group_id = ?', whereArgs: [eg['id']]);
        }
        await db.delete('split_expense_groups', where: 'group_id = ?', whereArgs: [groupId]);
        await db.delete('split_members', where: 'group_id = ?', whereArgs: [groupId]);
        await db.delete('split_groups', where: 'id = ?', whereArgs: [groupId]);
      } catch (e) {
        debugPrint('Local deleteGroup error: $e');
      }
    }

  }

  // --- Members ---

  Future<SplitGroup?> joinGroupByInviteCode(String code, String name) async {
    try {
      final row = await _db.rpc<Map<String, dynamic>>(
        'join_split_group_by_invite',
        params: {'p_code': code, 'p_name': name},
      );
      return SplitGroup.fromMap(row);
    } on PostgrestException catch (error) {
      if (error.code == 'P0002') return null;
      if (error.code == '42501') {
        throw const ValidationException('Sign in again to join a group.');
      }
      rethrow;
    }
  }

  Future<bool> hasConfirmedMembership(String groupId, String userId) async {
    try {
      final rows = await _db.from('split_members').select('id')
          .eq('group_id', groupId).eq('user_id', userId).limit(1);
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> assignPlaceholder({
    required String groupId,
    required String placeholderId,
    required String joinedMemberId,
  }) async {
    try {
      await _db.rpc(
        'assign_split_placeholder',
        params: {
          'p_group_id': groupId,
          'p_placeholder_id': placeholderId,
          'p_joined_member_id': joinedMemberId,
        },
      );
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const ValidationException('Only the group owner can link an account.');
      }
      if (error.code == 'PT409') {
        final message = error.message == 'Guest already has split activity'
            ? 'This guest already has split activity. Their records were kept unchanged.'
            : 'These members can no longer be linked. Refresh and try again.';
        throw ValidationException(message);
      }
      rethrow;
    }
  }

  Future<SplitMember> addMember({
    required String groupId,
    required String name,
    String? phone,
    String? userId,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError('Member name cannot be empty');
    final existing = await getMembers(groupId);
    final match = existing.where((m) => m.name.toLowerCase().trim() == cleanName.toLowerCase()).firstOrNull;
    if (match != null) {
      return match;
    }

    final member = SplitMember(
      id: _uuid.v4(),
      groupId: groupId,
      userId: userId,
      name: name,
      phone: phone,
      joinedAt: DateTime.now(),
    );

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.insert('split_members', member.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      } catch (e) {
        debugPrint('Local addMember error: $e');
      }
    } else {
      final list = _webMembers.putIfAbsent(groupId, () => []);
      list.removeWhere((m) => m.id == member.id);
      list.add(member);
    }

    try {
      final payload = Map<String, dynamic>.from(member.toMap());
      // Explicitly set user_id (null for manual members) so Supabase does not apply default auth.uid()!
      payload['user_id'] = member.userId;
      await _db.from('split_members').insert(payload);
    } catch (e) {
      debugPrint('Cloud addMember error: $e');
      bool cloudSuccess = false;
      try {
        final clean = Map<String, dynamic>.from(member.toMap());
        clean['user_id'] = null;
        await _db.from('split_members').insert(clean);
        cloudSuccess = true;
      } catch (e2) {
        debugPrint('Cloud addMember without user_id error: $e2');
      }
      if (!cloudSuccess) {
        await _enqueue('INSERT', 'split_members', member.id, member.toMap());
      }
    }
    return member;
  }

  Future<List<SplitMember>> getMembers(String groupId) async {
    final Map<String, SplitMember> memberMap = {};

    // 1. Load local SQLite members (offline-first foundation)
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final res = await db.query(
          'split_members',
          where: 'group_id = ?',
          whereArgs: [groupId],
          orderBy: 'joined_at ASC',
        );
        for (final row in res) {
          final m = SplitMember.fromMap(row);
          memberMap[m.id] = m;
        }
      } catch (e) {
        debugPrint('Local getMembers error: $e');
      }
    } else {
      final cached = _webMembers[groupId];
      if (cached != null) {
        for (final m in cached) {
          memberMap[m.id] = m;
        }
      }
    }

    // 2. Fetch cloud members and merge (additive merge - NEVER destructive delete!)
    try {
      final res = await _db
          .from('split_members')
          .select()
          .eq('group_id', groupId)
          .order('joined_at', ascending: true);
      final rawCloudMembers = (res as List).map((m) => SplitMember.fromMap(m)).toList();

      // An assigned account now appears on the original placeholder ID.
      // Remove only superseded cached identities and retain pending offline members.
      final cloudIds = rawCloudMembers.map((member) => member.id).toSet();
      final cloudUserIds = rawCloudMembers.map((member) => member.userId).nonNulls.toSet();
      final supersededIds = [
        for (final cached in memberMap.values)
          if (!cloudIds.contains(cached.id) && cloudUserIds.contains(cached.userId))
            cached.id,
      ];
      for (final id in supersededIds) {
        memberMap.remove(id);
      }

      for (final cm in rawCloudMembers) {
        memberMap[cm.id] = cm;
      }

      // Upsert cloud members into local SQLite cache (preserving existing local members)
      if (!kIsWeb && rawCloudMembers.isNotEmpty) {
        try {
          final db = await _localDb;
          final batch = db.batch();
          for (final id in supersededIds) {
            batch.delete('split_members', where: 'id = ?', whereArgs: [id]);
          }
          for (final m in rawCloudMembers) {
            batch.insert('split_members', m.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        } catch (e) {
          debugPrint('Local SQLite cache error in getMembers: $e');
        }
      }
    } catch (e) {
      debugPrint('Cloud getMembers error: $e');
    }

    // 3. Self-healing: Check if any settlement groups reference member IDs that might be
    // missing from split_members (e.g. from previous accidental deletion/merges)
    try {
      if (!kIsWeb) {
        final db = await _localDb;
        final sgmRows = await db.query(
          'split_settlement_group_members',
          where: 'group_id = ?',
          whereArgs: [groupId],
        );
        for (final r in sgmRows) {
          final mid = r['member_id'] as String?;
          if (mid != null && !memberMap.containsKey(mid)) {
            // Restore missing member so settlement groups never display (0) members!
            final restored = SplitMember(
              id: mid,
              groupId: groupId,
              name: 'Member ${mid.substring(0, mid.length > 4 ? 4 : mid.length)}',
              joinedAt: DateTime.now(),
            );
            memberMap[mid] = restored;
            await db.insert('split_members', restored.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
        }
      }
    } catch (e) {
      debugPrint('Self-healing member check error: $e');
    }

    final result = memberMap.values.toList();
    result.sort((a, b) => a.joinedAt.compareTo(b.joinedAt));

    if (kIsWeb) {
      _webMembers[groupId] = result;
    }

    return result;
  }

  Future<void> removeMember(String memberId) async {
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final paidExpenses = await db.query(
          'split_expenses',
          columns: ['id'],
          where: 'paid_by_member_id = ?',
          whereArgs: [memberId],
        );
        for (final exp in paidExpenses) {
          final expId = exp['id'] as String;
          await db.delete('split_shares', where: 'split_expense_id = ?', whereArgs: [expId]);
        }
        await db.delete('split_expenses', where: 'paid_by_member_id = ?', whereArgs: [memberId]);
        await db.delete('split_shares', where: 'member_id = ?', whereArgs: [memberId]);
        await db.delete('settlements', where: 'from_member_id = ? OR to_member_id = ?', whereArgs: [memberId, memberId]);
        await db.delete('split_members', where: 'id = ?', whereArgs: [memberId]);
      } catch (e) {
        debugPrint('Local removeMember error: $e');
      }
    }

    try {
      final paidExpenses = await _db
          .from('split_expenses')
          .select('id')
          .eq('paid_by_member_id', memberId);
      for (final exp in (paidExpenses as List)) {
        final expId = exp['id'] as String;
        await _db.from('split_shares').delete().eq('split_expense_id', expId);
      }
      await _db.from('split_expenses').delete().eq('paid_by_member_id', memberId);
      await _db.from('split_shares').delete().eq('member_id', memberId);
      await _db.from('settlements').delete().eq('from_member_id', memberId);
      await _db.from('settlements').delete().eq('to_member_id', memberId);
      await _db.from('split_members').delete().eq('id', memberId);
    } catch (e) {
      debugPrint('Cloud removeMember error, queued offline: $e');
      await _enqueue('DELETE', 'split_members', memberId, null);
    }
  }

  Future<void> updateMemberName(String memberId, String newName) async {
    final payload = {'name': newName};
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.update('split_members', payload, where: 'id = ?', whereArgs: [memberId]);
      } catch (e) {
        debugPrint('Local updateMemberName error: $e');
      }
    }
    try {
      await _db.from('split_members').update(payload).eq('id', memberId);
    } catch (e) {
      debugPrint('Cloud updateMemberName error, queued offline: $e');
      await _enqueue('UPDATE', 'split_members', memberId, payload);
    }
  }

  Future<void> claimMember(String memberId, String userId) async {
    final payload = {'user_id': userId};
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.update('split_members', payload, where: 'id = ?', whereArgs: [memberId]);
      } catch (e) {
        debugPrint('Local claimMember error: $e');
      }
    }
    try {
      await _db.from('split_members').update(payload).eq('id', memberId);
    } catch (e) {
      debugPrint('Cloud claimMember error: $e');
      await _enqueue('UPDATE', 'split_members', memberId, payload);
    }
  }

  Future<void> mergeMembers(String groupId, String fromMemberId, String toMemberId) async {
    if (fromMemberId == toMemberId) return;

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.update('split_expenses', {'paid_by_member_id': toMemberId}, where: 'paid_by_member_id = ?', whereArgs: [fromMemberId]);
        await db.update('split_expenses', {'added_by_member_id': toMemberId}, where: 'added_by_member_id = ?', whereArgs: [fromMemberId]);
        await db.update('split_shares', {'member_id': toMemberId}, where: 'member_id = ?', whereArgs: [fromMemberId]);
        await db.update('settlements', {'from_member_id': toMemberId}, where: 'from_member_id = ?', whereArgs: [fromMemberId]);
        await db.update('settlements', {'to_member_id': toMemberId}, where: 'to_member_id = ?', whereArgs: [fromMemberId]);
        await db.delete('split_members', where: 'id = ?', whereArgs: [fromMemberId]);
      } catch (e) {
        debugPrint('Local mergeMembers error: $e');
      }
    }

    try {
      await _db.from('split_expenses').update({'paid_by_member_id': toMemberId}).eq('paid_by_member_id', fromMemberId);
      await _db.from('split_expenses').update({'added_by_member_id': toMemberId}).eq('added_by_member_id', fromMemberId);
      await _db.from('split_shares').update({'member_id': toMemberId}).eq('member_id', fromMemberId);
      await _db.from('settlements').update({'from_member_id': toMemberId}).eq('from_member_id', fromMemberId);
      await _db.from('settlements').update({'to_member_id': toMemberId}).eq('to_member_id', fromMemberId);
      await _db.from('split_members').delete().eq('id', fromMemberId);
    } catch (e) {
      debugPrint('Cloud mergeMembers error: $e');
      await _enqueue('DELETE', 'split_members', fromMemberId, null);
    }
  }

  // --- Expenses ---

  Future<SplitExpense> addExpense({
    required String groupId,
    required String title,
    required double totalAmount,
    required String paidByMemberId,
    required SplitType splitType,
    required Map<String, double> shares,
    String? category,
    String? note,
    String? receiptUrl,
    required String addedByMemberId,
    String? groupName,
    List<SplitMember>? members,
  }) async {
    final expense = SplitExpense(
      id: _uuid.v4(),
      groupId: groupId,
      title: title,
      totalAmount: totalAmount,
      paidByMemberId: paidByMemberId,
      splitType: splitType,
      category: category,
      note: note,
      receiptUrl: receiptUrl,
      addedByMemberId: addedByMemberId,
      createdAt: DateTime.now(),
    );

    for (final entry in shares.entries) {
      if (entry.value < 0) {
        throw ArgumentError('Share amount cannot be negative');
      }
    }

    final sharesObjects = shares.entries.map((e) => SplitShare(
      id: _uuid.v4(),
      expenseId: expense.id,
      memberId: e.key,
      shareAmount: e.value,
    )).toList();

    // Save locally
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.insert('split_expenses', expense.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
        final batch = db.batch();
        for (final s in sharesObjects) {
          batch.insert('split_shares', s.toSqliteMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
      } catch (e) {
        debugPrint('Local addExpense error: $e');
      }
    }

    // Try cloud or queue
    var syncedToCloud = false;
    try {
      final expenseData = expense.toMap();
      debugPrint('addExpense payload: $expenseData');
      try {
        await _db.from('split_expenses').upsert(expenseData);
      } catch (insertErr) {
        final errStr = insertErr.toString().toLowerCase();
        if (errStr.contains('receipt_url') && expenseData.containsKey('receipt_url')) {
          debugPrint('receipt_url column missing on split_expenses table, retrying without receipt_url');
          final fallbackData = Map<String, dynamic>.from(expenseData)..remove('receipt_url');
          await _db.from('split_expenses').upsert(fallbackData);
        } else {
          rethrow;
        }
      }
      final sharesList = sharesObjects.map((s) => s.toMap()).toList();
      if (sharesList.isNotEmpty) {
        await _db.from('split_shares').upsert(sharesList);
      }
      syncedToCloud = true;
    } catch (e, stackTrace) {
      debugPrint('Cloud addExpense error: $e');
      debugPrint('Cloud addExpense stackTrace: $stackTrace');
      if (!kIsWeb) {
        await _enqueue('INSERT', 'split_expenses', expense.id, expense.toMap());
        for (final s in sharesObjects) {
          await _enqueue('INSERT', 'split_shares', s.id, s.toMap());
        }
      } else {
        rethrow;
      }
    }

    if (syncedToCloud) {
      unawaited(
        _notifyExpenseParticipants(
          expense: expense,
          shares: shares,
          groupName: groupName,
          members: members,
        ),
      );
    }

    return expense;
  }

  Future<void> updateExpense({
    required String expenseId,
    required String title,
    required double totalAmount,
    required String paidByMemberId,
    required SplitType splitType,
    required Map<String, double> shares,
    String? category,
    String? note,
    String? receiptUrl,
  }) async {
    final updateData = {
      'title': title,
      'total_amount': totalAmount,
      'paid_by_member_id': paidByMemberId,
      'split_type': splitType.name,
      'category': category,
      'note': note,
      'receipt_url': receiptUrl,
    };

    for (final entry in shares.entries) {
      if (entry.value < 0) {
        throw ArgumentError('Share amount cannot be negative');
      }
    }

    final sharesObjects = shares.entries.map((e) => SplitShare(
      id: _uuid.v4(),
      expenseId: expenseId,
      memberId: e.key,
      shareAmount: e.value,
    )).toList();

    try {
      try {
        await _db.from('split_expenses').update(updateData).eq('id', expenseId).select('id').single();
      } catch (updateErr) {
        final errStr = updateErr.toString().toLowerCase();
        final fallbackData = Map<String, dynamic>.from(updateData);
        bool handled = false;
        if (errStr.contains('receipt_url') && fallbackData.containsKey('receipt_url')) {
          fallbackData.remove('receipt_url');
          handled = true;
        }
        if (errStr.contains('note') && fallbackData.containsKey('note')) {
          fallbackData.remove('note');
          handled = true;
        }
        if (errStr.contains('category') && fallbackData.containsKey('category')) {
          fallbackData.remove('category');
          handled = true;
        }
        if (handled) {
          await _db.from('split_expenses').update(fallbackData).eq('id', expenseId).select('id').single();
        } else {
          rethrow;
        }
      }
      await _db.from('split_shares').delete().eq('expense_id', expenseId);
      final sharesList = sharesObjects.map((s) => s.toMap()).toList();
      if (sharesList.isNotEmpty) {
        await _db.from('split_shares').insert(sharesList);
      }
    } on PostgrestException {
      rethrow;
    } catch (e) {
      debugPrint('Cloud updateExpense error: $e');
      if (!kIsWeb) {
        await _enqueue('UPDATE', 'split_expenses', expenseId, updateData);
        await _enqueue('DELETE', 'split_shares', expenseId, null);
        for (final s in sharesObjects) {
          await _enqueue('INSERT', 'split_shares', s.id, s.toMap());
        }
      } else {
        rethrow;
      }
    }
    if (!kIsWeb) {
      final db = await _localDb;
      await db.transaction((txn) async {
        await txn.update('split_expenses', updateData, where: 'id = ?', whereArgs: [expenseId]);
        await txn.delete('split_shares', where: 'expense_id = ?', whereArgs: [expenseId]);
        final batch = txn.batch();
        for (final share in sharesObjects) {
          batch.insert('split_shares', share.toSqliteMap());
        }
        await batch.commit(noResult: true);
      });
    }
  }

  Future<List<SplitExpense>> getExpenses(String groupId) async {
    List<SplitExpense> localExpenses = [];
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final res = await db.query(
          'split_expenses',
          where: 'group_id = ?',
          whereArgs: [groupId],
          orderBy: 'created_at DESC',
        );
        localExpenses = res.map((m) => SplitExpense.fromMap(m)).toList();
      } catch (e) {
        debugPrint('Local getExpenses error: $e');
      }
    }

    try {
      final res = await _db
          .from('split_expenses')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: false);
      final cloudExpenses = (res as List).map((m) => SplitExpense.fromMap(m)).toList();
      if (!kIsWeb && cloudExpenses.isNotEmpty) {
        try {
          final db = await _localDb;
          final batch = db.batch();
          for (final exp in cloudExpenses) {
            batch.insert('split_expenses', exp.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        } catch (e) {
          debugPrint('Local SQLite cache error in getExpenses: $e');
        }
      }

      // MERGE: Combine local and cloud expenses
      final map = <String, SplitExpense>{};
      for (final exp in localExpenses) {
        map[exp.id] = exp;
      }
      for (final exp in cloudExpenses) {
        map[exp.id] = exp;
      }
      if (map.isNotEmpty) {
        final list = map.values.toList();
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      }
    } catch (e) {
      debugPrint('Cloud getExpenses error, returning local cached: $e');
    }

    return localExpenses;
  }

  Future<void> deleteExpense(String expenseId, [String? groupId]) async {
    try {
      await _db.from('split_expenses').delete().eq('id', expenseId).select('id').single();
    } on PostgrestException {
      rethrow;
    } catch (e) {
      debugPrint('Cloud deleteExpense error, queued offline: $e');
      await _enqueue('DELETE', 'split_shares', expenseId, null);
      await _enqueue('DELETE', 'split_expenses', expenseId, null);
    }

    if (kIsWeb) {
      if (groupId != null) {
        _webExpenses[groupId]?.removeWhere((e) => e.id == expenseId);
      } else {
        for (final list in _webExpenses.values) {
          list.removeWhere((e) => e.id == expenseId);
        }
      }
      _webShares.remove(expenseId);
    }

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.delete('split_shares', where: 'expense_id = ?', whereArgs: [expenseId]);
        await db.delete('split_expenses', where: 'id = ?', whereArgs: [expenseId]);
      } catch (e) {
        debugPrint('Local deleteExpense error: $e');
      }
    }

  }

  Future<List<SplitShare>> getSharesForExpense(String expenseId) async {
    List<SplitShare> localShares = [];
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final res = await db.query(
          'split_shares',
          where: 'expense_id = ?',
          whereArgs: [expenseId],
        );
        localShares = res.map((m) => SplitShare.fromMap(m)).toList();
      } catch (e) {
        debugPrint('Local getSharesForExpense error: $e');
      }
    }

    try {
      final res = await _db.from('split_shares').select().eq('expense_id', expenseId);
      final cloudShares = (res as List).map((m) => SplitShare.fromMap(m)).toList();
      if (!kIsWeb && cloudShares.isNotEmpty) {
        try {
          final db = await _localDb;
          final batch = db.batch();
          for (final s in cloudShares) {
            batch.insert('split_shares', s.toSqliteMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        } catch (e) {
          debugPrint('Local SQLite cache error in getAllSharesForGroup: $e');
        }
      }
      return cloudShares;
    } catch (e) {
      debugPrint('Cloud getSharesForExpense error, returning local cached: $e');
    }

    return localShares;
  }

  Future<List<SplitShare>> getAllSharesForGroup(String groupId) async {
    List<SplitShare> localShares = [];
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final expenses = await db.query(
          'split_expenses',
          columns: ['id'],
          where: 'group_id = ?',
          whereArgs: [groupId],
        );
        final ids = expenses.map((e) => e['id'] as String).toList();
        if (ids.isNotEmpty) {
          final placeholders = List.filled(ids.length, '?').join(',');
          final res = await db.query(
            'split_shares',
            where: 'expense_id IN ($placeholders)',
            whereArgs: ids,
          );
          localShares = res.map((m) => SplitShare.fromMap(m)).toList();
        }
      } catch (e) {
        debugPrint('Local getAllSharesForGroup error: $e');
      }
    }

    try {
      List<SplitShare>? cloudShares;
      try {
        final rpcRes = await _db.rpc('get_group_shares', params: {'p_group_id': groupId});
        if (rpcRes is List) {
          cloudShares = rpcRes.map((m) => SplitShare.fromMap(Map<String, dynamic>.from(m as Map))).toList();
        }
      } catch (rpcErr) {
        debugPrint('get_group_shares RPC fallback: $rpcErr');
      }

      if (cloudShares == null) {
        final expenses = await _db.from('split_expenses').select('id').eq('group_id', groupId);
        final ids = (expenses as List).map((e) => e['id'] as String).toList();
        if (ids.isEmpty) return localShares;
        final res = await _db.from('split_shares').select().inFilter('expense_id', ids);
        cloudShares = (res as List).map((m) => SplitShare.fromMap(m)).toList();
      }
      if (!kIsWeb && cloudShares.isNotEmpty) {
        try {
          final db = await _localDb;
          final batch = db.batch();
          for (final s in cloudShares) {
            batch.insert('split_shares', s.toSqliteMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        } catch (e) {
          debugPrint('Local SQLite cache error in getAllSharesForGroup: $e');
        }
      }

      // MERGE: Combine local and cloud shares
      final map = <String, SplitShare>{};
      for (final s in localShares) {
        map[s.id] = s;
      }
      for (final s in cloudShares) {
        map[s.id] = s;
      }
      if (map.isNotEmpty) {
        return map.values.toList();
      }
    } catch (e) {
      debugPrint('Cloud getAllSharesForGroup error, returning local cached: $e');
    }

    return localShares;
  }

  // --- Settlements ---

  Future<Settlement> recordSettlement({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double amount,
    String? note,
    String? fromSettlementGroupId,
    String? toSettlementGroupId,
  }) async {
    if (fromMemberId == toMemberId) {
      throw ArgumentError('Cannot record settlement between the same member.');
    }

    final s = Settlement(
      id: _uuid.v4(),
      groupId: groupId,
      fromMemberId: fromMemberId,
      toMemberId: toMemberId,
      amount: amount,
      settledAt: DateTime.now(),
      note: note,
      fromSettlementGroupId: fromSettlementGroupId,
      toSettlementGroupId: toSettlementGroupId,
    );

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.insert('settlements', s.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      } catch (e) {
        debugPrint('Local recordSettlement error: $e');
      }
    }

    try {
      await _db.from('settlements').insert(s.toMap());
    } catch (e) {
      debugPrint('Cloud recordSettlement error, queued offline: $e');
      await _enqueue('INSERT', 'settlements', s.id, s.toMap());
    }

    return s;
  }

  Future<List<Settlement>> getSettlements(String groupId) async {
    List<Settlement> localSettlements = [];
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final res = await db.query(
          'settlements',
          where: 'group_id = ?',
          whereArgs: [groupId],
          orderBy: 'settled_at DESC',
        );
        localSettlements = res.map((m) => Settlement.fromMap(m)).toList();
      } catch (e) {
        debugPrint('Local getSettlements error: $e');
      }
    }

    try {
      final res = await _db
          .from('settlements')
          .select()
          .eq('group_id', groupId)
          .order('settled_at', ascending: false);
      final cloudSettlements = (res as List).map((m) => Settlement.fromMap(m)).toList();
      if (!kIsWeb && cloudSettlements.isNotEmpty) {
        try {
          final db = await _localDb;
          final batch = db.batch();
          for (final sett in cloudSettlements) {
            batch.insert('settlements', sett.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        } catch (e) {
          debugPrint('Local SQLite cache error in getSettlements: $e');
        }
      }

      // MERGE: Combine local and cloud settlements (prune invalid self-settlements)
      final map = <String, Settlement>{};
      for (final sett in localSettlements) {
        if (sett.fromMemberId == sett.toMemberId) {
          deleteSettlement(sett.id);
          continue;
        }
        map[sett.id] = sett;
      }
      for (final sett in cloudSettlements) {
        if (sett.fromMemberId == sett.toMemberId) {
          deleteSettlement(sett.id);
          continue;
        }
        map[sett.id] = sett;
      }
      if (map.isNotEmpty) {
        final list = map.values.toList();
        list.sort((a, b) => b.settledAt.compareTo(a.settledAt));
        return list;
      }
    } catch (e) {
      debugPrint('Cloud getSettlements error, returning local cached: $e');
    }

    localSettlements.removeWhere((s) {
      if (s.fromMemberId == s.toMemberId) {
        deleteSettlement(s.id);
        return true;
      }
      return false;
    });
    return localSettlements;
  }

  Future<void> deleteSettlement(String settlementId) async {
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.delete('settlements', where: 'id = ?', whereArgs: [settlementId]);
      } catch (e) {
        debugPrint('Local deleteSettlement error: $e');
      }
    }

    try {
      await _db.from('settlements').delete().eq('id', settlementId);
    } catch (e) {
      debugPrint('Cloud deleteSettlement error, queued offline: $e');
      await _enqueue('DELETE', 'settlements', settlementId, null);
    }
  }

  // --- Module A: Expense Member Groups ---

  Future<SplitExpenseGroup> createExpenseGroup({
    required String groupId,
    required String name,
    String? description,
    String? icon,
    required List<String> memberIds,
  }) async {
    final now = DateTime.now();
    final eg = SplitExpenseGroup(
      id: _uuid.v4(),
      groupId: groupId,
      name: name.trim(),
      description: description?.trim().isEmpty == true ? null : description?.trim(),
      icon: icon,
      createdBy: AuthService.instance.userDisplayName,
      createdAt: now,
      updatedAt: now,
      memberIds: memberIds,
    );

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.insert('split_expense_groups', eg.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
        for (final mId in memberIds) {
          await db.insert(
            'split_expense_group_members',
            {
              'id': _uuid.v4(),
              'expense_group_id': eg.id,
              'member_id': mId,
              'created_at': now.toIso8601String(),
            },
            conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
          );
        }
      } catch (e) {
        debugPrint('Local createExpenseGroup error: $e');
      }
    }

    try {
      await _db.from('split_expense_groups').insert(eg.toMap());
      if (memberIds.isNotEmpty) {
        final mappings = memberIds.map((mId) => {
          'id': _uuid.v4(),
          'expense_group_id': eg.id,
          'member_id': mId,
          'created_at': now.toIso8601String(),
        }).toList();
        await _db.from('split_expense_group_members').insert(mappings);
      }
    } catch (e) {
      debugPrint('Cloud createExpenseGroup error, queued offline: $e');
      await _enqueue('INSERT', 'split_expense_groups', eg.id, eg.toMap());
      for (final mId in memberIds) {
        final mappingId = _uuid.v4();
        await _enqueue('INSERT', 'split_expense_group_members', mappingId, {
          'id': mappingId,
          'expense_group_id': eg.id,
          'member_id': mId,
          'created_at': now.toIso8601String(),
        });
      }
    }

    return eg;
  }

  Future<void> updateExpenseGroup({
    required String expenseGroupId,
    required String name,
    String? description,
    String? icon,
    required List<String> memberIds,
  }) async {
    final now = DateTime.now();
    final payload = {
      'name': name.trim(),
      'description': description?.trim().isEmpty == true ? null : description?.trim(),
      'icon': icon,
      'updated_at': now.toIso8601String(),
    };

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.update('split_expense_groups', payload, where: 'id = ?', whereArgs: [expenseGroupId]);
        await db.delete('split_expense_group_members', where: 'expense_group_id = ?', whereArgs: [expenseGroupId]);
        for (final mId in memberIds) {
          await db.insert(
            'split_expense_group_members',
            {
              'id': _uuid.v4(),
              'expense_group_id': expenseGroupId,
              'member_id': mId,
              'created_at': now.toIso8601String(),
            },
            conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
          );
        }
      } catch (e) {
        debugPrint('Local updateExpenseGroup error: $e');
      }
    }

    try {
      await _db.from('split_expense_groups').update(payload).eq('id', expenseGroupId);
      await _db.from('split_expense_group_members').delete().eq('expense_group_id', expenseGroupId);
      if (memberIds.isNotEmpty) {
        final mappings = memberIds.map((mId) => {
          'id': _uuid.v4(),
          'expense_group_id': expenseGroupId,
          'member_id': mId,
          'created_at': now.toIso8601String(),
        }).toList();
        await _db.from('split_expense_group_members').insert(mappings);
      }
    } catch (e) {
      debugPrint('Cloud updateExpenseGroup error, queued offline: $e');
      await _enqueue('UPDATE', 'split_expense_groups', expenseGroupId, payload);
    }
  }

  Future<void> deleteExpenseGroup(String expenseGroupId) async {
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.delete('split_expense_group_members', where: 'expense_group_id = ?', whereArgs: [expenseGroupId]);
        await db.delete('split_expense_groups', where: 'id = ?', whereArgs: [expenseGroupId]);
      } catch (e) {
        debugPrint('Local deleteExpenseGroup error: $e');
      }
    }

    try {
      await _db.from('split_expense_group_members').delete().eq('expense_group_id', expenseGroupId);
      await _db.from('split_expense_groups').delete().eq('id', expenseGroupId);
    } catch (e) {
      debugPrint('Cloud deleteExpenseGroup error, queued offline: $e');
      await _enqueue('DELETE', 'split_expense_groups', expenseGroupId, null);
    }
  }

  Future<List<SplitExpenseGroup>> getExpenseGroups(String groupId) async {
    final Map<String, SplitExpenseGroup> groupMap = {};
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final rows = await db.query(
          'split_expense_groups',
          where: 'group_id = ?',
          whereArgs: [groupId],
          orderBy: 'created_at ASC',
        );
        for (final row in rows) {
          final egId = row['id'] as String;
          final memberRows = await db.query(
            'split_expense_group_members',
            columns: ['member_id'],
            where: 'expense_group_id = ?',
            whereArgs: [egId],
          );
          final mIds = memberRows.map((r) => r['member_id'] as String).toList();
          groupMap[egId] = SplitExpenseGroup.fromMap(row, memberIds: mIds);
        }
      } catch (e) {
        debugPrint('Local getExpenseGroups error: $e');
      }
    }

    try {
      final rows = await _db
          .from('split_expense_groups')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: true);

      final cloudGroups = (rows as List).map((r) => SplitExpenseGroup.fromMap(r)).toList();
      for (final eg in cloudGroups) {
        final memberRows = await _db
            .from('split_expense_group_members')
            .select('member_id')
            .eq('expense_group_id', eg.id);
        final mIds = (memberRows as List).map((r) => r['member_id'] as String).toList();
        final fullGroup = eg.copyWith(memberIds: mIds);
        groupMap[eg.id] = fullGroup;

        if (!kIsWeb) {
          try {
            final db = await _localDb;
            await db.insert('split_expense_groups', fullGroup.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
            for (final mid in mIds) {
              await db.insert('split_expense_group_members', {
                'id': '${eg.id}_$mid',
                'expense_group_id': eg.id,
                'member_id': mid,
                'created_at': DateTime.now().toIso8601String(),
              }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Cloud getExpenseGroups error, returning cached: $e');
    }

    final list = groupMap.values.toList();
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  // --- Module B: Combined Settlement Groups ---

  Future<SplitSettlementGroup> createSettlementGroup({
    required String groupId,
    required String name,
    required List<String> memberIds,
  }) async {
    final now = DateTime.now();
    final sg = SplitSettlementGroup(
      id: _uuid.v4(),
      groupId: groupId,
      name: name.trim(),
      createdBy: AuthService.instance.userDisplayName,
      createdAt: now,
      updatedAt: now,
      memberIds: memberIds,
    );

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.insert('split_settlement_groups', sg.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
        for (final mId in memberIds) {
          await db.insert(
            'split_settlement_group_members',
            {
              'id': _uuid.v4(),
              'group_id': groupId,
              'settlement_group_id': sg.id,
              'member_id': mId,
              'created_at': now.toIso8601String(),
            },
            conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
          );
        }
      } catch (e) {
        debugPrint('Local createSettlementGroup error: $e');
      }
    }

    try {
      await _db.from('split_settlement_groups').insert(sg.toMap());
      if (memberIds.isNotEmpty) {
        final mappings = memberIds.map((mId) => {
          'id': _uuid.v4(),
          'group_id': groupId,
          'settlement_group_id': sg.id,
          'member_id': mId,
          'created_at': now.toIso8601String(),
        }).toList();
        await _db.from('split_settlement_group_members').insert(mappings);
      }
    } catch (e) {
      debugPrint('Cloud createSettlementGroup error, queued offline: $e');
      await _enqueue('INSERT', 'split_settlement_groups', sg.id, sg.toMap());
      for (final mId in memberIds) {
        final mappingId = _uuid.v4();
        await _enqueue('INSERT', 'split_settlement_group_members', mappingId, {
          'id': mappingId,
          'group_id': groupId,
          'settlement_group_id': sg.id,
          'member_id': mId,
          'created_at': now.toIso8601String(),
        });
      }
    }

    return sg;
  }

  Future<void> updateSettlementGroup({
    required String settlementGroupId,
    required String groupId,
    required String name,
    required List<String> memberIds,
  }) async {
    final now = DateTime.now();
    final payload = {
      'name': name.trim(),
      'updated_at': now.toIso8601String(),
    };

    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.update('split_settlement_groups', payload, where: 'id = ?', whereArgs: [settlementGroupId]);
        await db.delete('split_settlement_group_members', where: 'settlement_group_id = ?', whereArgs: [settlementGroupId]);
        for (final mId in memberIds) {
          await db.insert(
            'split_settlement_group_members',
            {
              'id': _uuid.v4(),
              'group_id': groupId,
              'settlement_group_id': settlementGroupId,
              'member_id': mId,
              'created_at': now.toIso8601String(),
            },
            conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
          );
        }
      } catch (e) {
        debugPrint('Local updateSettlementGroup error: $e');
      }
    }

    try {
      await _db.from('split_settlement_groups').update(payload).eq('id', settlementGroupId);
      await _db.from('split_settlement_group_members').delete().eq('settlement_group_id', settlementGroupId);
      if (memberIds.isNotEmpty) {
        final mappings = memberIds.map((mId) => {
          'id': _uuid.v4(),
          'group_id': groupId,
          'settlement_group_id': settlementGroupId,
          'member_id': mId,
          'created_at': now.toIso8601String(),
        }).toList();
        await _db.from('split_settlement_group_members').insert(mappings);
      }
    } catch (e) {
      debugPrint('Cloud updateSettlementGroup error, queued offline: $e');
      await _enqueue('UPDATE', 'split_settlement_groups', settlementGroupId, payload);
    }
  }

  Future<void> deleteSettlementGroup(String settlementGroupId) async {
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        await db.delete('split_settlement_group_members', where: 'settlement_group_id = ?', whereArgs: [settlementGroupId]);
        await db.delete('split_settlement_groups', where: 'id = ?', whereArgs: [settlementGroupId]);
      } catch (e) {
        debugPrint('Local deleteSettlementGroup error: $e');
      }
    }

    try {
      await _db.from('split_settlement_group_members').delete().eq('settlement_group_id', settlementGroupId);
      await _db.from('split_settlement_groups').delete().eq('id', settlementGroupId);
    } catch (e) {
      debugPrint('Cloud deleteSettlementGroup error, queued offline: $e');
      await _enqueue('DELETE', 'split_settlement_groups', settlementGroupId, null);
    }
  }

  Future<List<SplitSettlementGroup>> getSettlementGroups(String groupId) async {
    final Map<String, SplitSettlementGroup> groupMap = {};
    if (!kIsWeb) {
      try {
        final db = await _localDb;
        final rows = await db.query(
          'split_settlement_groups',
          where: 'group_id = ?',
          whereArgs: [groupId],
          orderBy: 'created_at ASC',
        );
        for (final row in rows) {
          final sgId = row['id'] as String;
          final memberRows = await db.query(
            'split_settlement_group_members',
            columns: ['member_id'],
            where: 'settlement_group_id = ?',
            whereArgs: [sgId],
          );
          final mIds = memberRows.map((r) => r['member_id'] as String).toList();
          groupMap[sgId] = SplitSettlementGroup.fromMap(row, memberIds: mIds);
        }
      } catch (e) {
        debugPrint('Local getSettlementGroups error: $e');
      }
    }

    try {
      final rows = await _db
          .from('split_settlement_groups')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: true);

      final cloudGroups = (rows as List).map((r) => SplitSettlementGroup.fromMap(r)).toList();
      for (final sg in cloudGroups) {
        final memberRows = await _db
            .from('split_settlement_group_members')
            .select('member_id')
            .eq('settlement_group_id', sg.id);
        final mIds = (memberRows as List).map((r) => r['member_id'] as String).toList();
        final fullGroup = sg.copyWith(memberIds: mIds);
        groupMap[sg.id] = fullGroup;

        if (!kIsWeb) {
          try {
            final db = await _localDb;
            await db.insert('split_settlement_groups', fullGroup.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
            for (final mid in mIds) {
              await db.insert('split_settlement_group_members', {
                'id': '${sg.id}_$mid',
                'group_id': groupId,
                'settlement_group_id': sg.id,
                'member_id': mid,
                'created_at': DateTime.now().toIso8601String(),
              }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Cloud getSettlementGroups error, returning cached: $e');
    }

    final list = groupMap.values.toList();
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  // --- Balance Calculation (pure math, 100% offline & local) ---

  Map<String, double> computeBalancesFromData({
    required List<SplitMember> members,
    required List<SplitExpense> expenses,
    required List<Settlement> settlements,
    required List<SplitShare> shares,
  }) {
    final memberIds = members.map((m) => m.id).toSet();
    final balances = <String, double>{for (final m in members) m.id: 0.0};

    final expensesById = {for (final expense in expenses) expense.id: expense};
    for (final share in shares) {
      final payer = expensesById[share.expenseId]?.paidByMemberId;
      if (payer == null || payer == share.memberId) continue;
      if (memberIds.contains(payer)) {
        balances[payer] = balances[payer]! + share.shareAmount;
      }
      if (memberIds.contains(share.memberId)) {
        balances[share.memberId] = balances[share.memberId]! - share.shareAmount;
      }
    }
    for (final s in settlements) {
      if (memberIds.contains(s.fromMemberId)) {
        balances[s.fromMemberId] = (balances[s.fromMemberId] ?? 0) + s.amount;
      }
      if (memberIds.contains(s.toMemberId)) {
        balances[s.toMemberId] = (balances[s.toMemberId] ?? 0) - s.amount;
      }
    }
    return balances;
  }

  Future<Map<String, double>> computeBalances(String groupId) async {
    final results = await Future.wait([
      getMembers(groupId),
      getExpenses(groupId),
      getSettlements(groupId),
      getAllSharesForGroup(groupId),
    ]);
    return computeBalancesFromData(
      members: results[0] as List<SplitMember>,
      expenses: results[1] as List<SplitExpense>,
      settlements: results[2] as List<Settlement>,
      shares: results[3] as List<SplitShare>,
    );
  }

  /// Returns the UTC calendar day (`YYYY-MM-DD`) used for the daily reminder cap.
  static String reminderDayKey([DateTime? now]) {
    final utc = (now ?? DateTime.now()).toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Storage key tracking whether [recipientUserId] was reminded today in [groupId].
  static String reminderCooldownStorageKey(
    String groupId,
    String recipientUserId,
  ) =>
      'split_reminder_sent_${groupId}_${recipientUserId.trim()}';

  /// Returns whether a reminder was already sent today to [recipientUserId] in [groupId].
  Future<bool> hasSentReminderToday({
    required String groupId,
    required String recipientUserId,
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final trimmed = recipientUserId.trim();
    if (trimmed.isEmpty) return false;
    final p = prefs ?? await SharedPreferences.getInstance();
    return p.getString(reminderCooldownStorageKey(groupId, trimmed)) ==
        reminderDayKey(now);
  }

  /// Records that a reminder was sent today to [recipientUserId] in [groupId].
  Future<void> markReminderSentToday({
    required String groupId,
    required String recipientUserId,
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final trimmed = recipientUserId.trim();
    if (trimmed.isEmpty) return;
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setString(
      reminderCooldownStorageKey(groupId, trimmed),
      reminderDayKey(now),
    );
  }

  /// Sends a push notification settlement reminder via the Supabase Edge
  /// Function `send-settlement-reminder` to the linked user account.
  Future<SettlementReminderStatus> sendSettlementReminder({
    required String groupId,
    required String groupName,
    required String fromMemberId,
    required String toMemberId,
    required String fromName,
    required String toName,
    required double amount,
    String? recipientUserId,
    @visibleForTesting SharedPreferences? prefs,
    @visibleForTesting DateTime? now,
    @visibleForTesting Future<bool> Function()? isOnlineOverride,
    @visibleForTesting
    Future<({int status, dynamic data})> Function(
      String functionName,
      Map<String, dynamic> body,
    )?
    invokeOverride,
  }) async {
    final trimmedRecipient = recipientUserId?.trim() ?? '';
    if (trimmedRecipient.isEmpty) {
      return SettlementReminderStatus.noLinkedAccount;
    }

    final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
    if (await hasSentReminderToday(
      groupId: groupId,
      recipientUserId: trimmedRecipient,
      prefs: resolvedPrefs,
      now: now,
    )) {
      return SettlementReminderStatus.alreadyRemindedToday;
    }

    try {
      final online =
          await (isOnlineOverride != null ? isOnlineOverride() : _isOnline());
      if (!online) return SettlementReminderStatus.failed;

      final body = {
        'group_id': groupId,
        'group_name': groupName,
        'from_member_id': fromMemberId,
        'to_member_id': toMemberId,
        'recipient_user_id': trimmedRecipient,
        'from_name': fromName,
        'to_name': toName,
        'amount': amount,
      };

      final int status;
      final dynamic data;
      if (invokeOverride != null) {
        final res = await invokeOverride('send-settlement-reminder', body);
        status = res.status;
        data = res.data;
      } else {
        final res = await _db.functions.invoke(
          'send-settlement-reminder',
          body: body,
        );
        status = res.status;
        data = res.data;
      }

      if (status >= 200 && status < 300) {
        if (data is Map && data['reason'] == 'daily_limit_reached') {
          await markReminderSentToday(
            groupId: groupId,
            recipientUserId: trimmedRecipient,
            prefs: resolvedPrefs,
            now: now,
          );
          return SettlementReminderStatus.alreadyRemindedToday;
        }
        if (data is Map && data['reason'] == 'delivery_failed') {
          return SettlementReminderStatus.failed;
        }
        if (data is Map &&
            (data['sent'] == 0 || data['reason'] == 'no_device_tokens')) {
          return SettlementReminderStatus.noDeviceTokens;
        }
        await markReminderSentToday(
          groupId: groupId,
          recipientUserId: trimmedRecipient,
          prefs: resolvedPrefs,
          now: now,
        );
        return SettlementReminderStatus.sent;
      }
      if (status == 404 || status == 501) {
        return SettlementReminderStatus.notConfigured;
      }
      return SettlementReminderStatus.failed;
    } on FunctionException catch (e) {
      debugPrint('sendSettlementReminder FunctionException: ${e.status} ${e.details}');
      if (e.status == 404 || e.status == 501) {
        return SettlementReminderStatus.notConfigured;
      }
      return SettlementReminderStatus.failed;
    } catch (e) {
      debugPrint('sendSettlementReminder error: $e');
      return SettlementReminderStatus.failed;
    }
  }

  /// Resolves deduplicated push notification payloads for linked group members
  /// involved in [shares] or as [paidByMemberId], excluding [addedByMemberId]
  /// and [currentUserId].
  @visibleForTesting
  static List<Map<String, dynamic>> buildExpenseNotificationRecipients({
    required List<SplitMember> members,
    required Map<String, double> shares,
    required String paidByMemberId,
    required String addedByMemberId,
    String? currentUserId,
  }) {
    final memberById = <String, SplitMember>{
      for (final m in members) m.id: m,
    };
    final addedMemberUid = memberById[addedByMemberId]?.userId?.trim();
    final fallbackUid = currentUserId?.trim();
    final actorUserId = (addedMemberUid != null && addedMemberUid.isNotEmpty)
        ? addedMemberUid
        : fallbackUid;

    final involvedMemberIds = <String>{
      ...shares.entries.where((e) => e.value > 0).map((e) => e.key),
      paidByMemberId,
    };

    final byUserId = <String, Map<String, dynamic>>{};
    for (final memberId in involvedMemberIds) {
      if (memberId == addedByMemberId) continue;
      final member = memberById[memberId];
      final uid = member?.userId?.trim();
      if (uid == null || uid.isEmpty) continue;
      if ((actorUserId != null && actorUserId.isNotEmpty && uid == actorUserId) ||
          (fallbackUid != null && fallbackUid.isNotEmpty && uid == fallbackUid)) {
        continue;
      }

      final shareAmount = shares[memberId] ?? 0.0;
      final isPayer = memberId == paidByMemberId;
      if (shareAmount <= 0 && !isPayer) continue;

      final existing = byUserId[uid];
      if (existing == null) {
        byUserId[uid] = {
          'user_id': uid,
          'share_amount': shareAmount,
          'is_payer': isPayer,
        };
      } else {
        existing['share_amount'] = (existing['share_amount'] as double) + shareAmount;
        existing['is_payer'] = (existing['is_payer'] as bool) || isPayer;
      }
    }

    return byUserId.values.toList();
  }

  Future<void> _notifyExpenseParticipants({
    required SplitExpense expense,
    required Map<String, double> shares,
    String? groupName,
    List<SplitMember>? members,
  }) async {
    try {
      final online = await _isOnline();
      if (!online) return;

      final resolvedMembers = (members != null && members.isNotEmpty)
          ? members
          : await getMembers(expense.groupId);
      if (resolvedMembers.isEmpty) return;

      String? currentUserId;
      String? currentUserName;
      try {
        final user = _db.auth.currentUser;
        currentUserId = user?.id;
        currentUserName = (user?.userMetadata?['full_name'] as String?)?.trim();
        if (currentUserName == null || currentUserName.isEmpty) {
          currentUserName = user?.email?.split('@').first;
        }
      } catch (_) {}

      final recipients = buildExpenseNotificationRecipients(
        members: resolvedMembers,
        shares: shares,
        paidByMemberId: expense.paidByMemberId,
        addedByMemberId: expense.addedByMemberId,
        currentUserId: currentUserId,
      );
      if (recipients.isEmpty) return;

      var resolvedGroupName = groupName?.trim() ?? '';
      if (resolvedGroupName.isEmpty) {
        final group = await getGroupById(expense.groupId);
        resolvedGroupName = group?.name.trim() ?? '';
      }
      if (resolvedGroupName.isEmpty) {
        resolvedGroupName = 'Split Group';
      }

      String? addedByName;
      for (final m in resolvedMembers) {
        if (m.id == expense.addedByMemberId && m.name.trim().isNotEmpty) {
          addedByName = m.name.trim();
          break;
        }
      }
      addedByName ??= currentUserName;

      await _db.functions.invoke(
        'send-settlement-reminder',
        body: {
          'kind': 'expense_added',
          'group_id': expense.groupId,
          'group_name': resolvedGroupName,
          'expense_id': expense.id,
          'expense_title': expense.title,
          'total_amount': expense.totalAmount,
          if (addedByName != null && addedByName.isNotEmpty)
            'added_by_name': addedByName,
          'recipients': recipients,
        },
      );
    } catch (e) {
      debugPrint('Expense participant push notify error: $e');
    }
  }
}
