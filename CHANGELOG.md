# Changelog

## 0.9.0

### Added

- Tolinku Stamp, exact deferred deep linking on iPhone (iOS 16 and later).
  When someone taps a store button on a Tolinku page with Stamp on, the tap
  copies a link with a one-time code. After the install, show
  `TolinkuStampButton(onResult: ...)`: it is Apple's Paste button (a platform
  view), so tapping it shows no "Allow Paste?" alert, and it claims the install
  exactly by the code. `deferred.stamp.isLikelyAvailable()` says whether to
  show it, without reading the clipboard, and `deferred.stamp.claim()` does the
  claim for apps with their own paste handling. A match is remembered like any
  deferred claim; a miss is not, so `claimDeferredLink()` can still fall back
  to device signals. The button renders nothing off iOS. Needs the Stamp switch
  on in the Appspace's settings (Standard and up, and the trial).
- A start-up check-in. After `configure`, the SDK sends one request in the
  background to `/v1/api/sdk/hello` with the publishable key, so the dashboard
  can show that the SDK started and the key is checked. In debug builds
  (`kDebugMode`) it is sent on every configure and logs one line saying whether
  the key works, such as `Tolinku ready: Appspace "Pantry" (publishable key)`,
  or `Tolinku: <the reason>` when it doesn't. Release builds send it once per
  install and once per app update (the app version is read by the bundled
  Android and iOS plugins) and log nothing. It never blocks, never throws and
  is tried once, with a ten second limit. Pass `sendHello: false` to
  `configure` to turn it off.

### Changed

- The Appspace ID is optional on `claimDeferredLink`, `claimBySignals`,
  `claimByToken` and `claim`. Deferred claims now send the publishable key
  (`X-API-Key`), and the server takes the Appspace from it, so
  `claimDeferredLink()` needs no arguments. Code that passes `appspaceId` keeps
  compiling and still sends it; it must then be the key's own Appspace, or the
  server answers 403. A blank `appspaceId` is now treated as left out
  instead of throwing `ArgumentError`.

## 0.8.3

### Added

- `triggerValue` on `messages.show` and `messages.fetch`, to ask for the
  messages of one event or milestone, such as
  `show(context, trigger: 'event', triggerValue: 'purchase')`. It is sent as
  `trigger_value`, and the SDK also filters by it, so a server older than that
  parameter gives the same answer: messages for that name, plus messages of the
  trigger that name none.

### Fixed

- A message with "After closing, hide for" left empty no longer stays hidden
  forever after one close. With no number the close isn't remembered and the
  message can show again the next time the app asks; a number hides it for that
  many days. This is what the web SDK and the docs already did.
- The close button answers taps across 48 by 48, the minimum Android and Apple
  recommend (the dark disc drawn is the same size as before), and screen readers
  announce it as a "Close" button.
