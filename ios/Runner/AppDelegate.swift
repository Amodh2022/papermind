import Flutter
import UIKit
import Vision
import os

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PaperMindNative") {
      PaperMindNative.register(with: registrar)
    }
  }
}

/// The native half of PaperMind's platform channel: on-device OCR with the
/// Vision framework and a device profile for the benchmark screen.
final class PaperMindNative: NSObject, FlutterPlugin {
  static let channelName = "dev.amodh.papermind/native"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(PaperMindNative(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "recognizeText":
      guard let args = call.arguments as? [String: Any], let path = args["path"] as? String, !path.isEmpty else {
        result(FlutterError(code: "bad_args", message: "Missing image path", details: nil))
        return
      }
      recognizeText(at: path, result: result)
    case "deviceProfile":
      result(deviceProfile())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func recognizeText(at path: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      guard let image = UIImage(contentsOfFile: path), let cgImage = image.cgImage else {
        DispatchQueue.main.async {
          result(FlutterError(code: "image_unreadable", message: "Could not read the image", details: nil))
        }
        return
      }
      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      if #available(iOS 16.0, *) {
        request.automaticallyDetectsLanguage = true
      }
      let handler = VNImageRequestHandler(
        cgImage: cgImage,
        orientation: CGImagePropertyOrientation(image.imageOrientation),
        options: [:]
      )
      do {
        try handler.perform([request])
        let lines = (request.results ?? [])
          // Vision's origin is bottom-left: sort top to bottom, then left to right.
          .sorted { a, b in
            abs(a.boundingBox.midY - b.boundingBox.midY) > 0.01
              ? a.boundingBox.midY > b.boundingBox.midY
              : a.boundingBox.minX < b.boundingBox.minX
          }
          .compactMap { $0.topCandidates(1).first?.string }
        DispatchQueue.main.async { result(lines.joined(separator: "\n")) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "ocr_failed", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func deviceProfile() -> [String: Any] {
    var system = utsname()
    uname(&system)
    let machine = withUnsafePointer(to: &system.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
    }
    let info = ProcessInfo.processInfo
    let device = UIDevice.current
    return [
      "model": machine,
      "manufacturer": "Apple",
      "os": "\(device.systemName) \(device.systemVersion)",
      "cpuCores": info.activeProcessorCount,
      "totalRamBytes": Int(clamping: info.physicalMemory),
      "availableRamBytes": Int(clamping: os_proc_available_memory()),
      "thermalState": thermalState(info.thermalState),
      "lowPowerMode": info.isLowPowerModeEnabled,
    ]
  }

  private func thermalState(_ state: ProcessInfo.ThermalState) -> String {
    switch state {
    case .nominal: return "nominal"
    case .fair: return "fair"
    case .serious: return "serious"
    case .critical: return "critical"
    @unknown default: return "nominal"
    }
  }
}

extension CGImagePropertyOrientation {
  init(_ orientation: UIImage.Orientation) {
    switch orientation {
    case .up: self = .up
    case .upMirrored: self = .upMirrored
    case .down: self = .down
    case .downMirrored: self = .downMirrored
    case .left: self = .left
    case .leftMirrored: self = .leftMirrored
    case .right: self = .right
    case .rightMirrored: self = .rightMirrored
    @unknown default: self = .up
    }
  }
}
