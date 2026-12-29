import Flutter
import UIKit
import AVKit
import MediaPlayer

/// Embeds Apple's real audio output route selector. UIKit presents nearby
/// AirPlay/Bluetooth routes directly, with no fake device discovery.
private final class OrchidRoutePicker: NSObject, FlutterPlatformView {
  private let picker: AVRoutePickerView

  init(frame: CGRect) {
    picker = AVRoutePickerView(frame: frame)
    picker.prioritizesVideoDevices = false
    picker.tintColor = UIColor(red: 0.88, green: 0.34, blue: 0.61, alpha: 1)
    picker.activeTintColor = UIColor(red: 0.88, green: 0.34, blue: 0.61, alpha: 1)
    super.init()
  }

  func view() -> UIView { picker }
}

private final class OrchidRoutePickerFactory: NSObject, FlutterPlatformViewFactory {
  func create(withFrame frame: CGRect,
              viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    OrchidRoutePicker(frame: frame)
  }
}


/// Reads and sets the phone's volume. MPVolumeView is Apple's control for it;
/// it stays off screen so that Orchid can draw its own slider.
private final class OrchidSystemVolume: NSObject {
  private let channel: FlutterMethodChannel
  private let control = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 200, height: 40))
  private var observation: NSKeyValueObservation?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "orchid/system_volume", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "watch":
        self.watch()
        result(self.volume)
      case "unwatch":
        self.observation = nil
        self.control.removeFromSuperview()
        result(nil)
      case "get":
        result(self.volume)
      case "set":
        guard let value = call.arguments as? Double,
              let slider = self.control.subviews.compactMap({ $0 as? UISlider }).first
        else {
          return result(FlutterError(code: "unavailable", message: nil, details: nil))
        }
        slider.setValue(Float(value), animated: false)
        slider.sendActions(for: .valueChanged)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private var volume: Double { Double(AVAudioSession.sharedInstance().outputVolume) }

  private func watch() {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
    (windows.first { $0.isKeyWindow } ?? windows.first)?.addSubview(control)
    observation = AVAudioSession.sharedInstance().observe(\.outputVolume) { [weak self] _, _ in
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.channel.invokeMethod("changed", arguments: self.volume)
      }
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var systemVolume: OrchidSystemVolume?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OrchidRoutePicker") {
      registrar.register(
        OrchidRoutePickerFactory(),
        withId: "orchid/airplay-route-picker"
      )
      systemVolume = OrchidSystemVolume(messenger: registrar.messenger())
    }
  }
}
