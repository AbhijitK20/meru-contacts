import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/contacts/presentation/pages/contact_detail_page.dart';
import 'features/contacts/presentation/pages/contact_form_page.dart';
import 'features/contacts/presentation/pages/contacts_list_page.dart';
import 'features/contacts/presentation/providers/contacts_providers.dart';

void main() {
  runApp(const ProviderScope(child: MeruContactsApp()));
}

class MeruContactsApp extends ConsumerStatefulWidget {
  const MeruContactsApp({super.key});

  @override
  ConsumerState<MeruContactsApp> createState() => _MeruContactsAppState();
}

class _MeruContactsAppState extends ConsumerState<MeruContactsApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(contactsRepositoryProvider).syncPending();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<bool>>(connectivityStatusProvider, (_, next) {
      if (next.valueOrNull == true) {
        ref.read(contactsRepositoryProvider).syncPending();
      }
    });

    final router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (_, __) => const ContactsListPage(),
        ),
        GoRoute(
          path: '/contacts/new',
          builder: (_, __) => const ContactFormPage(),
        ),
        GoRoute(
          path: '/contacts/:id',
          builder: (_, state) => ContactDetailPage(
            localId: int.parse(state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/contacts/:id/edit',
          builder: (_, state) => ContactFormPage(
            localId: int.parse(state.pathParameters['id']!),
          ),
        ),
      ],
    );

    return MaterialApp.router(
      title: 'Meru Contacts',
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      routerConfig: router,
    );
  }
}

final connectivityStatusProvider = StreamProvider<bool>((ref) {
  return ref.watch(connectivityServiceProvider).onlineChanges;
});
