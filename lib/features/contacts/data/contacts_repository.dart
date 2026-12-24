import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/network/contacts_api.dart';
import '../../../features/contacts/domain/contact.dart';
import '../../../core/database/app_database.dart' as db;

abstract class ContactsRepository {
  Stream<List<Contact>> watchContacts();
  Future<Contact?> getContact(int localId);
  Future<int> fetchPage({required int limit, required int skip, bool refresh = false});
  Future<List<Contact>> searchContacts(String query);
  Future<Contact> createContact(ContactDraft draft);
  Future<Contact> updateContact(int localId, ContactDraft draft);
  Future<void> deleteContact(int localId);
  Future<void> syncPending();
  Stream<SyncSummary> watchSyncSummary();
}

class SyncSummary {
  const SyncSummary({required this.pending, required this.failed});

  final int pending;
  final int failed;

  bool get hasPendingWork => pending > 0 || failed > 0;
}

class DriftContactsRepository implements ContactsRepository {
  DriftContactsRepository({
    required this.database,
    required this.api,
    required this.connectivity,
  });

  final db.AppDatabase database;
  final DummyJsonContactsApi api;
  final ConnectivityService connectivity;

  @override
  Stream<List<Contact>> watchContacts() {
    final query = database.select(database.contacts)
      ..orderBy([(table) => OrderingTerm.desc(table.updatedAt)]);
    return query.watch().map((rows) => rows.map(_contactFromRow).toList());
  }

  @override
  Future<Contact?> getContact(int localId) async {
    final row = await (database.select(database.contacts)
          ..where((table) => table.id.equals(localId)))
        .getSingleOrNull();
    return row == null ? null : _contactFromRow(row);
  }

  @override
  Future<int> fetchPage({
    required int limit,
    required int skip,
    bool refresh = false,
  }) async {
    if (!await connectivity.isOnline()) {
      throw const ApiException('No internet connection');
    }

    final page = await api.fetchUsers(limit: limit, skip: skip);
    await database.transaction(() async {
      for (final remote in page.items) {
        await _upsertRemote(remote);
      }
    });
    return page.items.length;
  }

