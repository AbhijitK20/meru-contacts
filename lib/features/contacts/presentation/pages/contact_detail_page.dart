import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/contact.dart';
import '../providers/contacts_providers.dart';

class ContactDetailPage extends ConsumerWidget {
  const ContactDetailPage({super.key, required this.localId});

  final int localId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = ref.watch(contactsStreamProvider).valueOrNull?.firstWhere(
          (item) => item.localId == localId,
          orElse: () => Contact(
            localId: localId,
            firstName: 'Loading',
            updatedAt: DateTime.now(),
          ),
        );

    if (contact == null || contact.firstName == 'Loading') {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(contact.fullName),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () => context.push('/contacts/$localId/edit'),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, ref, contact),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: CircleAvatar(
              radius: 48,
              backgroundImage:
                  contact.image == null ? null : NetworkImage(contact.image!),
              child: contact.image == null
                  ? Text(
                      contact.firstName.isEmpty
                          ? '?'
                          : contact.firstName[0].toUpperCase(),
                      style: const TextStyle(fontSize: 32),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 24),
          _DetailRow(label: 'First name', value: contact.firstName),
          _DetailRow(label: 'Last name', value: contact.lastName),
          _DetailRow(label: 'Email', value: contact.email),
          _DetailRow(label: 'Phone', value: contact.phone),
          _DetailRow(label: 'Sync status', value: contact.syncStatus.name),
          if (contact.serverId != null)
            _DetailRow(label: 'Server id', value: contact.serverId.toString()),
        ],
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Contact contact,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text('Delete ${contact.fullName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await ref.read(contactsRepositoryProvider).deleteContact(contact.localId);
      if (context.mounted) context.pop();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $error')),
        );
      }
    }
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          Expanded(child: Text(value.isEmpty ? '-' : value)),
        ],
      ),
    );
  }
}
