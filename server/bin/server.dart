import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:syndicate_core/syndicate_core.dart';

/// Local API server for Case Link.
///
/// It runs the same deterministic core that the Serverpod endpoint wraps, and
/// it serves the built Flutter web app from `app/build/web`, so one local
/// address shows the full front end + back end flow.
///
/// Run from the project root:
///   dart run server/bin/server.dart --port 8080
Future<void> main(List<String> args) async {
  final options = _parseArgs(args);
  final host = options['host'] ?? Platform.environment['HOST'] ?? '127.0.0.1';
  final port = int.tryParse(
        options['port'] ?? Platform.environment['PORT'] ?? '',
      ) ??
      8080;
  final webRoot = _findWebRoot(options['web-root']);

  final service = InvestigationService();

  final server = await HttpServer.bind(host, port);
  // Keep responses small and fast for the local UI.
  server.autoCompress = true;

  stdout.writeln('Case Link API');
  stdout.writeln('  listening on http://$host:$port');
  stdout.writeln('  web app root: ${webRoot ?? '(not built yet)'}');
  stdout.writeln('  routes: GET /api/health, GET /api/state, POST /api/link,');
  stdout.writeln('          POST /api/decisions, POST /api/custody/verify,');
  stdout.writeln('          GET /api/export?network=NET-A, POST /api/reset');

  await for (final request in server) {
    unawaited(_handle(request, service, webRoot));
  }
}

Map<String, String> _parseArgs(List<String> args) {
  final out = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a.startsWith('--')) {
      final eq = a.indexOf('=');
      if (eq > 0) {
        out[a.substring(2, eq)] = a.substring(eq + 1);
      } else if (i + 1 < args.length) {
        out[a.substring(2)] = args[++i];
      } else {
        out[a.substring(2)] = 'true';
      }
    }
  }
  return out;
}

String? _findWebRoot(String? override) {
  final candidates = <String>[
    if (override != null) override,
    Platform.environment['WEB_ROOT'] ?? '',
    'app/build/web',
    '../app/build/web',
    '../../app/build/web',
  ];
  for (final c in candidates) {
    if (c.isEmpty) continue;
    final dir = Directory(c);
    if (dir.existsSync() && File('$c/index.html').existsSync()) {
      return dir.absolute.path;
    }
  }
  return null;
}

Future<void> _handle(
  HttpRequest request,
  InvestigationService service,
  String? webRoot,
) async {
  final response = request.response;
  response.headers.set('Access-Control-Allow-Origin', '*');
  response.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  response.headers.set('Access-Control-Allow-Headers', 'Content-Type');
  response.headers.set('Cache-Control', 'no-store');

  try {
    if (request.method == 'OPTIONS') {
      response.statusCode = HttpStatus.noContent;
      await response.close();
      return;
    }

    final path = request.uri.path;
    if (path.startsWith('/api/')) {
      await _handleApi(request, service);
      return;
    }
    if (request.method != 'GET' && request.method != 'HEAD') {
      await _json(response, HttpStatus.methodNotAllowed, {'error': 'Method not allowed'});
      return;
    }
    await _serveStatic(request, response, webRoot);
  } catch (e) {
    try {
      await _json(response, HttpStatus.internalServerError, {
        'error': 'Unexpected server error',
        'detail': e.toString(),
      });
    } catch (_) {
      // Response already closed.
    }
  }
}

Future<void> _handleApi(
  HttpRequest request,
  InvestigationService service,
) async {
  final response = request.response;
  final path = request.uri.path;
  final method = request.method;

  if (path == '/api/health' && method == 'GET') {
    await _json(response, HttpStatus.ok, {
      'ok': true,
      'service': 'case-link',
      'runtime': Platform.version,
      'dataset': service.dataset.toJson(),
    });
    return;
  }

  if (path == '/api/state' && method == 'GET') {
    await _json(response, HttpStatus.ok, service.snapshot());
    return;
  }

  if (path == '/api/link' && method == 'POST') {
    await _drain(request);
    await _json(response, HttpStatus.ok, service.runLink());
    return;
  }

  if (path == '/api/reset' && method == 'POST') {
    await _drain(request);
    await _json(response, HttpStatus.ok, service.reset());
    return;
  }

  if (path == '/api/custody/verify' && method == 'POST') {
    await _drain(request);
    await _json(response, HttpStatus.ok, service.verifyCustody());
    return;
  }

  if (path == '/api/decisions' && method == 'POST') {
    Map<String, dynamic> body;
    try {
      body = await _readJson(request);
    } on FormatException {
      await _json(response, HttpStatus.badRequest, {'error': 'Invalid JSON body.'});
      return;
    }
    final claimId = (body['claimId'] ?? '').toString();
    final status = (body['status'] ?? '').toString();
    final approver = (body['approver'] ?? '').toString();
    try {
      final snapshot = service.decideClaim(
        claimId: claimId,
        status: status,
        approver: approver,
      );
      await _json(response, HttpStatus.ok, snapshot);
    } on ArgumentError catch (e) {
      await _json(response, HttpStatus.badRequest, {'error': e.message});
    }
    return;
  }

  if (path == '/api/export' && method == 'GET') {
    final network = request.uri.queryParameters['network'] ?? '';
    final by = request.uri.queryParameters['by'] ?? '';
    try {
      final export = service.exportCase(network, exportedBy: by);
      await _json(response, HttpStatus.ok, export);
    } on ArgumentError catch (e) {
      await _json(response, HttpStatus.badRequest, {'error': e.message});
    } on StateError catch (e) {
      await _json(response, HttpStatus.badRequest, {'error': e.message});
    }
    return;
  }

  await _json(response, HttpStatus.notFound, {'error': 'Unknown API route $path'});
}

