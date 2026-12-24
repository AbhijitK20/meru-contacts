import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

void main() {
  runApp(const ProviderScope(child: MeruContactsApp()));
}

class MeruContactsApp extends StatelessWidget {
  const MeruContactsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Meru Contacts',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      routerConfig: GoRouter(
        routes: <RouteBase>[
          GoRoute(path: '/', builder: (_, __) => const ContactsListPage()),
        ],
      ),
    );
  }
}

class ContactsListPage extends StatelessWidget {
  const ContactsListPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contacts')),
      body: const Center(child: Text('Offline-first contacts scaffold')),
    );
  }
}
