import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/connectivity/connectivity_service.dart';
import 'package:drift_flutter/drift_flutter.dart';
import '../../../../core/network/contacts_api.dart';
import '../../data/contacts_repository.dart';
import '../../domain/contact.dart';
import '../../../../core/database/app_database.dart' hide Contact;

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase(driftDatabase(name: 'meru_contacts'));
  ref.onDispose(database.close);
  return database;
});

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return const ConnectivityService();
});

final contactsApiProvider = Provider<DummyJsonContactsApi>((ref) {
  return DummyJsonContactsApi();
});

final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  return DriftContactsRepository(
    database: ref.watch(appDatabaseProvider),
    api: ref.watch(contactsApiProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  );
});

final searchQueryProvider = StateProvider<String>((ref) => '');

final contactsStreamProvider = StreamProvider<List<Contact>>((ref) {
  return ref.watch(contactsRepositoryProvider).watchContacts();
});

final searchResultsProvider = FutureProvider<List<Contact>>((ref) async {
  final query = ref.watch(searchQueryProvider);
  if (query.trim().isEmpty) {
    return ref.watch(contactsStreamProvider).value ?? const <Contact>[];
  }
  return ref.watch(contactsRepositoryProvider).searchContacts(query);
});

final syncSummaryProvider = StreamProvider<SyncSummary>((ref) {
  return ref.watch(contactsRepositoryProvider).watchSyncSummary();
});
