import Flutter
import UIKit

/// Reports the device signals Flutter cannot express in the form Tolinku's
/// matcher compares against.
///
/// Deferred linking on iOS has no equivalent of the Play Install Referrer, so an
/// install is matched back to its click by comparing device signals recorded in
/// the browser at click time against those reported by the app at first launch.
/// Only fields present on both sides are compared.
///
/// Dart supplies language, screen size and pixel ratio correctly on its own. It
/// cannot supply these two:
///
///  * Timezone. Matching uses IANA identifiers, which is what
///    `Intl.DateTimeFormat().resolvedOptions().timeZone` gives the browser.
///    `DateTime.now().timeZoneName` in Dart returns an abbreviation such as
///    `KST`, which can never equal the stored value.
///  * OS version. Matching compares leading digits.
///    `Platform.operatingSystemVersion` returns prose such as
///    `Version 17.1 (Build 21B74)`.
///
/// A signal that is absent is skipped and costs nothing, while one that is
/// present and disagrees counts as a failed comparison. Sending Dart's versions
/// would therefore have lowered the match rate rather than raised it, which is
/// why they are read here instead.
public class TolinkuPlugin: NSObject, FlutterPlugin {

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.tolinku/device_signals",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(TolinkuPlugin(), channel: channel)
    // Tolinku Stamp's Paste button, shown by the TolinkuStampButton widget.
    registrar.register(
      TolinkuStampButtonFactory(messenger: registrar.messenger()),
      withId: "com.tolinku/stamp_button"
    )
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    // The host app's version, so the SDK's start-up check-in is sent once per
    // install and once per app update rather than on every launch. Marketing
    // version and build number together: a new build is still an update.
    if call.method == "getAppVersion" {
      let info = Bundle.main.infoDictionary
      let short = info?["CFBundleShortVersionString"] as? String ?? ""
      let build = info?["CFBundleVersion"] as? String ?? ""
      result(short.isEmpty && build.isEmpty ? nil : "\(short)+\(build)")
      return
    }

    // Tolinku Stamp (lib/src/stamp.dart). None of these reads the clipboard's
    // content, which would show the "Allow Paste?" alert.
    switch call.method {
    case "stampLikelyAvailable":
      stampLikelyAvailable(result)
      return
    case "stampChangeCount":
      result(UIPasteboard.general.changeCount)
      return
    case "stampClearIfUnchanged":
      // Unchanged means it still holds the link just pasted. Writing never shows an alert.
      if let count = call.arguments as? Int, UIPasteboard.general.changeCount == count {
        UIPasteboard.general.items = []
        result(true)
      } else {
        result(false)
      }
      return
    default:
      break
    }

    guard call.method == "getDeviceSignals" else {
      result(FlutterMethodNotImplemented)
      return
    }

    // Method channel calls are delivered on the main thread, which is where
    // UIDevice must be read.
    result([
      "timezone": TimeZone.current.identifier,
      "os_version": UIDevice.current.systemVersion,
    ])
  }

  /// Whether the clipboard holds something like a link, asked without reading
  /// it: hasStrings, hasURLs and detectPatterns never notify the person.
  private func stampLikelyAvailable(_ result: @escaping FlutterResult) {
    guard #available(iOS 16.0, *) else {
      result(false)
      return
    }
    let board = UIPasteboard.general
    guard board.hasStrings || board.hasURLs else {
      result(false)
      return
    }
    board.detectPatterns(for: [UIPasteboard.DetectionPattern.probableWebURL]) { outcome in
      DispatchQueue.main.async {
        if case .success(let found) = outcome {
          result(found.contains(.probableWebURL))
        } else {
          result(false)
        }
      }
    }
  }
}

/// Makes Tolinku Stamp's Paste button for the TolinkuStampButton widget.
final class TolinkuStampButtonFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    TolinkuStampButtonPlatformView(frame: frame, viewId: viewId, messenger: messenger)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

/// The platform view: Apple's Paste button on iOS 16 and later, nothing before.
final class TolinkuStampButtonPlatformView: NSObject, FlutterPlatformView {
  private let container: UIView

  init(frame: CGRect, viewId: Int64, messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.tolinku/stamp_button_\(viewId)",
      binaryMessenger: messenger
    )
    if #available(iOS 16.0, *) {
      container = TolinkuStampPasteView(frame: frame, channel: channel)
    } else {
      container = UIView(frame: frame)
    }
    super.init()
  }

  func view() -> UIView {
    container
  }
}

/// Hosts UIPasteControl. A tap on it is the person's own paste, so iOS shows no
/// "Allow Paste?" alert; the pasted text goes to Dart as "paste".
@available(iOS 16.0, *)
final class TolinkuStampPasteView: UIView {
  private let channel: FlutterMethodChannel

  init(frame: CGRect, channel: FlutterMethodChannel) {
    self.channel = channel
    super.init(frame: frame)
    pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: ["public.plain-text", "public.url"])
    let config = UIPasteControl.Configuration()
    config.displayMode = .iconAndLabel
    config.cornerStyle = .capsule
    let control = UIPasteControl(configuration: config)
    control.target = self
    control.frame = bounds
    control.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(control)
    accessibilityIdentifier = "tolinku-stamp-button"
  }

  required init?(coder: NSCoder) {
    return nil
  }

  override func canPaste(_ itemProviders: [NSItemProvider]) -> Bool {
    itemProviders.contains {
      $0.canLoadObject(ofClass: NSString.self) || $0.canLoadObject(ofClass: NSURL.self)
    }
  }

  override func paste(itemProviders: [NSItemProvider]) {
    loadFirstString(from: itemProviders, at: 0)
  }

  /// The first provider that gives text, or a link as text; nil when none does.
  private func loadFirstString(from providers: [NSItemProvider], at index: Int) {
    guard index < providers.count else {
      send(nil)
      return
    }
    let provider = providers[index]
    if provider.canLoadObject(ofClass: NSString.self) {
      _ = provider.loadObject(ofClass: String.self) { [weak self] value, _ in
        DispatchQueue.main.async {
          if let value, !value.isEmpty {
            self?.send(value)
          } else {
            self?.loadFirstString(from: providers, at: index + 1)
          }
        }
      }
    } else if provider.canLoadObject(ofClass: NSURL.self) {
      _ = provider.loadObject(ofClass: URL.self) { [weak self] value, _ in
        DispatchQueue.main.async {
          if let value {
            self?.send(value.absoluteString)
          } else {
            self?.loadFirstString(from: providers, at: index + 1)
          }
        }
      }
    } else {
      loadFirstString(from: providers, at: index + 1)
    }
  }

  private func send(_ text: String?) {
    channel.invokeMethod("paste", arguments: text)
  }
}