Future<void> _drain(HttpRequest request) async {
  try {
    await request.drain<void>();
  } catch (_) {
    // Ignore a broken body.
  }
}

Future<Map<String, dynamic>> _readJson(HttpRequest request) async {
  final content = await utf8.decoder.bind(request).join();
  if (content.trim().isEmpty) return {};
  final decoded = jsonDecode(content);
  if (decoded is Map<String, dynamic>) return decoded;
  if (decoded is Map) return decoded.cast<String, dynamic>();
  return {};
}

Future<void> _json(
  HttpResponse response,
  int status,
  Object body,
) async {
  response.statusCode = status;
  response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
  response.write(jsonEncode(body));
  await response.close();
}

final Map<String, ContentType> _contentTypes = {
  'html': ContentType('text', 'html', charset: 'utf-8'),
  'js': ContentType('text', 'javascript', charset: 'utf-8'),
  'mjs': ContentType('text', 'javascript', charset: 'utf-8'),
  'css': ContentType('text', 'css', charset: 'utf-8'),
  'json': ContentType('application', 'json', charset: 'utf-8'),
  'wasm': ContentType('application', 'wasm'),
  'png': ContentType('image', 'png'),
  'jpg': ContentType('image', 'jpeg'),
  'jpeg': ContentType('image', 'jpeg'),
  'svg': ContentType('image', 'svg+xml'),
  'ico': ContentType('image', 'x-icon'),
  'ttf': ContentType('font', 'ttf'),
  'otf': ContentType('font', 'otf'),
  'woff': ContentType('font', 'woff'),
  'woff2': ContentType('font', 'woff2'),
  'txt': ContentType('text', 'plain', charset: 'utf-8'),
  'map': ContentType('application', 'json'),
};

Future<void> _serveStatic(
  HttpRequest request,
  HttpResponse response,
  String? webRoot,
) async {
  if (webRoot == null) {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType('text', 'plain', charset: 'utf-8');
    response.write(
      'Case Link API is running.\n'
      'The Flutter web app is not built yet. Run: cd app && flutter build web\n'
      'Then reload this page. API: /api/state\n',
    );
    await response.close();
    return;
  }

  var rel = Uri.decodeComponent(request.uri.path);
  if (rel == '/' || rel.isEmpty) rel = '/index.html';
  if (rel.contains('..')) {
    response.statusCode = HttpStatus.forbidden;
    await response.close();
    return;
  }

  final segments = rel.split('/').where((s) => s.isNotEmpty).toList();
  final file = File([webRoot, ...segments].join(Platform.pathSeparator));

  File target = file;
  if (!target.existsSync()) {
    // Single page app fallback for unknown non-asset paths.
    final isAsset = rel.startsWith('/assets/') ||
        rel.endsWith('.js') ||
        rel.endsWith('.json') ||
        rel.endsWith('.wasm') ||
        rel.endsWith('.png') ||
        rel.endsWith('.ico') ||
        rel.endsWith('.ttf');
    if (isAsset) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    target = File('$webRoot${Platform.pathSeparator}index.html');
  }

  final ext = target.path.split('.').last.toLowerCase();
  response.headers.contentType = _contentTypes[ext] ?? ContentType.binary;
  response.headers.set('Cache-Control',
      ext == 'html' ? 'no-store' : 'public, max-age=300');
  response.statusCode = HttpStatus.ok;
  if (request.method == 'HEAD') {
    await response.close();
    return;
  }
  await response.addStream(target.openRead());
  await response.close();
}
