import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolinku/src/hello.dart';
import 'package:tolinku/src/http_client.dart';
import 'package:tolinku/tolinku.dart';

/// The start-up check-in (`POST /v1/api/sdk/hello`) and the one line a debug
/// build prints from it, plus the deferred calls now carrying the key so the
/// Appspace ID can be left out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;
  late List<String> lines;

  const okBody = '{"ok":true,"appspace":{"id":"a1","name":"Pantry"},'
      '"key_type":"publishable","warnings":[]}';

  MockClient answering(int status, String body) => MockClient((request) async {
        requests.add(request);
        return http.Response(
          body,
          status,
          headers: {'content-type': 'application/json'},
        );
      });

  Future<void> configure({
    http.Client? client,
    bool debugBuild = false,
    bool sendHello = true,
    String version = '1.0.0+1',
  }) async {
    if (Tolinku.isConfigured) await Tolinku.instance.dispose();
    Tolinku.configure(
      apiKey: 'tolk_pub_test',
      baseUrl: 'https://myapp.tolinku.com',
      httpClient: client ?? answering(200, okBody),
      sendHello: sendHello,
      debugBuild: debugBuild,
      appVersion: () async => version,
      helloLog: lines.add,
    );
    await Tolinku.pendingHello;
  }

  setUp(() {
    requests = [];
    lines = [];
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    if (Tolinku.isConfigured) await Tolinku.instance.dispose();
  });

  group('hello request', () {
    test('posts the sdk name and version with the key', () async {
      await configure();

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), 'https://myapp.tolinku.com/v1/api/sdk/hello');
      expect(request.headers['X-API-Key'], 'tolk_pub_test');
      expect(request.headers['User-Agent'], 'TolinkuFlutterSDK/$tolinkuSdkVersion');
      expect(jsonDecode(request.body), {'sdk': 'flutter', 'version': tolinkuSdkVersion});
    });

    test('release: sent once per app version', () async {
      await configure(version: '1.0.0+1');
      await configure(version: '1.0.0+1');
      expect(requests, hasLength(1));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(tolinkuHelloVersionKey), '1.0.0+1');

      await configure(version: '1.1.0+2');
      expect(requests, hasLength(2));
      await configure(version: '1.1.0+2');
      expect(requests, hasLength(2));
    });

    test('release: a failed check-in is not remembered', () async {
      await configure(client: answering(503, '{"ok":false,"error":"Try later."}'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(tolinkuHelloVersionKey), isFalse);

      await configure();
      expect(requests, hasLength(2));
    });

    test('release: a 200 that is not Tolinku\'s answer is not remembered', () async {
      // A captive portal or proxy page.
      await configure(client: answering(200, '<html>Sign in to Wi-Fi</html>'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(tolinkuHelloVersionKey), isFalse);
    });

    test('release: prints nothing', () async {
      await configure(client: answering(401, '{"ok":false,"error":"Bad key."}'));
      expect(lines, isEmpty);
    });

    test('debug: sent on every configure', () async {
      await configure(debugBuild: true);
      await configure(debugBuild: true);
      await configure(debugBuild: true);
      expect(requests, hasLength(3));
    });

    test('sendHello: false sends nothing', () async {
      await configure(sendHello: false, debugBuild: true);
      await configure(sendHello: false);
      expect(requests, isEmpty);
      expect(lines, isEmpty);
      expect(Tolinku.pendingHello, isNull);
    });

    test('a network failure never throws', () async {
      await configure(
        debugBuild: true,
        client: MockClient((request) async {
          requests.add(request);
          throw http.ClientException('offline');
        }),
      );
      expect(requests, hasLength(1), reason: 'one attempt, no retries');
      expect(Tolinku.isConfigured, isTrue);
      expect(lines, [
        "Tolinku: couldn't reach myapp.tolinku.com. Check the baseUrl in configure.",
      ]);
    });

    test('a non-JSON error answer never throws', () async {
      await configure(debugBuild: true, client: answering(500, '<html>'));
      expect(requests, hasLength(1));
      expect(lines, isEmpty);
    });

    test('an app version that cannot be read never throws', () async {
      if (Tolinku.isConfigured) await Tolinku.instance.dispose();
      Tolinku.configure(
        apiKey: 'tolk_pub_test',
        baseUrl: 'https://myapp.tolinku.com',
        httpClient: answering(200, okBody),
        debugBuild: false,
        appVersion: () async => throw StateError('no plugin'),
      );
      await Tolinku.pendingHello;
      expect(requests, hasLength(1));
    });

    test('debug: logs the ready line', () async {
      await configure(debugBuild: true);
      expect(lines, ['Tolinku ready: Appspace "Pantry" (publishable key)']);
    });

    test('debug: logs the server error on 401', () async {
      await configure(
        debugBuild: true,
        client: answering(401, '{"ok":false,"error":"This API key was revoked."}'),
      );
      expect(lines, ['Tolinku: This API key was revoked.']);
    });
  });

  group('helloStatusLine', () {
    const base = 'https://api.tolinku.com';

    test('success with warnings', () {
      expect(
        helloStatusLine(baseUrl: base, statusCode: 200, body: {
          'ok': true,
          'appspace': {'id': 'a1', 'name': 'Pantry'},
          'key_type': 'secret',
          'warnings': ['Use a publishable key in apps.', 'No iOS app set.'],
        }),
        'Tolinku ready: Appspace "Pantry" (secret key) '
        'Warning: Use a publishable key in apps. No iOS app set.',
      );
    });

    test('503 with an error', () {
      expect(
        helloStatusLine(
          baseUrl: base,
          statusCode: 503,
          body: {'ok': false, 'error': "Tolinku couldn't check the key right now."},
        ),
        "Tolinku: Tolinku couldn't check the key right now.",
      );
    });

    test('network failure names the host', () {
      expect(
        helloStatusLine(baseUrl: base),
        "Tolinku: couldn't reach api.tolinku.com. Check the baseUrl in configure.",
      );
    });
  });

  group('deferred calls carry the key', () {
    TolinkuHttpClient client(int status, String body) => TolinkuHttpClient(
          baseUrl: 'https://myapp.tolinku.com',
          apiKey: 'tolk_pub_test',
          httpClient: answering(status, body),
        );

    const linkJson = '{"deep_link_path":"/p/1","appspace_id":"a1"}';

    test('claim by token sends X-API-Key and no appspace_id', () async {
      await Deferred(client(200, linkJson)).claimByToken(token: 'tok_abc');
      final request = requests.single;
      expect(request.headers['X-API-Key'], 'tolk_pub_test');
      expect(request.url.queryParameters.containsKey('appspace_id'), isFalse);
    });

    test('claim by token still sends appspace_id when given', () async {
      await Deferred(client(200, linkJson)).claim(token: 'tok_abc', appspaceId: 'a1');
      final request = requests.single;
      expect(request.headers['X-API-Key'], 'tolk_pub_test');
      expect(request.url.queryParameters['appspace_id'], 'a1');
    });

    test('claimBySignals sends X-API-Key and no appspace_id', () async {
      await Deferred(client(404, '{}')).claimBySignals(timezone: 'Asia/Seoul');
      final request = requests.single;
      expect(request.headers['X-API-Key'], 'tolk_pub_test');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body.containsKey('appspace_id'), isFalse);
      expect(body['timezone'], 'Asia/Seoul');
    });

    test('claimDeferredLink works without an Appspace ID', () async {
      final link = await Deferred(client(200, linkJson)).claimDeferredLink(
        referrerProvider: () async => null,
        force: true,
      );
      expect(link?.deepLinkPath, '/p/1');
      final request = requests.single;
      expect(request.headers['X-API-Key'], 'tolk_pub_test');
      expect(
        (jsonDecode(request.body) as Map<String, dynamic>).containsKey('appspace_id'),
        isFalse,
      );
    });
  });
}
