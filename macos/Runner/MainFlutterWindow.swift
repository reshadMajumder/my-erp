import AVFoundation
import Cocoa
import FlutterMacOS

private final class NativeTtsHandler: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate, @unchecked Sendable {
  private let synthesizer = AVSpeechSynthesizer()
  private var audioPlayer: AVAudioPlayer?
  private let channel: FlutterMethodChannel

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    synthesizer.delegate = self
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func stopAll() {
    if synthesizer.isSpeaking {
      synthesizer.stopSpeaking(at: .immediate)
    }
    audioPlayer?.stop()
    audioPlayer = nil
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "speak":
      stopAll()
      guard let args = call.arguments as? [String: Any],
            let text = args["text"] as? String else {
        result(nil)
        return
      }
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.isEmpty {
        channel.invokeMethod("onComplete", arguments: nil)
        result(nil)
        return
      }
      let utterance = AVSpeechUtterance(string: trimmed)
      utterance.rate = AVSpeechUtteranceDefaultSpeechRate
      synthesizer.speak(utterance)
      result(nil)
    case "playAudioBytes":
      stopAll()
      guard let args = call.arguments as? [String: Any],
            let typedData = args["bytes"] as? FlutterStandardTypedData,
            !typedData.data.isEmpty else {
        channel.invokeMethod("onComplete", arguments: nil)
        result(nil)
        return
      }
      do {
        let player = try AVAudioPlayer(data: typedData.data)
        player.delegate = self
        player.prepareToPlay()
        self.audioPlayer = player
        if !player.play() {
          self.audioPlayer = nil
          channel.invokeMethod("onError", arguments: nil)
        }
        result(nil)
      } catch {
        self.audioPlayer = nil
        channel.invokeMethod("onError", arguments: nil)
        result(nil)
      }
    case "stop":
      stopAll()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onComplete", arguments: nil)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onComplete", arguments: nil)
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    DispatchQueue.main.async { [weak self] in
      guard self?.audioPlayer === player else { return }
      self?.audioPlayer = nil
      self?.channel.invokeMethod("onComplete", arguments: nil)
    }
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    DispatchQueue.main.async { [weak self] in
      guard self?.audioPlayer === player else { return }
      self?.audioPlayer = nil
      self?.channel.invokeMethod("onError", arguments: nil)
    }
  }
}

private final class NativeShareHandler: NSObject, @unchecked Sendable {
  private weak var window: NSWindow?
  private let channel: FlutterMethodChannel

  init(window: NSWindow, channel: FlutterMethodChannel) {
    self.window = window
    self.channel = channel
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "shareText":
      guard let args = call.arguments as? [String: Any],
            let text = args["text"] as? String else {
        result(false)
        return
      }
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.isEmpty {
        result(false)
        return
      }
      DispatchQueue.main.async { [weak self] in
        guard let view = self?.window?.contentView else {
          result(false)
          return
        }
        let picker = NSSharingServicePicker(items: [trimmed])
        let bounds = view.bounds
        let anchor = NSRect(x: bounds.midX - 1, y: bounds.midY, width: 2, height: 2)
        picker.show(relativeTo: anchor, of: view, preferredEdge: .minY)
        result(true)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

class MainFlutterWindow: NSWindow {
  private var ttsHandler: NativeTtsHandler?
  private var shareHandler: NativeShareHandler?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.title = "ShipSprint"
    self.minSize = NSSize(width: 900, height: 640)

    let targetFrame: NSRect
    if let visibleFrame = NSScreen.main?.visibleFrame {
      let width = min(1280, max(960, visibleFrame.width - 80))
      let height = min(820, max(660, visibleFrame.height - 60))
      let originX = visibleFrame.origin.x + (visibleFrame.width - width) / 2
      let originY = visibleFrame.origin.y + (visibleFrame.height - height) / 2
      targetFrame = NSRect(x: originX, y: originY, width: width, height: height)
    } else {
      targetFrame = NSRect(x: 120, y: 120, width: 1280, height: 820)
    }
    self.setFrame(targetFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let ttsChannel = FlutterMethodChannel(
      name: "com.myerp/tts",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    self.ttsHandler = NativeTtsHandler(channel: ttsChannel)

    let shareChannel = FlutterMethodChannel(
      name: "com.myerp/share",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    self.shareHandler = NativeShareHandler(window: self, channel: shareChannel)

    super.awakeFromNib()
  }
}
