import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'http_client.dart';

/// Where the app version the last successful check-in was sent for is kept.
const String tolinkuHelloVersionKey = 'tolinku_hello_app_version';

/// How long the check-in waits for an answer before giving up.
const Duration tolinkuHelloTimeout = Duration(seconds: 10);

/// Stored when the host app's version cannot be read (an app whose plugin
/// registration predates `getAppVersion`, or the web). The check-in is then
/// sent once per install.
const String _unknownAppVersion = 'unknown';

const MethodChannel _channel = MethodChannel('com.tolinku/device_signals');

/// The host app's version (name and build), read by this package's own
/// plugin, or `null` when it cannot be read. Never throws.
Future<String?> readAppVersion() async {
  if (kIsWeb) return null;
  try {
    final version = await _channel.invokeMethod<String>('getAppVersion');
    if (version == null || version.trim().isEmpty) return null;
    return version;
  } catch (_) {
    return null;
  }
}

/// Builds the one status line a debug build prints after the check-in.
///
/// [statusCode] is null when the server could not be reached. Returns null
/// when there is nothing worth saying (an answer that is neither a success
/// nor an error the server explained).
@visibleForTesting
String? helloStatusLine({
  required String baseUrl,
  int? statusCode,
  Map<String, dynamic>? body,
}) {
  if (statusCode == null) {
    final host = Uri.tryParse(baseUrl)?.host;
    return "Tolinku: couldn't reach ${host == null || host.isEmpty ? baseUrl : host}. "
        'Check the baseUrl in configure.';
  }
  if (statusCode >= 200 && statusCode < 300 && body?['ok'] == true) {
    final appspace = body?['appspace'];
    final name = appspace is Map ? appspace['name'] : null;
    final keyType = body?['key_type'];
    var line = 'Tolinku ready: Appspace "${name ?? ''}" (${keyType ?? 'publishable'} key)';
    final warnings = body?['warnings'];
    if (warnings is List && warnings.isNotEmpty) {
      line += ' Warning: ${warnings.map((w) => '$w').join(' ')}';
    }
    return line;
  }
  final error = body?['error'];
  if (error is String && error.trim().isNotEmpty) {
    return 'Tolinku: $error';
  }
  return null;
}

/// Sends the SDK check-in, `POST /v1/api/sdk/hello`, at most once per call.
///
/// In a release build ([debugBuild] false) it is skipped when the app version
/// it was last sent for (successfully) is the current one, so it goes out once
/// per install and once per app update. In a debug build it is sent every
/// time and its result is printed as one line through [log].
///
/// Never throws, never retries, and gives up after [tolinkuHelloTimeout].
Future<void> sendTolinkuHello(
  TolinkuHttpClient client, {
  required bool debugBuild,
  Future<String?> Function() appVersion = readAppVersion,
  void Function(String line)? log,
}) async {
  try {
    // configure is often called before runApp, when the Flutter binding (and so
    // the platform channel) doesn't exist yet. One turn of the event loop lets
    // runApp set it up, so the real app version is read, not 'unknown'.
    await Future<void>.delayed(Duration.zero);
    final version = await _safe(appVersion) ?? _unknownAppVersion;

    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      prefs = null;
    }

    if (!debugBuild && prefs?.getString(tolinkuHelloVersionKey) == version) {
      return;
    }

    int? status;
    Map<String, dynamic>? body;
    try {
      final response = await client.postOnce(
        '/v1/api/sdk/hello',
        body: {'sdk': 'flutter', 'version': tolinkuSdkVersion},
        authenticated: true,
        timeout: tolinkuHelloTimeout,
      );
      status = response.statusCode;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {
        body = null;
      }
    } catch (_) {
      // Network failure, time limit, or the SDK was disposed meanwhile.
      if (client.isDisposed) return;
      status = null;
    }

    // Only Tolinku's own success answer is remembered, so a captive portal or
    // proxy that answers 200 doesn't stop the next launch from checking in.
    if (status != null && status >= 200 && status < 300 && body?['ok'] == true) {
      try {
        await prefs?.setString(tolinkuHelloVersionKey, version);
      } catch (_) {
        // Sent again next launch, which is harmless.
      }
    }

    if (debugBuild) {
      final line = helloStatusLine(
        baseUrl: client.baseUrl,
        statusCode: status,
        body: body,
      );
      if (line != null) (log ?? _print)(line);
    }
  } catch (_) {
    // A check-in is never worth an error in the host app.
  }
}

Future<String?> _safe(Future<String?> Function() read) async {
  try {
    return await read();
  } catch (_) {
    return null;
  }
}

void _print(String line) {
  // ignore: avoid_print
  print(line);
}
