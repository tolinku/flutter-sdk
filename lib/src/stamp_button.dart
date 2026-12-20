import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'models.dart';
import 'tolinku_client.dart';

/// What a tap on [TolinkuStampButton] came to.
class TolinkuStampResult {
  /// The claimed link, or nothing to claim.
  const TolinkuStampResult.link(this.link) : error = null;

  /// The claim failed.
  const TolinkuStampResult.failed(Object this.error) : link = null;

  /// The link the person's paste named. Null: nothing to claim, so fall back
  /// to `claimDeferredLink()`.
  final DeferredLink? link;

  /// Set when the claim failed. Fall back to `claimDeferredLink()` too.
  final Object? error;
}

/// Apple's Paste button, wired to Tolinku Stamp (iOS 16 and later).
///
/// Show it in onboarding when `Tolinku.instance.deferred.stamp.isLikelyAvailable()`
/// is true, with your own words around it ("Continue where you left off").
/// Apple draws the button and sets its label. Tapping it never shows the
/// "Allow Paste?" alert, and claims the install exactly by the code the person
/// copied on a Tolinku page. Renders nothing on Android, the web and desktop.
class TolinkuStampButton extends StatefulWidget {
  /// Creates the button. [onResult] is called once per tap.
  const TolinkuStampButton({
    super.key,
    required this.onResult,
    this.appspaceId,
    this.width = 140,
    this.height = 44,
  });

  /// Called once per tap with the outcome.
  final void Function(TolinkuStampResult result) onResult;

  /// Optional: the publishable key already says which Appspace this is.
  final String? appspaceId;

  /// The button's size. Apple draws it inside; 140 by 44 fits the label.
  final double width;

  /// The button's size. Apple draws it inside; 140 by 44 fits the label.
  final double height;

  @override
  State<TolinkuStampButton> createState() => _TolinkuStampButtonState();
}

class _TolinkuStampButtonState extends State<TolinkuStampButton> {
  MethodChannel? _channel;
  bool _busy = false;

  void _created(int id) {
    _channel = MethodChannel('com.tolinku/stamp_button_$id')
      ..setMethodCallHandler(_onCall);
  }

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method != 'paste' || _busy) return null;
    _busy = true;
    try {
      final text = call.arguments is String ? call.arguments as String : null;
      if (text == null || text.isEmpty) {
        if (mounted) widget.onResult(const TolinkuStampResult.link(null));
        return null;
      }
      final link = await Tolinku.instance.deferred.stamp.claim(
        text,
        appspaceId: widget.appspaceId,
      );
      if (mounted) widget.onResult(TolinkuStampResult.link(link));
    } catch (e) {
      if (mounted) widget.onResult(TolinkuStampResult.failed(e));
    } finally {
      _busy = false;
    }
    return null;
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: UiKitView(
        viewType: 'com.tolinku/stamp_button',
        onPlatformViewCreated: _created,
        creationParamsCodec: const StandardMessageCodec(),
      ),
    );
  }
}
