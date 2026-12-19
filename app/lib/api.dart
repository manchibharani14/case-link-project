import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:syndicate_core/syndicate_core.dart';

class BackendRejected implements Exception {
  final String message;
  BackendRejected(this.message);
  @override
  String toString() => message;
}

/// Talks to the Dart backend. If the backend is not reachable, the same
/// deterministic core rules run inside the app (offline mode) so the demo
/// still works.
class SyndicateApi {
  SyndicateApi({String? baseUrl}) : baseUrl = baseUrl ?? _defaultBase();

  final String baseUrl;
  final InvestigationService _local = InvestigationService();
  String transport = 'offline'; // 'backend' | 'offline'

  static String _defaultBase() {
    const fromEnv = String.fromEnvironment('API_BASE');
    if (fromEnv.isNotEmpty) return fromEnv;
    if (kIsWeb) {
      final uri = Uri.base;
      if (uri.host == '127.0.0.1' || uri.host == 'localhost') {
        if (uri.port == 8080) return uri.origin;
        return 'http://127.0.0.1:8080';
      }
      return uri.origin;
    }
    return 'http://127.0.0.1:8080';
  }

  Future<Map<String, dynamic>> _http(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    http.Response response;
    if (method == 'GET') {
      response = await http.get(uri).timeout(const Duration(seconds: 8));
    } else {
      response = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body ?? const <String, dynamic>{}),
          )
          .timeout(const Duration(seconds: 20));
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw Exception('Server returned an unreadable response');
    }
    if (response.statusCode >= 400) {
      final msg = decoded is Map ? (decoded['error'] ?? 'Server error') : 'Server error';
      throw BackendRejected(msg.toString());
    }
    if (decoded is! Map) {
      throw Exception('Unexpected response shape');
    }
    transport = 'backend';
    return decoded.cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> loadState() async {
    try {
      return await _http('GET', '/api/state');
    } catch (_) {
      transport = 'offline';
      return _local.snapshot();
    }
  }

  Future<Map<String, dynamic>> link() async {
    try {
      return await _http('POST', '/api/link');
    } catch (_) {
      transport = 'offline';
      return _local.runLink();
    }
  }

  Future<Map<String, dynamic>> reset() async {
    try {
      return await _http('POST', '/api/reset');
    } catch (_) {
      transport = 'offline';
      return _local.reset();
    }
  }

  Future<Map<String, dynamic>> verifyCustody() async {
    try {
      return await _http('POST', '/api/custody/verify');
    } catch (_) {
      transport = 'offline';
      return _local.verifyCustody();
    }
  }

  Future<Map<String, dynamic>> decide({
    required String claimId,
    required String status,
    required String approver,
  }) async {
    if (transport == 'backend') {
      try {
        return await _http('POST', '/api/decisions', body: {
          'claimId': claimId,
          'status': status,
          'approver': approver,
        });
      } on BackendRejected catch (e) {
        throw Exception(e.message);
      } catch (_) {
        transport = 'offline';
      }
    }
    return _local.decideClaim(claimId: claimId, status: status, approver: approver);
  }

  Future<Map<String, dynamic>> exportCase(String networkId, String by) async {
    if (transport == 'backend') {
      try {
        final query = Uri(queryParameters: {
          'network': networkId,
          if (by.isNotEmpty) 'by': by,
        }).query;
        return await _http('GET', '/api/export?$query');
      } on BackendRejected catch (e) {
        throw Exception(e.message);
      } catch (_) {
        transport = 'offline';
      }
    }
    return _local.exportCase(networkId, exportedBy: by);
  }
}