- Resolving an email link no longer stops at an email platform's own JSON
  error. A reply counts as Tolinku's only when it carries the `X-Tolinku: 1`
  header (or, from a server that doesn't send it yet, when it comes from
  Tolinku's own domain), so a platform that answers with `{ "error": ... }`
  still gets its link unwrapped by the API. The comments now say what the
  server does: it unwraps an email link once and the email platform counts the
  click; Tolinku records no click of its own.

## 0.8.2

### Changed

- `Links.resolve` unwraps links from emails (SendGrid, Amazon SES, Braze,
  Klaviyo, Iterable, Salesforce Marketing Cloud, Customer.io). It sends the
  whole link, tidied (http becomes https), and asks the link's own host once,
  with a five second time limit and no retries. It asks the Tolinku API only
  when that host isn't Tolinku, and only if an API key is set.

## 0.8.1

### Added

- `DeferredLink.url`, the absolute URL for a claimed link.

### Fixed

- A deferred open was dropped when an ordinary open for the same link had just
  been reported.

  The dedupe that keeps one tap from being counted twice was keyed on the URL
  alone. Somebody who taps a link, has no app, installs, then taps the link
  again delivers the ordinary open first and the deferred one from the claim a
  moment later, so the report that completes the install funnel was swallowed by
  the one before it, in exactly the case the funnel's last stage exists to show.
  The flag is part of the key now: the two are different events on the server
  and only the app can tell them apart.

- The deferred open documented in 0.8.0 could never actually be reported.

  0.8.0 added the flag, and the only documented way to use it passed
  `deepLinkPath`, a path. Every SDK drops anything without an http or https
  scheme before it reaches the network, and the call never throws, so it failed
  in silence on every platform. The server could not have accepted a path
  either: the host is how it finds your Appspace and the only thing proving the
  link is yours, and your device has no way to know it.

  A claim now answers with `url` as well as `deep_link_path`, built from your
  Appspace's own host. Report that. The scheme check is unchanged, because it is
  the ownership check and not a validation nicety.

  Older servers do not send the field, so it is optional.

## 0.8.0

### Added

- `trackLinkOpen` now takes an optional flag saying whether the open followed a
  deferred install.

  Until now every reported open looked the same to the server, so it could only
  record one thing: an open by somebody who already had the app, where the
  operating system handed the link straight over and no browser was involved.
  That population can never convert to an install, which is why it is kept out
  of the install funnel.

  The other end of the same journey had no way to be reported at all. An app
  that has just claimed a deferred link and then taken the person to what the
  link pointed at is the final stage of the install funnel, the one that shows
  deep linking worked end to end rather than only that an install was
  attributed. The dashboard has always counted that stage and nothing could
  ever produce it.

  Only your app knows which of the two it is, so your app says. Call it with
  the flag set after you have routed somebody using a link you claimed on first
  run, and leave it alone everywhere else.

- Nothing changes if you do nothing. The flag defaults to off, the request body
  is unchanged when it is off, and the server still records an ordinary app
  open for anything that does not say otherwise.

## 0.7.1

### Changed

- The privacy manifest now declares what the package sends, not only what the
  iOS plugin reads.

  `ios/tolinku/Sources/tolinku/PrivacyInfo.xcprivacy` has shipped since 0.6.2,
  but with an empty `NSPrivacyCollectedDataTypes` array. That was accurate
  about the Swift in that directory, which reads a timezone and an OS version
  and nothing else, and misleading about the package, because the Dart side is
  where the analytics, referral and ecommerce calls actually happen. A Flutter
  package has no bundle of its own for the Dart half, so a plugin manifest is
  the only place any of it can be declared, and declaring none of it left the
  developer embedding us to read our source to fill in their own App Store
  privacy label.

  It now declares six data types, each mapped in README.md to the call that
  causes it: device signals for deferred matching, product interaction, search
  history, purchase history, user id and name. The list covers the package's
  whole surface, which is more than most integrations use, so the README table
  is there to narrow it rather than to be copied wholesale. An app that only
  resolves links triggers none of the six.

  `NSPrivacyAccessedAPITypes` stays empty, and that is now written down as a
  decision rather than left looking unfinished. Nothing in this package calls a
  required reason API directly: `UserDefaults` is reached through
  `shared_preferences`, for the cart id, the claim once marker and message
  frequency capping, and that package ships its own manifest declaring
  `NSPrivacyAccessedAPICategoryUserDefaults` with reason `1C8F.1`. Repeating it
  here would claim a call this package does not make.

  Nothing about the data the package sends changed in this release. The
  declaration caught up with it.

### Added

- Three tests in `test/ios_package_test.dart`.

  One checks that every data type the Dart side sends is still declared, one
  that each declared type carries its purposes and both flags, since Xcode's
  privacy report skips an incomplete entry in silence, and one that fails if
  anything under `ios/` starts calling a required reason API while
  `NSPrivacyAccessedAPITypes` is empty.

  The last of those is the guard that matters later. The empty array is correct
  only for as long as the Swift stays free of those calls, and nothing about
  adding a `UserDefaults` read to a plugin feels like it should involve a
  privacy manifest.

## 0.7.0

### Fixed

- Queued events were lost when the app went to the background.

  Every other Tolinku SDK flushes on its own when the app leaves the
  foreground: the web SDK on `beforeunload`, React Native through `AppState`,
  iOS on `willResignActive`, Android through `ActivityLifecycleCallbacks`.
  This package was the exception. It asked you to implement
  `WidgetsBindingObserver` yourself and call `flush()` from
  `didChangeAppLifecycleState`, in a doc comment on the library.

  If you did not do that, every analytics and ecommerce event still sitting in
  the batch queue was dropped each time the app was backgrounded or killed.
  Nothing reported it, and our own documentation described batching as handled
  for you, so there was no reason to look.

  `configure` now registers the observer itself and `dispose` removes it. If
  you already wired one up, keep it: it still works and costs nothing, because
  the queue is empty by the time your observer runs.

  Flushing happens on `hidden`, `paused` and `detached`. Not on `inactive`,
  which fires for a pulled-down notification shade or an incoming call, where
  the app is usually about to come straight back and flushing would send a
  part-full batch on every interruption.

  If `configure` is called before `WidgetsFlutterBinding.ensureInitialized()`,
  there is no binding to observe and the old manual behaviour applies. The SDK
  logs this in debug mode rather than failing to configure.

  A failure during that background send is swallowed rather than raised.
  `flush()` still rethrows for a caller who awaited it and can decide what to
  do, but nothing awaits the flush the lifecycle starts, so letting the error
  out would turn a failed network call on backgrounding into a reported crash.
  Both queues put their events back on failure, so nothing is lost and the next
  flush retries them.

### Changed

- The bundled Android plugin builds on Android Gradle plugin 9 as well as 8.
  `lintOptions` was removed in AGP 9, and AGP 9 compiles Kotlin itself and
  refuses the `kotlin-android` plugin that AGP 8 requires, so the plugin is now
  applied only when AGP has not already done it. `compileSdk` moves to 36,
  which Google Play has required a target of since 31 August 2026, and Java
  source and target compatibility move from 8 to 11.

  The Kotlin JVM target is now stated explicitly through
  `kotlin.compilerOptions`. It has to agree with the Java target or the build
  fails outright, and it cannot be left to default: AGP 9's built-in Kotlin
  takes it from the Java target, but AGP 8 with `kotlin-android`, which is what
  the current Flutter host template uses, takes it from the JDK running Gradle
  instead.

- `configure` accepts an `httpClient`, annotated `@visibleForTesting`, so a
  test can drive the SDK without reaching the network. It is additive and
  existing calls are unaffected.

- Dev tooling: `lints` 4.0 to 6.1, `test` 1.24 to 1.28. The `test` constraint
  is capped by what `flutter_test` allows at the oldest Flutter this package
  supports, which is the version CI builds against: on Flutter 3.41.0,
  `flutter_test` pins `test_api` 0.7.8 and that rules out `test` 1.29 and
  above. A newer patch of Flutter allows more, which is exactly why the
  constraint is set against the floor rather than against whatever is
  installed locally.

- `lints` 6 enables `use_null_aware_elements`, so twenty map literals that read
  `if (x != null) 'key': x` are now `'key': ?x`, and one unnecessary library
  name is gone. Behaviour is identical; one of the twenty, a static field, is
  now read once where it used to be read twice.

## 0.6.2

### Added

- Swift Package Manager support on iOS.

  Flutter 3.44 makes Swift Package Manager the default for iOS, and CocoaPods
  trunk becomes read only in December 2026. This package shipped only a
  podspec, so apps moving off CocoaPods were relying on Flutter's temporary
  fallback to build it.

  The plugin now ships `ios/tolinku/Package.swift` alongside the existing
  podspec. Apps on CocoaPods need no changes and resolve exactly as before;
  apps with Swift Package Manager enabled resolve the Swift package. The iOS
  sources moved to `ios/tolinku/Sources/tolinku/` so the Swift package can see
  them, which is an internal layout change with no effect on how the plugin is
  used or imported.

  A privacy manifest ships with the plugin, reaching apps through either
  dependency manager. Nothing this plugin calls requires one, but an app
  embedding an attribution SDK has to describe our data flows in its own App
  Store privacy label, and an absent manifest leaves that to guesswork.

### Changed

- **Minimum Flutter is now 3.41, and minimum iOS is now 13.0.**

  The Swift package depends on `FlutterFramework`, which the Flutter tool only
  began generating in 3.41. Advertising an older Flutter alongside that
  dependency would hand apps between 3.24 and 3.40 a package that cannot
  resolve at all, so the two move together, as they do in Flutter's own
  plugins. Apps on older Flutter continue to resolve tolinku 0.6.1.

  iOS 13.0 is Flutter's own minimum. The previous 12.0 was a promise the
  framework does not keep, and Swift Package Manager rejects it outright,
  because it refuses a dependency whose deployment target sits above the
  depending target's.

## 0.6.1

### Fixed

- A call to action in an in-app message could not open a deep link into your
  own app.

  The button's URL was checked against an http and https allowlist, so
  `myapp://order/4821`, which on a deep linking product is the most natural
  button a message can have, was refused before anything happened: no
  navigation, and your own action callback was never called either. The server
  that renders these messages has always allowed the link; only the SDK
  declined to follow it.

  The rule is now the denylist the platform itself applies. The schemes that
  can run code or forge an origin are named and refused, and everything else is
  left to open, because no list could hold every customer's scheme.

  To be exact about the blast radius, since an earlier draft of this note was
  not: the message action was the only thing in this SDK that used the http and
  https rule, so `isSafeUrl` now has no callers here. It is kept, and still
  means what it meant, but nothing in this package is guarded by it. Message
  artwork is not: that is rendered server side and its image sources are
  checked there.

  The denylist also names `content:`, `jar:` and `filesystem:`, which a browser
  has no use for. This package reaches an Intent, where `content:` reads a
  ContentProvider and the other two carry a second URL inside them.

- A message with only a title and a body rendered as an empty screen, because
  the server answered nothing for a message with no designed content. That is
  a server side fix and needs no change here beyond this note.
- A scheme containing an underscore was refused. Those are not RFC 3986, and
  both platforms register them, so real apps use them.

## 0.6.0

### Added

- `Tolinku.links.resolve(url)` turns a link the system handed the app into the
  route and token it means.

  An app receives the URL that was tapped, exactly as written. That is fine
  while the URL is readable: `/order/4821` says "order" and the app can route
  it. A short link is the same route written as a code, `/s7k2p9q/4821`, and
  nothing in it says "order", nor can the code be worked out on the device. An
  app parsing the path itself sees a first segment it has never heard of and
  does nothing, so the link opens the app and then appears to fail: no error, no
  screen, no clue. Short links are what the dashboard offers for sharing and
  what a QR code carries, so this is not a rare path.

  A readable URL comes back unchanged, so an app can resolve everything rather
  than guessing which kind it has. The question goes to the link's own host,
  which is how the platform knows the Appspace, so a link on someone else's
  domain answers nothing. Never throws: this runs during a cold start, and an
  exception there is the difference between a link that did not route and an app
  that did not start.

  Needs a platform new enough to answer for a whole path on `/v1/api/path`.

### Fixed

- Referral links shared in short form could open the app without the referral
  code reaching it. Resolve incoming links with `links.resolve` and the code arrives
  with the rest of the link.

## 0.5.0

### Added

- `trackLinkOpen(url)` reports a link that opened the app without the browser
  being involved. A Universal Link or App Link hands the app the URL directly,
  so Tolinku is never contacted and the tap is not counted. The taps that go
  missing are the ones from people who already have the app, so a campaign aimed
  at existing customers reads as a failure exactly when it worked.

  Call it wherever the app receives a link. Both arrivals need it: a link that
  launches the app cold arrives somewhere different from one tapped while it is
  already running, and instrumenting only the second misses the more common
  case. Wiring both is safe, since the same link inside a few seconds is
  reported once.

  Only http and https links are sent. A custom scheme means Tolinku's own
  hand-off page opened the app, and that tap was already counted when the page
  was served.

  These count and bill as clicks. An Appspace set to attribute app opens only
  when reported, or never, is answered on the first call and nothing further is
  sent for the rest of the launch.

## 0.4.1

### Fixed

- `claimDeferredLink()` could never match on device signals. It called
  `claimBySignals()` with the Appspace ID and nothing else, and matching only
  compares fields present on both the click and the claim, so every candidate
  was incomparable and the fallback returned `null` every time. On Android the
  Play Install Referrer usually covered it. On iOS, where signals are the only
  mechanism, the method never matched at all.

  It now collects and sends every signal matching compares, and accepts
  `timezone`, `language`, `screenWidth`, `screenHeight`, `devicePixelRatio` and
  `osVersion` to override any of them. Upgrading is enough; nothing needs
  passing.

- `claimBySignals()` collects the device signals too, rather than sending only
  what the caller passed. Called with just an Appspace ID it sent a claim with
  nothing to compare, which could never match, and it was the only Tolinku SDK
  that behaved that way: the iOS, Android, React Native and web SDKs all collect
  their own. Signals you pass still take precedence, so an existing call that
  supplies all of them behaves exactly as before.

### Added

- iOS is now a plugin platform. Deferred linking on iOS has no equivalent of the
  Play Install Referrer, so signal matching is the entire mechanism there, and
  the timezone is the one signal Dart cannot express in the form matching
  compares against: it offers `KST` where matching wants `Asia/Seoul`, which is
  what the browser records at click time. A signal that is absent is skipped,
  while one that is present and disagrees counts as a failed comparison, so it
  is read natively rather than approximated. Android reports it the same way.

  An iOS build now compiles a small Swift file and runs `pod install`. Both are
  handled by the normal Flutter build.

- `collectAllDeviceSignals()`, `readPlatformSignals()` and `DeviceSignals` are
  exported, for apps that want to see or adjust what would be sent.

- `isSafeUrl()` is exported, and in-app message navigation now uses it. A message
  is rendered in a WebView and can ask the app to navigate, so the URL it names
  crosses from page content into native code. Only `http` and `https` are passed
  on; a `javascript:`, `file:`, `content:` or `intent:` URL is blocked and logged
  in debug mode. The iOS, Android, React Native and web SDKs already applied this
  rule, and this package was the only one that did not.

### Changed

- `claimBySignals()` and `claimDeferredLink()` are documented as equal choices
  rather than one being preferred. Both are supported and neither is deprecated:
  `claimBySignals()` takes the signals you pass and leaves the mechanism and the
  claim-once bookkeeping to you, `claimDeferredLink()` handles all three.

## 0.4.0

### Added

- `claimDeferredLink()` recovers the link that led to an install, asking the Play
  Install Referrer first and falling back to device signal matching. Call it once
  on first launch instead of choosing between `claim` and `claimBySignals`
  yourself.
- The package is now a Flutter plugin on Android and reads the Play Install
  Referrer itself, so nothing extra needs installing. Android links already
  carried a referrer token to the store and nothing read it back, which left
  every install matched only by device signals: probabilistic, and expiring two
  hours after the click. The platform is declared as Android alone, so an
  iOS-only app never builds it.

- `destroy()` tears the SDK down. The name every Tolinku SDK uses for this.
  `dispose()` does the same thing and still works, and is also the ordinary Dart
  name for it, so it is not going anywhere soon. `destroy()` exists so an app
  sharing code across platforms can call one name everywhere.

- `claimByToken()` as a second name for `claim()`. It is what the Android, iOS,
  React Native and web SDKs call the same operation, so code moved between them
  no longer fails on a name that exists everywhere except here. Both work and
  neither is deprecated: `claim()` is what 0.3.0 shipped, and it is intended for
  deprecation only once moving off it is a one-line change rather than a
  surprise.

- `claimDeferredLink()` runs once per install and remembers it, so calling it on
  every launch costs nothing after the first. Only a real answer is remembered:
  a dropped request leaves the next launch free to try again rather than
  spending the install's one chance at attribution on a bad connection.

- Token claims now name their Appspace. It narrows what a token may claim, never
  widens it, and it is what lets a failed claim be counted: the default host
  resolves to no Appspace, so a miss previously belonged to nobody and the
  reported referrer match rate would have read 100% regardless.

### Fixed

- The SDK version in the `User-Agent` reported 0.1.0 through two releases. A test
  now fails if the constant drifts from `pubspec.yaml`.

## 0.3.0

- `claimBySignals` now explains itself when it returns null. Previously a wrong
  `appspaceId` produced an indistinguishable null, which was the whole cause of a
  reported multi-day integration failure. Debug logging now names the likely cause,
  and non-404 responses (notably the 403 for a wrong `appspaceId`) are logged before
  being rethrown.
- `appspaceId` is your Appspace ID from the dashboard under Settings, not your subdomain
  or slug. Sending the slug now produces an explicit error rather than a silent null.
- `claimBySignals` accepts `devicePixelRatio` and `osVersion`. Pass `devicePixelRatio` if
  you can: it separates devices that report the same logical screen size and is the
  strongest signal available to matching.

## 0.2.0

- Ecommerce analytics module with 13 event types (viewItem, addToCart, purchase, refund, etc.).
- Automatic cart ID lifecycle management via SharedPreferences.
- Event batching (10 events or 5-second timer) with manual flush support.
- Updated dependencies.

## 0.1.0

- Initial release.
- Analytics event tracking.
- Referral creation, completion, milestones, leaderboard, and reward claiming.
- Deferred deep link claiming (by token and by signals).
- In-app message fetching.
