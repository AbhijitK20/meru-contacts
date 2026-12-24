import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meru_contacts/features/contacts/data/contacts_repository.dart';
import 'package:meru_contacts/features/contacts/domain/contact.dart';
import 'package:meru_contacts/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:meru_contacts/main.dart';

class _FakeRepository implements ContactsRepository {
  final _controller = StreamController<List<Contact>>.broadcast();

  @override
  Stream<List<Contact>> watchContacts() => _controller.stream;

  @override
  Future<Contact?> getContact(int localId) async => null;

  @override
  Future<int> fetchPage({required int limit, required int skip, bool refresh = false}) async => 0;

  @override
  Future<List<Contact>> searchContacts(String query) async => const <Contact>[];

  @override
  Future<Contact> createContact(ContactDraft draft) async => throw UnimplementedError();

  @override
  Future<Contact> updateContact(int localId, ContactDraft draft) async => throw UnimplementedError();

  @override
  Future<void> deleteContact(int localId) async {}

  @override
  Future<void> syncPending() async {}

  @override
  Stream<SyncSummary> watchSyncSummary() => Stream.value(const SyncSummary(pending: 0, failed: 0));
}

void main() {
  testWidgets('Contacts list smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactsRepositoryProvider.overrideWithValue(_FakeRepository()),
        ],
        child: const MeruContactsApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Contacts'), findsOneWidget);
  });
}
