import 'dart:async';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_config.dart';

/// Body of every API answer: `{ success, message, data, meta }`.
class ApiResponse {
  ApiResponse(this.body);

  final Map<String, dynamic> body;

  dynamic get data => body['data'];
  String get message => (body['message'] ?? '').toString();
  Map<String, dynamic> get meta => asMap(body['meta']);

  List<Map<String, dynamic>> get list => asMapList(data);
  Map<String, dynamic> get map => asMap(data);
}

/// A failed request, with a readable message and field errors for forms.
class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, Map<String, String>? errors}) : errors = errors ?? {};

  final String message;
  final int status;
  final Map<String, String> errors;

  @override
  String toString() => message;
}

Map<String, dynamic> asMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Map<String, dynamic>> asMapList(dynamic value) =>
    value is List ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

/// The one place that talks to the backend API (mirrors frontend/src/services/api.js).
class Api {
  Api._();

  static const _tokenKey = 'kr_token';

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: '${AppConfig.apiUrl}/api',
      connectTimeout: const Duration(seconds: 75),
      receiveTimeout: const Duration(seconds: 75),
      // Let every status through; errors are turned into ApiException below.
      validateStatus: (_) => true,
    ),
  );

  static String? _token;
  static String language = 'bn';

  /// Called when the server says the session is over (401).
  static void Function()? onUnauthorized;

  static String? get token => _token;

  static Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  static Future<void> setToken(String? value) async {
    _token = (value == null || value.isEmpty) ? null : value;
    final prefs = await SharedPreferences.getInstance();
    if (_token == null) {
      await prefs.remove(_tokenKey);
    } else {
      await prefs.setString(_tokenKey, _token!);
    }
  }

  static Map<String, dynamic> _headers() => {
        if (_token != null) 'Authorization': 'Bearer $_token',
        'Accept-Language': language,
      };

  /// Removes empty values so they are not sent as filters.
  static Map<String, dynamic>? _clean(Map<String, dynamic>? params) {
    if (params == null) return null;
    final out = <String, dynamic>{};
    params.forEach((key, value) {
      if (value == null) return;
      if (value is String && value.isEmpty) return;
      out[key] = value is bool ? value.toString() : value;
    });
    return out;
  }

  static Future<ApiResponse> _send(Future<Response<dynamic>> Function() request) async {
    final bn = language != 'en';
    Response<dynamic> response;
    try {
      response = await request();
    } on DioException catch (e) {
      final timeout = e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout;
      throw ApiException(timeout
          ? (bn ? 'সার্ভার সাড়া দিচ্ছে না। একটু পরে আবার চেষ্টা করুন।' : 'The server is not responding. Please try again shortly.')
          : (bn ? 'সার্ভারের সঙ্গে সংযোগ করা যাচ্ছে না। ইন্টারনেট সংযোগ দেখুন।' : 'Cannot reach the server. Please check your internet connection.'));
    }

    final status = response.statusCode ?? 0;
    final body = asMap(response.data);
    if (status >= 200 && status < 300) return ApiResponse(body);

    final errors = <String, String>{};
    asMap(body['errors']).forEach((k, v) => errors[k] = v.toString());
    final message = (body['message'] as String?) ??
        (bn ? 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।' : 'Something went wrong. Please try again.');
    if (status == 401 && _token != null) onUnauthorized?.call();
    throw ApiException(message, status: status, errors: errors);
  }

  static Future<ApiResponse> get(String path, [Map<String, dynamic>? params]) =>
      _send(() => _dio.get(path, queryParameters: _clean(params), options: Options(headers: _headers())));

  static Future<ApiResponse> post(String path, [Object? data]) =>
      _send(() => _dio.post(path, data: data, options: Options(headers: _headers())));

  static Future<ApiResponse> put(String path, [Object? data]) =>
      _send(() => _dio.put(path, data: data, options: Options(headers: _headers())));

  static Future<ApiResponse> patch(String path, [Object? data]) =>
      _send(() => _dio.patch(path, data: data ?? <String, dynamic>{}, options: Options(headers: _headers())));

  static Future<ApiResponse> delete(String path) =>
      _send(() => _dio.delete(path, options: Options(headers: _headers())));

  /// Builds multipart form data (for forms with photos). Lists are sent as JSON.
  static Future<FormData> formData(
    Map<String, dynamic> values, {
    List<String> filePaths = const [],
    String fileField = 'images',
  }) async {
    final form = FormData();
    values.forEach((key, value) {
      if (value == null) return;
      if (value is List) {
        form.fields.add(MapEntry(key, '[${value.map((e) => e is String ? '"$e"' : '$e').join(',')}]'));
      } else {
        form.fields.add(MapEntry(key, value.toString()));
      }
    });
    for (final path in filePaths) {
      form.files.add(MapEntry(fileField, await MultipartFile.fromFile(path, filename: path.split(RegExp(r'[\\/]')).last)));
    }
    return form;
  }

  /// Turns a stored photo path into a full URL.
  static String? mediaUrl(dynamic path) {
    if (path == null) return null;
    final text = path.toString();
    if (text.isEmpty) return null;
    if (text.startsWith('http://') || text.startsWith('https://')) return text;
    return '${AppConfig.apiUrl}$text';
  }
}
