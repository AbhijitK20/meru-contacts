
enum SyncStatus { synced, pending, failed }

class Contact {
  const Contact({
    required this.localId,
    this.serverId,
    required this.firstName,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.image,
    this.syncStatus = SyncStatus.synced,
    required this.updatedAt,
  });

  final int localId;
  final int? serverId;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? image;
  final SyncStatus syncStatus;
  final DateTime updatedAt;

  String get fullName {
    final parts = [firstName, lastName]
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.isEmpty ? 'Unnamed contact' : parts.join(' ');
  }

  Contact copyWith({
    int? localId,
    int? serverId,
    bool clearServerId = false,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? image,
    bool clearImage = false,
    SyncStatus? syncStatus,
    DateTime? updatedAt,
  }) {
    return Contact(
      localId: localId ?? this.localId,
      serverId: clearServerId ? null : (serverId ?? this.serverId),
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      image: clearImage ? null : (image ?? this.image),
      syncStatus: syncStatus ?? this.syncStatus,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': serverId,
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'phone': phone,
        'image': image,
      };

}

class ContactDraft {
  const ContactDraft({
    required this.firstName,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.image,
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? image;

  Map<String, dynamic> toJson() => {
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'phone': phone,
        'image': image,
      };

}
