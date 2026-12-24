import 'package:dio/dio.dart';

DateTime? _parseDateTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }
  return null;
}


class RemoteContact {
  const RemoteContact({
    required this.id,
    required this.firstName,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.image,
    this.updatedAt,
  });

  final int id;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? image;
  final DateTime? updatedAt;

  factory RemoteContact.fromJson(Map<String, dynamic> json) {
    return RemoteContact(
      id: (json['id'] as num).toInt(),
      firstName: (json['firstName'] ?? '').toString(),
      lastName: (json['lastName'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      image: json['image']?.toString(),
      updatedAt: _parseDateTime(json['updatedAt'] ?? json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'phone': phone,
        'image': image,
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
      };
}

class RemotePage {
  const RemotePage({
    required this.items,
    required this.total,
    required this.skip,
    required this.limit,
  });

  final List<RemoteContact> items;
  final int total;
  final int skip;
  final int limit;
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class DummyJsonContactsApi {
  DummyJsonContactsApi({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://dummyjson.com',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 10),
              sendTimeout: const Duration(seconds: 10),
            ));

  final Dio _dio;

  Future<RemotePage> fetchUsers({int limit = 10, int skip = 0}) {
    return _get('/users', queryParameters: {'limit': limit, 'skip': skip});
  }

  Future<RemotePage> searchUsers(String query, {int limit = 10, int skip = 0}) {
    return _get('/users/search',
        queryParameters: {'q': query, 'limit': limit, 'skip': skip});
  }

  Future<RemoteContact> fetchUser(int id) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/users/$id');
      return RemoteContact.fromJson(response.data!);
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<RemoteContact> createUser(Map<String, dynamic> payload) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/users/add',
        data: payload,
      );
      return RemoteContact.fromJson(response.data!);
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<RemoteContact> updateUser(int id, Map<String, dynamic> payload) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/users/$id',
        data: payload,
      );
      return RemoteContact.fromJson(response.data!);
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<void> deleteUser(int id) async {
    try {
      await _dio.delete('/users/$id');
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<RemotePage> _get(String path,
      {required Map<String, dynamic> queryParameters}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: queryParameters,
      );
      final data = response.data!;
      final users = (data['users'] as List<dynamic>? ?? const [])
          .map((item) => RemoteContact.fromJson(item as Map<String, dynamic>))
          .toList();
      return RemotePage(
        items: users,
        total: (data['total'] as num?)?.toInt() ?? users.length,
        skip: (data['skip'] as num?)?.toInt() ?? 0,
        limit: (data['limit'] as num?)?.toInt() ?? users.length,
      );
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  ApiException _toApiException(DioException error) {
    final statusCode = error.response?.statusCode;
    final data = error.response?.data;
    final message = (data is Map && data['message'] != null)
        ? data['message'].toString()
        : (error.message ?? 'Network request failed');
    return ApiException(message, statusCode: statusCode);
  }
}
