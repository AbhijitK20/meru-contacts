import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:meru_contacts/core/connectivity/connectivity_service.dart';
import 'package:meru_contacts/core/database/app_database.dart';
import 'package:meru_contacts/core/network/contacts_api.dart';
import 'package:meru_contacts/features/contacts/data/contacts_repository.dart';
import 'package:meru_contacts/features/contacts/domain/contact.dart';

class _MockApi extends Mock implements DummyJsonContactsApi {}

class _OfflineConnectivity extends ConnectivityService {
  @override
  Future<bool> isOnline() async => false;

  @override
  Stream<bool> get onlineChanges => Stream.value(false);
}

class _OnlineConnectivity extends ConnectivityService {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onlineChanges => Stream.value(true);
}

void main() {
  late AppDatabase database;
  late _MockApi api;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    api = _MockApi();
    registerFallbackValue(<String, dynamic>{});
  });

  tearDown(() async {
    await database.close();
  });

  test('creates a contact offline and queues a create operation', () async {
    final repository = DriftContactsRepository(
      database: database,
      api: api,
      connectivity: _OfflineConnectivity(),
    );

    final contact = await repository.createContact(
      const ContactDraft(firstName: 'Ada', lastName: 'Lovelace'),
    );

    expect(contact.syncStatus, SyncStatus.pending);
    final rows = await database.select(database.syncQueue).get();
    expect(rows, hasLength(1));
    expect(rows.single.operation, 'create');
    verifyNever(() => api.createUser(any()));
  });

  test('syncs a queued create when online', () async {
    when(() => api.createUser(any())).thenAnswer(
      (_) async => const RemoteContact(
        id: 42,
        firstName: 'Ada',
        lastName: 'Lovelace',
      ),
    );

    final offlineRepository = DriftContactsRepository(
      database: database,
      api: api,
      connectivity: _OfflineConnectivity(),
    );
    await offlineRepository.createContact(
      const ContactDraft(firstName: 'Ada', lastName: 'Lovelace'),
    );

    final onlineRepository = DriftContactsRepository(
      database: database,
      api: api,
      connectivity: _OnlineConnectivity(),
    );
    await onlineRepository.syncPending();

    final contacts = await database.select(database.contacts).get();
    expect(contacts.single.serverId, 42);
    expect(contacts.single.syncStatus, 'synced');
    expect(await database.select(database.syncQueue).get(), isEmpty);
    verify(() => api.createUser(any())).called(1);
  });

  test('compacts repeated updates into one queue item', () async {
    final repository = DriftContactsRepository(
      database: database,
      api: api,
      connectivity: _OfflineConnectivity(),
    );

    await database.into(database.contacts).insert(
      ContactsCompanion.insert(
        serverId: const Value(1),
        firstName: 'Ada',
        syncStatus: const Value('synced'),
      ),
    );
    final contact = (await database.select(database.contacts).get()).single;
    await repository.updateContact(contact.id, const ContactDraft(firstName: 'Ada', lastName: 'Byron'));
    await repository.updateContact(contact.id, const ContactDraft(firstName: 'Ada', lastName: 'Lovelace'));

    final rows = await database.select(database.syncQueue).get();
    expect(rows, hasLength(1));
    expect(rows.single.operation, 'update');
    expect(rows.single.payload, contains('Lovelace'));
  });

  test('deletes locally and queues a delete for synced contacts', () async {
    await database.into(database.contacts).insert(
          ContactsCompanion.insert(
            serverId: const Value(7),
            firstName: 'Grace',
            syncStatus: const Value('synced'),
          ),
        );
    final contact = (await database.select(database.contacts).get()).single;

    final repository = DriftContactsRepository(
      database: database,
      api: api,
      connectivity: _OfflineConnectivity(),
    );
    await repository.deleteContact(contact.id);

    expect(await database.select(database.contacts).get(), isEmpty);
    final rows = await database.select(database.syncQueue).get();
    expect(rows, hasLength(1));
    expect(rows.single.operation, 'delete');
  });

  test('applies the server version on an update conflict', () async {
    when(() => api.createUser(any())).thenAnswer(
      (_) async => const RemoteContact(id: 9, firstName: 'Ada'),
    );
    when(() => api.updateUser(9, any())).thenThrow(
      const ApiException('conflict', statusCode: 409),
    );
    when(() => api.fetchUser(9)).thenAnswer(
      (_) async => RemoteContact(
        id: 9,
        firstName: 'Server Ada',
        updatedAt: DateTime.now().add(const Duration(minutes: 1)),
      ),
    );

    final offlineRepository = DriftContactsRepository(
      database: database,
      api: api,
      connectivity: _OfflineConnectivity(),
    );
    final created = await offlineRepository.createContact(
      const ContactDraft(firstName: 'Ada'),
    );
    final onlineRepository = DriftContactsRepository(
      database: database,
      api: api,
      connectivity: _OnlineConnectivity(),
    );
    await onlineRepository.syncPending();

    await onlineRepository.updateContact(
      created.localId,
      const ContactDraft(firstName: 'Local Ada'),
    );
    await onlineRepository.syncPending();

    final contact = await onlineRepository.getContact(created.localId);
    expect(contact!.firstName, 'Server Ada');
    expect(contact.syncStatus, SyncStatus.synced);
    expect(await database.select(database.syncQueue).get(), isEmpty);
    verify(() => api.fetchUser(9)).called(1);
  });
}
