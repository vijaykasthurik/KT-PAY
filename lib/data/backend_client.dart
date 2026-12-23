import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/payment_order.dart';

enum BackendErrorType { offline, serverError, invalidConfig }

class BackendException implements Exception {
  const BackendException(this.type, this.message);

  final BackendErrorType type;
  final String message;

  bool get isOffline => type == BackendErrorType.offline;

  @override
  String toString() => 'BackendException($type): $message';
}

/// Abstract backend interface so tests can inject a fake implementation
/// that exists only inside the test directory.
abstract class PaymentBackendClient {
  Future<void> ping();

  Future<void> health();

  Future<PaymentOrder> createOrder({
    required String orderId,
    required int rupees,
  });

  Future<PaymentOrder> checkOrder({
    required String orderId,
    bool force = false,
  });

  Future<PaymentOrder> cancelOrder({required String orderId});
}

/// Production Google Apps Script web app client.
///
/// Properly handles Apps Script's HTTP 302 redirect on POST by inspecting the
/// Location header and issuing a GET ONLY if the redirect host is
/// `script.google.com` or ends with `.googleusercontent.com` over HTTPS.
class AppsScriptBackendClient implements PaymentBackendClient {
  AppsScriptBackendClient({
    required this.backendUrl,
    required this.appKey,
    this.timeout = const Duration(seconds: 20),
  });

  final String backendUrl;
  final String appKey;
  final Duration timeout;

  /// Validate redirect URI host strictly per security spec.
  static bool isAllowedRedirectUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'script.google.com' ||
        host.endsWith('.googleusercontent.com');
  }

  @override
  Future<void> ping() async {
    final json = await _post({'action': 'ping'});
    if (json['ok'] != true) {
      throw const BackendException(BackendErrorType.serverError, 'Ping failed');
    }
  }

  @override
  Future<void> health() async {
    final json = await _post({'action': 'health'});
    if (json['ok'] != true) {
      throw BackendException(
        BackendErrorType.serverError,
        (json['error'] as String?) ?? 'Health check failed',
      );
    }
  }

  @override
  Future<PaymentOrder> createOrder({
    required String orderId,
    required int rupees,
  }) async {
    final json = await _post({
      'action': 'createOrder',
      'orderId': orderId,
      'rupees': rupees,
    });
    return _parseOrderResponse(json);
  }

  @override
  Future<PaymentOrder> checkOrder({
    required String orderId,
    bool force = false,
  }) async {
    final json = await _post({
      'action': 'checkOrder',
      'orderId': orderId,
      if (force) 'force': true,
    });
    return _parseOrderResponse(json);
  }

  @override
  Future<PaymentOrder> cancelOrder({required String orderId}) async {
    final json = await _post({
      'action': 'cancelOrder',
      'orderId': orderId,
    });
    return _parseOrderResponse(json);
  }

  PaymentOrder _parseOrderResponse(Map<String, dynamic> json) {
    final orderMap = json['order'];
    if (orderMap is! Map<String, dynamic>) {
      throw const BackendException(
        BackendErrorType.serverError,
        'Unexpected server response.',
      );
    }
    return PaymentOrder.fromJson(orderMap);
  }

  Future<Map<String, dynamic>> _post(Map<String, dynamic> payload) async {
    final uri = Uri.tryParse(backendUrl);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.toLowerCase() != 'script.google.com') {
      throw const BackendException(
        BackendErrorType.invalidConfig,
        'Invalid backend URL configuration.',
      );
    }

    final bodyBytes = utf8.encode(
      jsonEncode({
        'key': appKey,
        ...payload,
      }),
    );

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final responseBody = await _sendPostWithSafeRedirect(
        client: client,
        uri: uri,
        bodyBytes: bodyBytes,
      ).timeout(timeout);

      Map<String, dynamic> decoded;
      try {
        final raw = jsonDecode(responseBody);
        if (raw is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON object');
        }
        decoded = raw;
      } on FormatException {
        throw const BackendException(
          BackendErrorType.serverError,
          'Server returned an unreadable response.',
        );
      }

      if (decoded['ok'] != true) {
        throw BackendException(
          BackendErrorType.serverError,
          (decoded['error'] as String?) ?? 'Server rejected the request.',
        );
      }
      return decoded;
    } on BackendException {
      rethrow;
    } on TimeoutException {
      throw const BackendException(
        BackendErrorType.offline,
        'Request timed out. Please try again.',
      );
    } on SocketException {
      throw const BackendException(
        BackendErrorType.offline,
        'No internet connection.',
      );
    } on HandshakeException {
      throw const BackendException(
        BackendErrorType.serverError,
        'Could not establish a secure connection.',
      );
    } on HttpException {
      throw const BackendException(
        BackendErrorType.serverError,
        'Connection interrupted. Please try again.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _sendPostWithSafeRedirect({
    required HttpClient client,
    required Uri uri,
    required List<int> bodyBytes,
  }) async {
    final request = await client.postUrl(uri);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.contentLength = bodyBytes.length;
    request.add(bodyBytes);

    final response = await request.close();
    final status = response.statusCode;

    if (status == HttpStatus.movedPermanently ||
        status == HttpStatus.found ||
        status == HttpStatus.seeOther ||
        status == HttpStatus.temporaryRedirect ||
        status == HttpStatus.permanentRedirect) {
      // Drain initial redirect body before following.
      await response.drain<void>();
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (location == null || location.isEmpty) {
        throw const BackendException(
          BackendErrorType.serverError,
          'Server redirect missing destination.',
        );
      }
      final redirectUri = uri.resolve(location);
      if (!isAllowedRedirectUri(redirectUri)) {
        throw const BackendException(
          BackendErrorType.serverError,
          'Blocked unsafe redirect host.',
        );
      }

      final getRequest = await client.getUrl(redirectUri);
      getRequest.followRedirects = false;
      final getResponse = await getRequest.close();
      final text = await getResponse.transform(utf8.decoder).join();
      if (getResponse.statusCode < 200 || getResponse.statusCode >= 300) {
        throw BackendException(
          BackendErrorType.serverError,
          'Server returned status ${getResponse.statusCode}.',
        );
      }
      return text;
    }

    final text = await response.transform(utf8.decoder).join();
    if (status < 200 || status >= 300) {
      throw BackendException(
        BackendErrorType.serverError,
        'Server returned status $status.',
      );
    }
    return text;
  }
}