  @override
  Future<List<Contact>> searchContacts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      final rows = await (database.select(database.contacts)
            ..orderBy([(table) => OrderingTerm.desc(table.updatedAt)]))
          .get();
      return rows.map(_contactFromRow).toList();
    }

    final pattern = '%$trimmed%';
    final rows = await (database.select(database.contacts)
          ..where((table) =>
              table.firstName.like(pattern) |
              table.lastName.like(pattern) |
              table.email.like(pattern))
          ..orderBy([(table) => OrderingTerm.desc(table.updatedAt)]))
        .get();
    return rows.map(_contactFromRow).toList();
  }

  @override
  Future<Contact> createContact(ContactDraft draft) async {
    final row = await database.into(database.contacts).insertReturning(
          db.ContactsCompanion.insert(
            firstName: draft.firstName,
            lastName: Value(draft.lastName),
            email: Value(draft.email),
            phone: Value(draft.phone),
            image: Value(draft.image),
            syncStatus: const Value('pending'),
          ),
        );

    await database.into(database.syncQueue).insert(
          db.SyncQueueCompanion.insert(
            operation: 'create',
            contactLocalId: row.id,
            payload: jsonEncode(draft.toJson()),
          ),
        );

    if (await connectivity.isOnline()) {
      await syncPending();
    }
    return _contactFromRow(row);
  }

  @override
  Future<Contact> updateContact(int localId, ContactDraft draft) async {
    final existing = await getContact(localId);
    if (existing == null) {
      throw StateError('Contact $localId does not exist');
    }

    final now = DateTime.now();
    await (database.update(database.contacts)
          ..where((table) => table.id.equals(localId)))
        .write(
      db.ContactsCompanion(
        firstName: Value(draft.firstName),
        lastName: Value(draft.lastName),
        email: Value(draft.email),
        phone: Value(draft.phone),
        image: Value(draft.image),
        syncStatus: const Value('pending'),
        updatedAt: Value(now),
      ),
    );

    final pendingUpdate = await (database.select(database.syncQueue)
          ..where((table) =>
              table.contactLocalId.equals(localId) &
              table.operation.equals('update') &
              table.status.isIn(['pending', 'failed'])))
        .getSingleOrNull();

    if (pendingUpdate == null) {
      await database.into(database.syncQueue).insert(
            db.SyncQueueCompanion.insert(
              operation: 'update',
              contactLocalId: localId,
              payload: jsonEncode(draft.toJson()),
            ),
          );
    } else {
      await (database.update(database.syncQueue)
            ..where((table) => table.id.equals(pendingUpdate.id)))
          .write(
        db.SyncQueueCompanion(
          payload: Value(jsonEncode(draft.toJson())),
          status: const Value('pending'),
          attempts: const Value(0),
          nextRetryAt: Value(now),
          lastError: const Value(null),
        ),
      );
    }

    if (await connectivity.isOnline()) {
      await syncPending();
    }
    final updated = await getContact(localId);
    return updated!;
  }

  @override
  Future<void> deleteContact(int localId) async {
    final existing = await getContact(localId);
    if (existing == null) return;

    await (database.delete(database.contacts)
          ..where((table) => table.id.equals(localId)))
        .go();

    // A delete makes older pending edits for the same record irrelevant.
    await (database.delete(database.syncQueue)
          ..where((table) => table.contactLocalId.equals(localId)))
        .go();

    if (existing.serverId != null) {
      await database.into(database.syncQueue).insert(
            db.SyncQueueCompanion.insert(
              operation: 'delete',
              contactLocalId: localId,
              payload: jsonEncode({'serverId': existing.serverId}),
            ),
          );
    }

    if (await connectivity.isOnline()) {
      await syncPending();
    }
  }

  @override
  Future<void> syncPending() async {
    if (!await connectivity.isOnline()) return;

    final now = DateTime.now();
    final items = await (database.select(database.syncQueue)
          ..where((table) =>
              table.status.isIn(['pending', 'failed']) &
              table.nextRetryAt.isSmallerOrEqualValue(now))
          ..orderBy([(table) => OrderingTerm.asc(table.createdAt)]))
        .get();

    for (final item in items) {
      final contact = await getContact(item.contactLocalId);
      if (item.operation != 'delete' && contact == null) {
        await (database.delete(database.syncQueue)
              ..where((table) => table.id.equals(item.id)))
            .go();
        continue;
      }

      try {
        switch (item.operation) {
          case 'create':
            final remote = await api.createUser(
              jsonDecode(item.payload) as Map<String, dynamic>,
            );
            await (database.update(database.contacts)
                  ..where((table) => table.id.equals(item.contactLocalId)))
                .write(
              db.ContactsCompanion(
                serverId: Value(remote.id),
                syncStatus: const Value('synced'),
                updatedAt: Value(DateTime.now()),
              ),
            );
            break;
          case 'update':
            final serverId = contact!.serverId;
            if (serverId == null) {
              throw const ApiException('Cannot update a contact without a server id');
            }
            try {
              await api.updateUser(
                serverId,
                jsonDecode(item.payload) as Map<String, dynamic>,
              );
              await (database.update(database.contacts)
                    ..where((table) => table.id.equals(item.contactLocalId)))
                  .write(
                const db.ContactsCompanion(syncStatus: Value('synced')),
              );
            } on ApiException catch (error) {
              if (error.statusCode != 409 && error.statusCode != 412) {
                rethrow;
              }

              // On a conflict, fetch the server version and apply last-write-wins
              // using updatedAt. A local edit that is newer stays queued.
              final remote = await api.fetchUser(serverId);
              final remoteUpdatedAt = remote.updatedAt ?? DateTime.now();
              if (remoteUpdatedAt.isAfter(contact.updatedAt)) {
                await (database.update(database.contacts)
                      ..where((table) => table.id.equals(item.contactLocalId)))
                    .write(
                  db.ContactsCompanion(
                    firstName: Value(remote.firstName),
                    lastName: Value(remote.lastName),
                    email: Value(remote.email),
                    phone: Value(remote.phone),
                    image: Value(remote.image),
                    serverId: Value(remote.id),
                    syncStatus: const Value('synced'),
                    updatedAt: Value(remoteUpdatedAt),
                  ),
                );
                await (database.delete(database.syncQueue)
                      ..where((table) => table.id.equals(item.id)))
                    .go();
                continue;
              }

              // The local edit is newer: keep it queued for the next sync.
              await (database.update(database.syncQueue)
                    ..where((table) => table.id.equals(item.id)))
                .write(
                  db.SyncQueueCompanion(
                    status: const Value('pending'),
                    attempts: const Value(0),
                    nextRetryAt: Value(DateTime.now()),
                    lastError: const Value(null),
                  ),
                );
                continue;
            }
            break;
          case 'delete':
            final payload = jsonDecode(item.payload) as Map<String, dynamic>;
            final serverId = payload['serverId'] as int?;
            if (serverId != null) {
              await api.deleteUser(serverId);
            }
            break;
          default:
            throw ApiException('Unknown sync operation: ${item.operation}');
        }

        await (database.delete(database.syncQueue)
              ..where((table) => table.id.equals(item.id)))
            .go();
      } catch (error) {
        final attempts = item.attempts + 1;
        final delaySeconds = attempts >= 6 ? 60 : 1 << attempts;
        await (database.update(database.syncQueue)
              ..where((table) => table.id.equals(item.id)))
            .write(
          db.SyncQueueCompanion(
            status: Value(attempts >= 5 ? 'failed' : 'pending'),
            attempts: Value(attempts),
            nextRetryAt: Value(DateTime.now().add(Duration(seconds: delaySeconds))),
            lastError: Value(error.toString()),
          ),
        );
      }
    }
  }

  @override
  Stream<SyncSummary> watchSyncSummary() {
    database.select(database.syncQueue)
      ..addColumns([database.syncQueue.status, database.syncQueue.id.count()]);
    // Drift's simple aggregate API is awkward here; keep a lightweight polling stream.
    return Stream.periodic(const Duration(seconds: 1)).asyncMap((_) async {
      final rows = await database.select(database.syncQueue).get();
      return SyncSummary(
        pending: rows.where((row) => row.status == 'pending').length,
        failed: rows.where((row) => row.status == 'failed').length,
      );
    });
  }

  Future<void> _upsertRemote(RemoteContact remote) async {
    final existing = await (database.select(database.contacts)
          ..where((table) => table.serverId.equals(remote.id)))
        .getSingleOrNull();

    if (existing == null) {
      await database.into(database.contacts).insert(
            db.ContactsCompanion.insert(
              serverId: Value(remote.id),
              firstName: remote.firstName,
              lastName: Value(remote.lastName),
              email: Value(remote.email),
              phone: Value(remote.phone),
              image: Value(remote.image),
              syncStatus: const Value('synced'),
            ),
          );
      return;
    }

    // Preserve local edits that have not been synced yet.
    if (existing.syncStatus != 'synced') return;

    await (database.update(database.contacts)
          ..where((table) => table.id.equals(existing.id)))
        .write(
      db.ContactsCompanion(
        firstName: Value(remote.firstName),
        lastName: Value(remote.lastName),
        email: Value(remote.email),
        phone: Value(remote.phone),
        image: Value(remote.image),
        syncStatus: const Value('synced'),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Contact _contactFromRow(db.Contact row) {
    return Contact(
      localId: row.id,
      serverId: row.serverId,
      firstName: row.firstName,
      lastName: row.lastName,
      email: row.email,
      phone: row.phone,
      image: row.image,
      syncStatus: _syncStatusFromText(row.syncStatus),
      updatedAt: row.updatedAt,
    );
  }

  SyncStatus _syncStatusFromText(String value) {
    switch (value) {
      case 'pending':
        return SyncStatus.pending;
      case 'failed':
        return SyncStatus.failed;
      default:
        return SyncStatus.synced;
    }
  }
}
