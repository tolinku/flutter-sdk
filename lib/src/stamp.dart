part of 'deferred.dart';

/// Tolinku Stamp: exact deferred deep linking on iPhone (iOS 16 and later).
///
/// When someone taps a store button on a Tolinku page with Stamp on, that tap
/// copies a link with a one-time code (`tolk_s`). After the install, the app
/// shows Apple's Paste button ([TolinkuStampButton]); one tap on it claims the
/// install exactly by the code, with no "Allow Paste?" alert, because the person
/// chose to paste. Exact when the person taps through, best guess otherwise: a
/// miss is not remembered, so [Deferred.claimDeferredLink] can still match by
/// device signals.
///
/// Nothing here reads the clipboard on its own. [isLikelyAvailable] only asks
/// iOS whether it holds something like a link, which doesn't notify the person.
class Stamp {
  Stamp._(this._deferred);

  final Deferred _deferred;

  /// Answered by the iOS plugin, on the channel it already registers.
  static const MethodChannel _channel = MethodChannel('com.tolinku/device_signals');

  /// A click's referrer token (16 characters) or a smart banner's code (22).
  static final RegExp _code = RegExp(r'^(?:[A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{22})$');

  static bool get _onIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// The Stamp code in a pasted value, or null when it isn't one of our links.
  /// Only http(s) links of a sane length, with a well-formed code.
  static String? codeIn(String pasted) {
    final text = pasted.trim();
    if (text.isEmpty || text.length > 2048) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
    final String? code;
    try {
      code = uri.queryParameters['tolk_s'];
    } catch (_) {
      return null;
    }
    return code != null && _code.hasMatch(code) ? code : null;
  }

  /// Whether to show the Paste button: iOS 16 or later, no deferred claim made
  /// yet, and the clipboard holds something like a link. Never reads it, and
  /// false everywhere but iOS.
  Future<bool> isLikelyAvailable() async {
    if (!_onIOS) return false;
    try {
      if (await _deferred._alreadyAttempted()) return false;
      return await _channel.invokeMethod<bool>('stampLikelyAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Claims the deferred link a [pasted] value names.
  ///
  /// Null when the paste holds no code of ours, or the code was already used
  /// or expired (not remembered, so the signal claim can still run). A match is
  /// remembered like any deferred claim. [appspaceId] is optional: the key
  /// already says which Appspace this is. With [clearClipboard], our link is
  /// removed afterwards if nothing else was copied meanwhile, judged by the
  /// clipboard's change count, never by reading it.
  Future<DeferredLink?> claim(
    String pasted, {
    String? appspaceId,
    bool clearClipboard = true,
  }) async {
    final code = codeIn(pasted);
    if (code == null) return null;
    int? before;
    if (clearClipboard && _onIOS) {
      try {
        before = await _channel.invokeMethod<int>('stampChangeCount');
      } catch (_) {
        before = null;
      }
    }
    final link = await claimCode(code, appspaceId: appspaceId);
    if (before != null) {
      try {
        await _channel.invokeMethod<bool>('stampClearIfUnchanged', before);
      } catch (_) {
        // Leaving it there is harmless: a used code claims nothing.
      }
    }
    return link;
  }

  /// Claims by a Stamp [code] already taken out of a paste.
  Future<DeferredLink?> claimCode(String code, {String? appspaceId}) async {
    if (!_code.hasMatch(code)) return null;
    try {
      final data = await _deferred._httpClient.post(
        '/v1/api/deferred/claim-by-stamp',
        body: {
          'code': code,
          'platform': 'ios',
          'appspace_id': ?Deferred._idOrNull(appspaceId),
        },
      );
      await _deferred._rememberAttempt();
      return DeferredLink.fromJson(data);
    } on TolinkuException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }
}
