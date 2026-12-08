import Flutter
import UIKit

final class NativeLiquidGlassFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    NativeLiquidGlassPlatformView(
      frame: frame,
      viewIdentifier: viewId,
      arguments: args,
      binaryMessenger: messenger
    )
  }
}

private final class NativeLiquidGlassPlatformView: NSObject, FlutterPlatformView {
  private let containerView: UIView
  private let effectView: UIVisualEffectView
  private let channel: FlutterMethodChannel

  init(
    frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?,
    binaryMessenger messenger: FlutterBinaryMessenger
  ) {
    let container = UIView(frame: frame)
    container.backgroundColor = .clear
    container.isOpaque = false
    container.isUserInteractionEnabled = false

    let visualEffectView = UIVisualEffectView(effect: nil)
    visualEffectView.frame = container.bounds
    visualEffectView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    visualEffectView.isUserInteractionEnabled = false
    visualEffectView.clipsToBounds = true
    visualEffectView.layer.cornerCurve = .continuous
    container.addSubview(visualEffectView)

    self.containerView = container
    self.effectView = visualEffectView
    self.channel = FlutterMethodChannel(
      name: "countdown_todo/native_liquid_glass_\(viewId)",
      binaryMessenger: messenger
    )

    super.init()

    applyArgs(args as? [String: Any])
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "update" {
        self.applyArgs(call.arguments as? [String: Any])
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView {
    containerView
  }

  private func applyArgs(_ args: [String: Any]?) {
    let borderRadius = (args?["borderRadius"] as? NSNumber)?.doubleValue ?? 24.0
    let isDark = (args?["isDark"] as? Bool) ?? false
    let opacity = (args?["opacity"] as? NSNumber)?.doubleValue ?? 1.0
    let style = (args?["style"] as? String) ?? "regular"
    let interactive = (args?["interactive"] as? Bool) ?? false
    let tintArgb = (args?["tintArgb"] as? NSNumber)?.intValue

    effectView.layer.cornerRadius = CGFloat(max(0.0, borderRadius))
    effectView.overrideUserInterfaceStyle = isDark ? .dark : .light
    effectView.alpha = CGFloat(max(0.0, min(1.0, opacity)))

    if #available(iOS 26.0, *) {
      let glassStyle: UIGlassEffect.Style = style == "clear" ? .clear : .regular
      let glass = UIGlassEffect(style: glassStyle)
      glass.isInteractive = interactive
      if let tintArgb, let color = Self.colorFromArgb(tintArgb) {
        glass.tintColor = color
      } else {
        glass.tintColor = nil
      }
      effectView.effect = glass
    } else {
      effectView.effect = UIBlurEffect(
        style: isDark ? .systemThinMaterialDark : .systemThinMaterialLight
      )
    }
  }

  private static func colorFromArgb(_ argb: Int) -> UIColor? {
    let alpha = CGFloat((argb >> 24) & 0xff) / 255.0
    if alpha <= 0.001 { return nil }
    let red = CGFloat((argb >> 16) & 0xff) / 255.0
    let green = CGFloat((argb >> 8) & 0xff) / 255.0
    let blue = CGFloat(argb & 0xff) / 255.0
    return UIColor(red: red, green: green, blue: blue, alpha: alpha)
  }
}
