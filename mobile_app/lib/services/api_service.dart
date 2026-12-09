import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/services/activity_draft_service.dart';
import 'mock_data_service.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  static const String _productionBaseUrl = 'https://api.campusmotion.ch';
  static const String _baseUrlOverride = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: _productionBaseUrl,
  );

  static const String stagingBaseUrl = 'https://api.staging.campusmotion.ch';

  /// The API address for this build. A debug or profile build can point at any
  /// server with `--dart-define=API_BASE_URL=...`. A release build accepts the
  /// override only for the staging API, so credentials and tokens never go to
  /// an unknown server and the web build deployed to staging talks to staging.
  static final String baseUrl = resolveBaseUrl(
    releaseMode: kReleaseMode,
    override: _baseUrlOverride,
  );

  @visibleForTesting
  static String resolveBaseUrl({
    required bool releaseMode,
    required String override,
  }) => !releaseMode || override == stagingBaseUrl
      ? override
      : _productionBaseUrl;

  static const String _tokenStorageKey = 'access_token';

  static const bool _launchedInMockMode = bool.fromEnvironment(
    'MOCK_API',
    defaultValue: false,
  );

  /// Global developer bypass / mock mode switch.
  /// Can be activated via --dart-define=MOCK_API=true or at runtime.
  static bool mockMode = _launchedInMockMode;

  /// Called once when an authenticated request receives HTTP 401.
  static VoidCallback? onSessionExpired;

  /// Demo mode is for developers and the offline web demo, never for release.
  static bool isDemoModeAvailable({bool debugBuild = kDebugMode}) =>
      debugBuild || mockMode;

  static const Duration _storageTimeout = Duration(seconds: 2);

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  String? _token;
  bool _sessionExpired = false;
  int _sessionGeneration = 0;
  Future<void>? _activeSessionOp;

  String? get token => _token;
  int get sessionGeneration => _sessionGeneration;

  Future<T> _withSessionLock<T>(Future<T> Function() action) async {
    while (_activeSessionOp != null) {
      await _activeSessionOp;
    }
    final done = Completer<void>();
    _activeSessionOp = done.future;
    try {
      return await action();
    } finally {
      _activeSessionOp = null;
      done.complete();
    }
  }

  /// Sets the access token. With [persist] false it stays in memory only.
  Future<void> setToken(String? token, {bool persist = true}) {
    return _withSessionLock(() async {
      _token = token;
      _sessionGeneration++;
      _sessionExpired = false;
      if (!persist) return;
      try {
        if (token != null) {
          await _secureStorage
              .write(key: _tokenStorageKey, value: token)
              .timeout(_storageTimeout);
        } else {
          await _secureStorage
              .delete(key: _tokenStorageKey)
              .timeout(_storageTimeout);
        }
      } catch (_) {
        // Ignore secure storage platform errors when unavailable
      }
    });
  }

  Future<void> _deleteToken() async {
    _token = null;
    try {
      await _secureStorage
          .delete(key: _tokenStorageKey)
          .timeout(_storageTimeout);
    } catch (_) {
      // Ignore secure storage platform errors when unavailable
    }
  }

  Future<void> clearToken() {
    return _withSessionLock(() async {
      _sessionGeneration++;
      _sessionExpired = false;
      await _deleteToken();
    });
  }

  /// Clears the stored token and local workout records only when
  /// [expectedGeneration] still matches the active session, preventing a slow
  /// logout from wiping a replacement session.
  Future<bool> clearSessionIfCurrent(int expectedGeneration) {
    return _withSessionLock(() async {
      if (_sessionGeneration != expectedGeneration) return false;
      _sessionGeneration++;
      _sessionExpired = false;
      await _deleteToken();
      await ActivityDraftService().clearAll();
      return true;
    });
  }

  Future<String?> loadStoredToken() async {
    final generationBeforeRead = _sessionGeneration;
    String? storedToken;
    try {
      storedToken = await _secureStorage
          .read(key: _tokenStorageKey)
          .timeout(_storageTimeout);
    } catch (_) {
      storedToken = null;
    }
    if (_sessionGeneration != generationBeforeRead) {
      return _token;
    }
    _token = storedToken;
    _sessionGeneration++;
    if (_token != null) {
      _sessionExpired = false;
    }
    return _token;
  }

  void enableMockMode() {
    mockMode = true;
  }

  /// Ends a runtime mock session; a `MOCK_API=true` launch stays in mock mode.
  void disableMockMode() {
    mockMode = _launchedInMockMode;
  }

  bool get isAuthenticated => _token != null;

  Map<String, String> _getHeaders() {
    final headers = {'Content-Type': 'application/json; charset=UTF-8'};
    if (_token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  String _buildUrl(String path) {
    // Ensure path starts with a slash
    final formattedPath = path.startsWith('/') ? path : '/$path';
    return '$baseUrl$formattedPath';
  }

  /// Default limit for a request, so a stalled connection fails instead of
  /// leaving the user on a spinner.
  static const Duration requestTimeout = Duration(seconds: 30);

  bool _isExcludedAuthEndpoint(String method, Uri uri) =>
      (method == 'POST' &&
          (uri.path == '/auth/login' ||
              uri.path == '/auth/register' ||
              uri.path == '/auth/logout')) ||
      (method == 'PUT' && uri.path == '/auth/password');

  Future<void> _handleUnauthorized(
    String method,
    Uri uri,
    http.Response response,
    int requestGeneration,
  ) async {
    if (response.statusCode != 401 || _isExcludedAuthEndpoint(method, uri)) {
      return;
    }
    await _withSessionLock(() async {
      if (requestGeneration != _sessionGeneration || _sessionExpired) return;
      _sessionExpired = true;
      await _deleteToken();
      await ActivityDraftService().clearAll();
      if (requestGeneration != _sessionGeneration) return;
      onSessionExpired?.call();
    });
  }

  /// Sends one request. A timeout is always rethrown. In debug builds any other
  /// failure, or a 5xx answer, falls back to [mock].
  Future<http.Response> _send(
    String method,
    String path,
    Future<http.Response> Function(Uri uri, Map<String, String> headers) send,
    http.Response Function() mock, {
    Duration? timeout,
  }) async {
    if (mockMode) {
      return mock();
    }
    final uri = Uri.parse(_buildUrl(path));
    final requestGeneration = _sessionGeneration;
    final headers = _getHeaders();
    final http.Response response;
    try {
      response = await send(uri, headers).timeout(timeout ?? requestTimeout);
      if (response.statusCode >= 500 && kDebugMode) {
        debugPrint(
          '[ApiService] Server returned ${response.statusCode} on $path. Falling back to developer mock data.',
        );
        return mock();
      }
    } on TimeoutException {
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[ApiService] Request failed on $path ($e). Falling back to developer mock data.',
        );
        return mock();
      }
      rethrow;
    }
    await _handleUnauthorized(method, uri, response, requestGeneration);
    return response;
  }

  Future<http.Response> get(String path, {Duration? timeout}) => _send(
    'GET',
    path,
    (uri, headers) => http.get(uri, headers: headers),
    () => MockDataService().handleGet(path, headers: _getHeaders()),
    timeout: timeout,
  );

  Future<http.Response> post(String path, dynamic body) => _send(
    'POST',
    path,
    (uri, headers) => http.post(
      uri,
      headers: headers,
      body: body != null ? json.encode(body) : null,
    ),
    () => MockDataService().handlePost(path, body),
  );

  Future<http.Response> uploadFile(
    String path, {
    required List<int> bytes,
    required String filename,
    required String field,
    Map<String, String>? fields,
  }) async {
    if (mockMode) {
      return MockDataService().handleUpload(
        path,
        bytes: bytes,
        filename: filename,
        field: field,
        fields: fields,
      );
    }
    final uri = Uri.parse(_buildUrl(path));
    final requestGeneration = _sessionGeneration;
    final request = http.MultipartRequest('POST', uri);
    request.headers.addAll(_getHeaders()..remove('Content-Type'));
    if (fields != null) {
      request.fields.addAll(fields);
    }
    request.files.add(
      http.MultipartFile.fromBytes(field, bytes, filename: filename),
    );
    final streamed = await request.send().timeout(const Duration(seconds: 45));
    final response = await http.Response.fromStream(
      streamed,
    ).timeout(const Duration(seconds: 45));
    await _handleUnauthorized('POST', uri, response, requestGeneration);
    return response;
  }

  Future<http.Response> put(String path, dynamic body) => _send(
    'PUT',
    path,
    (uri, headers) => http.put(
      uri,
      headers: headers,
      body: body != null ? json.encode(body) : null,
    ),
    () => MockDataService().handlePut(path, body),
  );

  Future<http.Response> delete(String path) => _send(
    'DELETE',
    path,
    (uri, headers) => http.delete(uri, headers: headers),
    () => MockDataService().handleDelete(path),
  );
}
