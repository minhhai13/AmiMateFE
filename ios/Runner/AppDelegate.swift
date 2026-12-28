import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var sounds: SoundPlayer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AmiMateSound") {
      sounds = SoundPlayer(registrar: registrar)
    }
  }
}

/// Phát các tiếng ngắn của app. Loại "ambient": im khi gạt chế độ im lặng, không cắt nhạc.
final class SoundPlayer {
  private let queue = DispatchQueue(label: "amimate.sound", qos: .userInteractive)
  private var players: [String: AVAudioPlayer] = [:]

  init(registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "amimate/sound", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "load":
        let assets = call.arguments as? [String: String] ?? [:]
        let paths = assets.compactMapValues {
          Bundle.main.path(forResource: registrar.lookupKey(forAsset: $0), ofType: nil)
        }
        self?.load(paths)
        result(nil)
      case "play":
        self?.play(call.arguments as? String ?? "")
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func load(_ paths: [String: String]) {
    queue.async {
      try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
      for (name, path) in paths {
        let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
        player?.prepareToPlay()
        self.players[name] = player
      }
    }
  }

  private func play(_ name: String) {
    queue.async {
      guard let player = self.players[name] else { return }
      player.currentTime = 0
      player.play()
    }
  }
}
