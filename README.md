# Meru Contacts

Offline-first Flutter contacts manager built for the Meru Technosoft assignment. It uses DummyJSON as the remote API, Drift (SQLite) as the local source of truth, Riverpod for state management, Dio for networking, and go_router for navigation.

## Features

- Paginated contact list with infinite scroll
- Debounced search by first name, last name, or email
- Create, edit, and delete contacts
- Offline-first behavior: local SQLite is the source of truth
- Pending sync queue for create, update, and delete operations
- Exponential backoff retry with `pending` and `failed` states
- Update compaction: repeated edits collapse into one queued update
- Conflict handling: fetches the server version and applies last-write-wins by `updatedAt`
- Connectivity-aware synchronization and manual pull-to-refresh
- Sync status badges and pending-work indicator

## Architecture

```text
lib/
  core/
    connectivity/      Connectivity abstraction
    database/          Drift tables and generated database code
    network/           DummyJSON API client and DTOs
  features/contacts/
    data/              Repository and sync queue logic
    domain/            Contact and ContactDraft models
    presentation/      Riverpod providers, list/detail/form pages
  main.dart            App bootstrap and routing
```

## Setup

```bash
flutter pub get
flutter run
```

## Tests

```bash
flutter analyze
flutter test
```

The repository tests cover offline creation, queued synchronization, update compaction, deletion, and conflict resolution.

## Offline Sync Design

1. Every local write updates SQLite immediately.
2. A corresponding operation is inserted into `sync_queue`.
3. When connectivity is available, `syncPending()` processes operations in creation order.
4. Failed operations use exponential backoff and are marked `failed` after repeated failures.
5. Repeated updates for the same contact compact into a single pending update.
6. On a `409`/`412` conflict, the app fetches the server version and applies last-write-wins using `updatedAt`.

## Build

```bash
flutter build apk --debug
```

The debug APK is generated at `build/app/outputs/flutter-apk/app-debug.apk`.

## Notes

This submission is late relative to the original Dec 23, 2026 deadline. The implementation includes the requested source code, architecture, tests, and buildable APK.
