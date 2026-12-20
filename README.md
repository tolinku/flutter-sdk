<p align="center">
  <a href="https://tolinku.com">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://tolinku.com/wp-content/themes/tolinku/assets/images/logo/tolinku-white.svg">
      <img src="https://tolinku.com/wp-content/themes/tolinku/assets/images/logo/tolinku-black.svg" alt="Tolinku" height="44">
    </picture>
  </a>
</p>

# tolinku

[![pub package](https://img.shields.io/pub/v/tolinku.svg)](https://pub.dev/packages/tolinku)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

The official [Tolinku](https://tolinku.com) SDK for Flutter. Add deep linking, analytics, referral tracking, deferred deep links, and in-app messages to your Flutter app.

## What is Tolinku?

[Tolinku](https://tolinku.com) is a deep linking platform for mobile and web apps. It handles Universal Links (iOS), App Links (Android), deferred deep linking, referral programs, analytics, and smart banners. Tolinku provides a complete toolkit for user acquisition, attribution, and engagement across platforms.

Get your API key at [tolinku.com](https://tolinku.com) and check out the [documentation](https://tolinku.com/docs) to get started.

## Installation

```bash
flutter pub add tolinku
```

**Requirements:** Dart SDK >=3.11.0, Flutter >=3.41.0

## Quick Start

```dart
import 'package:tolinku/tolinku.dart';

// Configure the SDK (typically in main(), before runApp)
WidgetsFlutterBinding.ensureInitialized();
Tolinku.configure(apiKey: 'tolk_pub_your_api_key');

// Identify a user
Tolinku.instance.setUserId('user_123');

// Track a custom event
await Tolinku.instance.track('purchase', properties: {'plan': 'growth'});
```

The publishable key is all the SDK needs: deferred deep links work out your
Appspace from it, so there is no Appspace ID to copy.

In debug builds the SDK logs one line saying whether the key works, for example
`Tolinku ready: Appspace "Pantry" (publishable key)`, or the reason it doesn't
(`Tolinku: <what's wrong with the key>`). It comes from a small check-in sent
in the background when you call `configure`. Release builds send it once per
install and once per app update, and log nothing. To turn it off, pass
`sendHello: false` to `configure`.

## Set it up with your AI tool

Tolinku has an MCP server, so Claude, ChatGPT, Cursor or VS Code can add this SDK to your app for you, with your Appspace's values filled in, and then check the setup end to end.

1. Add `https://app.tolinku.com/mcp` to your AI tool and sign in to Tolinku. In Claude Code:

   ```bash
   claude mcp add --transport http tolinku https://app.tolinku.com/mcp
   ```

2. Ask it to "add the Tolinku SDK to this project", or use the `add_sdk` prompt (`/mcp__tolinku__add_sdk` in Claude Code) with `platform: flutter`.

It can also debug a link that opens the browser instead of the app, create routes, and read your analytics. Changes are previewed before anything is saved. See [Connect your AI tool](https://tolinku.com/docs/ai-tools/connect/) for every client.

## Features

### Analytics

Track custom events with automatic batching. Events are queued and sent in batches of 10, or every 5 seconds. For reliable delivery, call `flush()` when your app moves to the background using `WidgetsBindingObserver`.

```dart
await Tolinku.instance.track('signup_completed', properties: {
  'source': 'landing_page',
  'trial': true,
});

// Flush queued events immediately
await Tolinku.instance.flush();
```

**Background flush with WidgetsBindingObserver:**

```dart
class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      Tolinku.instance.flush();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
```

### Referrals

Create and manage referral programs with leaderboards and reward tracking.

```dart
final referrals = Tolinku.instance.referrals;

// Create a referral
final result = await referrals.create(userId: 'user_123', userName: 'Alice');
final code = result.referralCode;

// Look up a referral
final details = await referrals.get(code);

// Complete a referral
final completion = await referrals.complete(
  code: code,
  referredUserId: 'user_456',
  referredUserName: 'Bob',
);

// Update milestone
final milestone = await referrals.milestone(
  code: code,
  milestone: 'first_purchase',
);

// Claim reward
final reward = await referrals.claimReward(code: code);

// Fetch leaderboard
final entries = await referrals.leaderboard(limit: 10);
```

### Ecommerce

Track purchases, cart activity, and product events with built-in revenue analytics. Available on paid plans.

```dart
Tolinku.instance.setUserId('user_123');

// Track a product view
await Tolinku.instance.ecommerce.viewItem(
  items: [TolinkuItem(itemId: 'sku_1', itemName: 'T-Shirt', price: 24.99)],
);

// Track a purchase
await Tolinku.instance.ecommerce.purchase(
  transactionId: 'order_456',
  revenue: 49.99,
  currency: 'USD',
  items: [TolinkuItem(itemId: 'sku_1', itemName: 'T-Shirt', price: 24.99, quantity: 2)],
);

// Flush ecommerce events
await Tolinku.instance.ecommerce.flush();
```

The SDK supports 13 event types covering the full shopping journey. Cart IDs are managed automatically via `SharedPreferences` and cleared after purchase. Add `Tolinku.instance.ecommerce.flush()` to your `WidgetsBindingObserver` for background flushing.

### Deferred Deep Links

Recover deep link context for users who installed your app after clicking a link. Deferred deep linking lets you route users to specific content even when the app was not installed at the time of the click.

```dart
final deferred = Tolinku.instance.deferred;

// The usual call: referrer first, device signals as the fallback.
// No Appspace ID needed: the API key from configure names your Appspace.
final link = await deferred.claimDeferredLink();
if (link != null) {
  print(link.deepLinkPath); // e.g. "/merchant/xyz"
}

// Or go straight to one mechanism.
final byToken = await deferred.claimByToken(token: 'abc123');
final bySignals = await deferred.claimBySignals();
```

The signals are read from the device, so nothing needs passing. Pass one only
when you hold a better value than the SDK can obtain, and pass it in the form
matching compares against: an IANA timezone (`Asia/Seoul`, never `KST`) and a
version starting with a digit (`17.1`, not `Version 17.1 (Build 21B74)`). A
signal that is absent is skipped, while one that is present and disagrees counts
against the match, so a value in the wrong shape is worse than none.

On Android the Play Install Referrer is the deterministic mechanism: a Tolinku
link attaches a token to the store URL, Play keeps it through the install, and
this SDK reads it back on first launch. It names the exact click, survives for
days, and does not depend on the network the device was on. Device signals are
the fallback, and the only option on iOS, where no equivalent exists.

There are two supported ways to claim, and neither is going away. They differ
only in how much the SDK does for you, not in how well they match.

**`claimDeferredLink()`** tries the referrer, falls back to signals, reads the
device signals it can, and remembers that it asked:

```dart
// Referrer first, device signals as the fallback.
final link = await tolinku.deferred.claimDeferredLink();
if (link != null) routeTo(link.deepLinkPath);
```

**`claimBySignals()`** goes straight to signal matching, leaving the mechanism
and the claim-once bookkeeping to you:

```dart
final link = await tolinku.deferred.claimBySignals();
```

Both collect the device signals themselves, so neither needs any arguments.
Both also accept the signals as parameters, and anything you pass is
used ahead of what is collected:

```dart
final link = await tolinku.deferred.claimBySignals(
  timezone: 'Asia/Seoul',   // used instead of the collected value
);
```

Choosing between them costs you nothing in control.

It collects all four signals matching actually compares, so on iOS you can call
it with no arguments and still get a full match:

| Signal | Read from |
|---|---|
| `language`, `screenWidth`, `screenHeight`, `devicePixelRatio` | Dart |
| `timezone` | the bundled Android and iOS plugins |

Timezone is read natively because Dart cannot express it in the form matching
compares against: matching wants an IANA identifier such as `Asia/Seoul`, which
is what the browser records at click time, and `DateTime.now().timeZoneName`
gives only `KST`. Sending the abbreviation would be worse than sending nothing,
since an absent signal is skipped while a present one that disagrees counts as a
failed comparison. `osVersion` is read the same way and sent for completeness,
though the click side does not currently record it.

If you have better values from elsewhere, pass them and they win.

Call it once on first launch. Calling again is safe, but a claim is consumed the
first time it succeeds, so a second call returns nothing.

`appspaceId` is optional on every claim. The claim carries your publishable key
and Tolinku takes the Appspace from it. Code that already passes it keeps
working; if you pass it, it must be the key's own Appspace ID (not your
subdomain or slug), or the claim is refused.

The SDK reads the signals itself: language, screen size and pixel ratio from Dart, and the
timezone from its own Android and iOS plugins, because Dart cannot express that one in the
form matching compares against. Matching needs at least two signals to agree, so anything
you can add on top of what is collected only helps.

#### Tolinku Stamp: exact matching on iPhone (iOS 16 and later)

Signal matching is a best guess. With Stamp switched on for your Appspace
(Standard and up, and the trial), a tap on a store button on a Tolinku page also
copies a link with a one-time code. After the install, show Apple's Paste
button: one tap claims the install exactly, and iOS shows no "Allow Paste?" alert
because the person chose to paste. Exact when the person taps through, best
guess otherwise.

```dart
class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  bool _showPaste = false;

  @override
  void initState() {
    super.initState();
    Tolinku.instance.deferred.stamp.isLikelyAvailable().then((yes) {
      if (!mounted) return;
      setState(() => _showPaste = yes);
      if (!yes) _fallBack();
    });
  }

  Future<void> _fallBack() async {
    final link = await Tolinku.instance.deferred.claimDeferredLink();
    if (link != null) navigateTo(link.deepLinkPath);
  }

  @override
  Widget build(BuildContext context) {
    if (!_showPaste) return const SizedBox.shrink();
    return Column(children: [
      const Text('Continue where you left off'),
      TolinkuStampButton(onResult: (r) {
        final link = r.link;
        if (link != null) navigateTo(link.deepLinkPath); else _fallBack();
      }),
      TextButton(onPressed: _fallBack, child: const Text('Skip')),
    ]);
  }
}
```

`isLikelyAvailable()` only asks iOS whether the clipboard holds something like a
link, which doesn't notify the person; nothing reads the clipboard until they tap
Paste, and the SDK then removes its own link. A match is remembered like any
deferred claim; a miss isn't, so `claimDeferredLink()` can still match by
signals. The button renders nothing on Android, the web and desktop. Apps with
their own paste handling can call `Tolinku.instance.deferred.stamp.claim(pastedText)`.

### Deep Link Parsing

Parse incoming deep links with a utility method (no SDK configuration required).

```dart
final result = Tolinku.parseDeepLink('https://example.com/merchant/xyz?ref=abc');
print(result.path);        // "/merchant/xyz"
print(result.queryParams); // {"ref": "abc"}
```

### In-App Messages

Display server-configured messages as full-screen dialogs using `TolinkuMessagePresenter`. Create and manage messages from the Tolinku dashboard without shipping app updates.

```dart
// Show the highest-priority message matching a trigger
await Tolinku.instance.messages.show(
  context,
  trigger: 'milestone',
  onAction: handleMessageAction,
  onDismiss: () => debugPrint('Message dismissed'),
);

// Only messages for one event or milestone (plus those that name none)
await Tolinku.instance.messages.show(
  context,
  trigger: 'event',
  triggerValue: 'purchase',
  onAction: handleMessageAction,
);
```

**`onAction` is where a message button leads, so a message without one has
buttons that do nothing.** This package opens no URLs itself, because the most
valuable button in an in-app message is usually a link into your own app, and
only your app knows how to route one. Handle both kinds:

```dart
void handleMessageAction(String action) {
  final uri = Uri.parse(action);

  // Your own scheme, or your own domain: route it in the app.
  if (uri.scheme == 'myapp' || uri.host == 'links.myapp.com') {
    navigatorKey.currentState?.pushNamed(uri.path);
    return;
  }

  // Anything else is a web link. url_launcher is the usual choice; it is not
  // a dependency of this package, so add it yourself if you want it.
  launchUrl(uri, mode: LaunchMode.externalApplication);
}
```

Actions can carry any scheme except the ones that execute (`javascript:`,
`vbscript:`, `data:`, `blob:` and `file:` are refused before they reach your
handler), so `myapp://order/4821` arrives exactly as the message author wrote
it.

You can also fetch and present messages manually:

```dart
final messages = await Tolinku.instance.messages.fetch(trigger: 'milestone');
if (messages.isNotEmpty) {
  final message = messages.first;
  final token = await Tolinku.instance.messages.renderToken(message.id);
  await TolinkuMessagePresenter.show(
    context,
    message,
    baseUrl: 'https://api.tolinku.com',
    renderToken: token,
  );
}
```

### Resolving a Link

Short links open your app but arrive as an opaque code, `/s7k2p9q/4821`.
Nothing in that URL says which route it is, and nothing on the device can work
it out, so an app parsing the path itself does nothing and the link appears to
fail with no error and no screen.

`resolve` asks Tolinku, which answers with the route, the token and the
canonical path. A readable URL comes back unchanged, so you can resolve
everything rather than guessing which kind you have. It never throws: a link it
cannot resolve is one to fall back to your own handling for.

```dart
final link = await Tolinku.instance.links.resolve(url);
if (link != null) {
  // link.deepLinkPath -> "/order/4821/receipt"
  // link.token        -> "4821"
  // link.route.prefix -> "order/{token}/receipt"
  route(link.deepLinkPath);
}
```

## Configuration Options

```dart
// Full configuration
Tolinku.configure(
  apiKey: 'tolk_pub_your_api_key',     // Required. Your Tolinku publishable API key.
  baseUrl: 'https://api.tolinku.com', // Optional. API base URL.
  debug: false,                        // Optional. Enable debug logging.
  sendHello: true,                     // Optional. Set false to skip the start-up check-in and its debug line.
);

// Set user identity at any time
Tolinku.instance.setUserId('user_123');

// Dispose the SDK when done
await Tolinku.instance.dispose();
```

## API Reference

### `Tolinku`

| Method | Description |
|--------|-------------|
| `configure(apiKey:, baseUrl:, debug:, sendHello:)` | Initialize the SDK (static) |
| `instance` | Access the configured singleton (static) |
| `isConfigured` | Check if the SDK is initialized (static) |
| `setUserId(userId)` | Set or clear the current user ID |
| `track(eventType, properties:)` | Track a custom event |
| `flush()` | Flush queued analytics events |
| `parseDeepLink(uri)` | Parse a deep link URI (static) |
| `dispose()` | Release all resources |

### `tolinku.referrals`

| Method | Description |
|--------|-------------|
| `create(userId:, metadata:, userName:)` | Create a new referral |
| `get(code)` | Get referral details by code |
| `complete(code:, referredUserId:, milestone:, referredUserName:)` | Mark a referral as converted |
| `milestone(code:, milestone:)` | Update a referral milestone |
| `claimReward(code:)` | Claim a referral reward |
| `leaderboard(limit:)` | Fetch the referral leaderboard |

### `tolinku.ecommerce`

| Method | Description |
|--------|-------------|
| `viewItem(items:)` | Track a product view |
| `addToCart(items:)` | Track item added to cart |
| `removeFromCart(items:)` | Track item removed from cart |
| `addToWishlist(items:)` | Track item added to wishlist |
| `viewCart()` | Track cart view |
| `addPaymentInfo()` | Track payment info entered |
| `beginCheckout()` | Track checkout started |
| `purchase(transactionId:, revenue:, currency:, items:)` | Track a purchase |
| `refund(transactionId:, revenue:)` | Track a refund |
| `search(searchTerm:)` | Track a product search |
| `share(itemId:)` | Track a product share |
| `rate(itemId:, rating:, maxRating:)` | Track a product rating |
| `spendCredits(revenue:, currency:)` | Track loyalty credits spent |
| `flush()` | Send all queued ecommerce events |

### `tolinku.deferred`

| Method | Description |
|--------|-------------|
| `claimDeferredLink(appspaceId?:, ...signals, referrerProvider:, force:)` | Claim via the Play Install Referrer, falling back to device signals |
| `claimBySignals(appspaceId?:, timezone:, language:, screenWidth:, screenHeight:, devicePixelRatio:, osVersion:)` | Claim a deferred link by device signals |
| `stamp.isLikelyAvailable()` | Whether to show the Stamp Paste button (iOS 16+), without reading the clipboard |
| `stamp.claim(pasted, appspaceId?:, clearClipboard:)` | Claim the install by a pasted Stamp link |
| `claimByToken(token:, appspaceId?:)` | Claim a deferred link by token |
| `claim(token:, appspaceId?:)` | Alias of `claimByToken` |

### `tolinku.messages`

| Method | Description |
|--------|-------------|
| `fetch(trigger:, triggerValue:)` | Fetch messages with optional trigger and event or milestone name |
| `renderToken(messageId)` | Get a render token for a message |
| `show(context, trigger:, triggerValue:, onAction:, onDismiss:)` | Show the highest-priority message |

## Privacy

The package ships `PrivacyInfo.xcprivacy` for iOS, wired into both build
systems: `Package.swift` for apps on Swift Package Manager and
`s.resource_bundles` in the podspec for apps on CocoaPods. Xcode folds it into
the privacy report it generates when you archive, so there is nothing to add on
your side.

### Required reason API

The package declares none, because it calls none directly. `UserDefaults` is
reached through `shared_preferences`, for the ecommerce cart id, the deferred
claim once marker and in-app message frequency capping, and that package ships
its own manifest declaring `NSPrivacyAccessedAPICategoryUserDefaults` with
reason `1C8F.1`. Apple has the declaration from the package making the call.

### Tracking

`NSPrivacyTracking` is `false` and `NSPrivacyTrackingDomains` is empty. The
package never reads the advertising identifier, never calls App Tracking
Transparency, and never joins a person's activity to data from another
company's apps or sites. You do not need an ATT prompt on our account.

### Collected data types, and which of your calls cause them

The manifest declares the package's whole surface, which is almost certainly
more than your integration uses. Use this to narrow your own App Store privacy
label to what you actually call. Nothing is sent on your behalf:
`links.resolve` makes no analytics call, and `trackLinkOpen` is something you
invoke.

| Declared type | Triggered by | What is sent |
|---|---|---|
| Other Data Types | `TolinkuStampButton`, `deferred.stamp.claim` | Only after the person taps Paste: the one-time code from a Tolinku link they copied. Used once to find their click, then discarded. Not linked to an identity. |
| Other Data Types | `deferred.claimDeferredLink`, `deferred.claimBySignals` | IANA timezone and OS version from the iOS plugin, language, screen size and pixel ratio from Dart. Compared against the signals recorded at click time, then discarded. Not linked to an identity. |
| Product Interaction | `trackLinkOpen`, `track`, and the ecommerce interaction events (`viewItem`, `addToCart`, `removeFromCart`, `viewCart`, `addToWishlist`, `share`, `rate`) | The event name and whatever properties you attach |
| Search History | `ecommerce.search(searchTerm:)` | The term you pass |
| Purchase History | `purchase`, `refund`, `beginCheckout` | Transaction id, revenue, currency, line items |
| User ID | `setUserId`, and the referral calls | Your own identifier for the person. The package never derives one |
| Name | The optional `userName` on `referrals.create` and `referrals.complete` | A display name for a referral leaderboard. Omit it and nothing in this category is sent |

Everything above except Other Data Types is declared as linked to identity,
because once you call `setUserId` the package attaches `user_id` to every
event. If you never call it, those flows carry no identifier from us.

If you integrate only deep link parsing and `links.resolve`, none of the six
apply to you.

Android has no equivalent manifest file, and nothing to fill in: the plugin's
`AndroidManifest.xml` declares no permissions, and reading the Play Install
Referrer does not require one. Your Play Data Safety form is filled from the
same table above.

## Documentation

Full documentation is available at [tolinku.com/docs](https://tolinku.com/docs).

## Community

- [GitHub](https://github.com/tolinku)
- [X (Twitter)](https://x.com/trytolinku)
- [Facebook](https://facebook.com/trytolinku)
- [Instagram](https://www.instagram.com/trytolinku/)

## License

MIT
