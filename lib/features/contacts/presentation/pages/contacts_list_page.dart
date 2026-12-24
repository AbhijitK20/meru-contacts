import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/contact.dart';
import '../providers/contacts_providers.dart';

class ContactsListPage extends ConsumerStatefulWidget {
  const ContactsListPage({super.key});

  @override
  ConsumerState<ContactsListPage> createState() => _ContactsListPageState();
}

class _ContactsListPageState extends ConsumerState<ContactsListPage> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;
  bool _isInitialLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _skip = 0;
  String? _initialError;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitial());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isInitialLoading = true;
      _initialError = null;
    });
    try {
      final repository = ref.read(contactsRepositoryProvider);
      final count = await repository.fetchPage(limit: 10, skip: 0);
      if (mounted) {
        setState(() {
          _skip = count;
          _hasMore = count == 10;
          _isInitialLoading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _initialError = error.toString();
          _isInitialLoading = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    try {
      final repository = ref.read(contactsRepositoryProvider);
      final count = await repository.fetchPage(limit: 10, skip: 0, refresh: true);
      await repository.syncPending();
      if (mounted) {
        setState(() {
          _skip = count;
          _hasMore = count == 10;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Refresh failed: $error')),
        );
      }
    }
  }

  Future<void> _loadMore() async {
    final query = ref.read(searchQueryProvider);
    if (query.trim().isNotEmpty || _isLoadingMore || !_hasMore) return;

    setState(() => _isLoadingMore = true);
    try {
      final repository = ref.read(contactsRepositoryProvider);
      final count = await repository.fetchPage(limit: 10, skip: _skip);
      if (mounted) {
        setState(() {
          _skip += count;
          _hasMore = count == 10;
          _isLoadingMore = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _isLoadingMore = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load more contacts: $error')),
        );
      }
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      ref.read(searchQueryProvider.notifier).state = value;
    });
  }

  Future<void> _deleteContact(Contact contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text('Delete ${contact.fullName}? This cannot be undone.'),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${contact.fullName} deleted')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final contactsAsync = ref.watch(searchResultsProvider);
    final syncSummary = ref.watch(syncSummaryProvider).valueOrNull;
    final contacts = contactsAsync.valueOrNull ?? const <Contact>[];

    Widget body;
    if (_isInitialLoading && contacts.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_initialError != null && contacts.isEmpty) {
      body = _ErrorState(
        message: _initialError!,
        onRetry: _loadInitial,
      );
    } else if (contacts.isEmpty) {
      body = _EmptyState(onRefresh: _refresh);
    } else {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: ListView.separated(
          controller: _scrollController,
          itemCount: contacts.length + (_isLoadingMore ? 1 : 0),
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index == contacts.length) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final contact = contacts[index];
            return Dismissible(
              key: ValueKey(contact.localId),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) async {
                await _deleteContact(contact);
                return false;
              },
              background: Container(
                color: Colors.red,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                child: const Icon(Icons.delete, color: Colors.white),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundImage: contact.image == null
                      ? null
                      : NetworkImage(contact.image!),
                  child: contact.image == null
                      ? Text(contact.firstName.isEmpty
                          ? '?'
                          : contact.firstName[0].toUpperCase())
                      : null,
                ),
                title: Text(
                  contact.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${contact.email}\n${contact.phone}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: _SyncBadge(status: contact.syncStatus),
                onTap: () => context.push('/contacts/${contact.localId}'),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          if (syncSummary != null && syncSummary.hasPendingWork)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Text(
                  '${syncSummary.pending + syncSummary.failed} pending',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search by name or email',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/contacts/new'),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.contacts_outlined, size: 64),
            const SizedBox(height: 16),
            Text(
              'No contacts yet',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Pull to refresh or create a contact. The app works offline after the first sync.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRefresh, child: const Text('Refresh')),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 64),
            const SizedBox(height: 16),
            Text(
              'Could not load contacts',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (status) {
      SyncStatus.synced => (Icons.cloud_done, Colors.green),
      SyncStatus.pending => (Icons.cloud_upload, Colors.orange),
      SyncStatus.failed => (Icons.cloud_off, Colors.red),
    };
    return Icon(icon, color: color, size: 20);
  }
}
