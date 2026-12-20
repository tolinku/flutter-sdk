import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolinku/src/http_client.dart';
import 'package:tolinku/tolinku.dart';

/// Tolinku Stamp in Flutter: the code is found only in our own links, the
/// claim is made with the key and remembered only on a match, and the
/// clipboard is cleared by its change count, never by reading it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Map<String, dynamic>> sentBodies;
  late List<http.Request> sent;
  late List<MethodCall> nativeCalls;
  const okBody = '{"deep_link_path":"/recipe/8812","appspace_id":"as_1"}';
  const pasted = 'https://go.pantry.app/recipe/8812?tolk_s=clicktoken123456';

  TolinkuHttpClient clientReturning(int status, String body) {
    return TolinkuHttpClient(
      baseUrl: 'https://api.tolinku.com',
      apiKey: 'tolk_pub_test',
      httpClient: MockClient((request) async {
        sent.add(request);
        if (request.body.isNotEmpty) {
          sentBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response(body, status, headers: {'content-type': 'application/json'});
      }),
    );
  }

  setUp(() {
    sentBodies = [];
    sent = [];
    nativeCalls = [];
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.tolinku/device_signals'),
      (call) async {
        nativeCalls.add(call);
        switch (call.method) {
          case 'stampLikelyAvailable':
            return true;
          case 'stampChangeCount':
            return 7;
          case 'stampClearIfUnchanged':
            return true;
        }
        return null;
      },
    );
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  group('Stamp.codeIn', () {
    test('finds the code in a copied page or banner link', () {
      expect(Stamp.codeIn(pasted), 'clicktoken123456');
      expect(Stamp.codeIn('  https://go.pantry.app/install?a=1&tolk_s=bannercodebannercode22\n'), 'bannercodebannercode22');
    });

    test('refuses anything that is not one of our links', () {
      expect(Stamp.codeIn('clicktoken123456'), isNull);
      expect(Stamp.codeIn('https://example.com/page'), isNull);
      expect(Stamp.codeIn('https://go.pantry.app/r?tolk_s=short'), isNull);
      expect(Stamp.codeIn('javascript:alert(1)//?tolk_s=clicktoken123456'), isNull);
      expect(Stamp.codeIn('Remember to buy milk'), isNull);
      expect(Stamp.codeIn('https://go.pantry.app/r?tolk_s=%E0%A4%A'), isNull);
    });
  });

  group('claiming', () {
    test('posts the code with the key, no Appspace ID needed, and remembers a match', () async {
      final deferred = Deferred(clientReturning(200, okBody));
      final link = await deferred.stamp.claim(pasted);
      expect(link?.deepLinkPath, '/recipe/8812');
      expect(sent.single.url.path, '/v1/api/deferred/claim-by-stamp');
      expect(sent.single.headers['X-API-Key'], 'tolk_pub_test');
      expect(sentBodies.single, {'code': 'clicktoken123456', 'platform': 'ios'});
      // Matched, so the signal claim doesn't ask again.
      expect(await deferred.claimDeferredLink(), isNull);
      expect(sent, hasLength(1));
    });

    test('sends a given Appspace ID, and leaves a blank one out', () async {
      final deferred = Deferred(clientReturning(200, okBody));
      await deferred.stamp.claimCode('clicktoken123456', appspaceId: 'as_1');
      await deferred.stamp.claimCode('clicktoken123456', appspaceId: '  ');
      expect(sentBodies[0]['appspace_id'], 'as_1');
      expect(sentBodies[1].containsKey('appspace_id'), isFalse);
    });

    test('a miss (404) is null and not remembered', () async {
      final deferred = Deferred(clientReturning(404, '{"error":"No matching deferred link found"}'));
      expect(await deferred.stamp.claimCode('clicktoken123456'), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('tolinku_deferred_claimed'), isFalse);
    });

    test('a 403 throws and is not remembered', () async {
      final deferred = Deferred(clientReturning(403, '{"error":"Forbidden"}'));
      await expectLater(deferred.stamp.claimCode('clicktoken123456'), throwsA(isA<TolinkuException>()));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('tolinku_deferred_claimed'), isFalse);
    });

    test('a paste with no code of ours sends nothing', () async {
      final deferred = Deferred(clientReturning(200, okBody));
      expect(await deferred.stamp.claim('Remember to buy milk'), isNull);
      expect(sent, isEmpty);
    });
  });

  group('the clipboard', () {
    test('is cleared by its change count taken before the claim, never read', () async {
      final deferred = Deferred(clientReturning(200, okBody));
      await deferred.stamp.claim(pasted);
      expect(nativeCalls.map((c) => c.method), ['stampChangeCount', 'stampClearIfUnchanged']);
      expect(nativeCalls.last.arguments, 7);
    });

    test('is left alone when asked to', () async {
      final deferred = Deferred(clientReturning(200, okBody));
      await deferred.stamp.claim(pasted, clearClipboard: false);
      expect(nativeCalls, isEmpty);
    });
  });

  group('isLikelyAvailable', () {
    test('asks the plugin on iOS', () async {
      final deferred = Deferred(clientReturning(200, okBody));
      expect(await deferred.stamp.isLikelyAvailable(), isTrue);
    });

    test('is false once a deferred claim was made', () async {
      SharedPreferences.setMockInitialValues({'tolinku_deferred_claimed': '2026-12-20'});
      final deferred = Deferred(clientReturning(200, okBody));
      expect(await deferred.stamp.isLikelyAvailable(), isFalse);
      expect(nativeCalls, isEmpty);
    });

    test('is false on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final deferred = Deferred(clientReturning(200, okBody));
      expect(await deferred.stamp.isLikelyAvailable(), isFalse);
    });
  });

  testWidgets('the button renders nothing off iOS', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: TolinkuStampButton(onResult: (_) {}),
    ));
    expect(find.byType(UiKitView), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
