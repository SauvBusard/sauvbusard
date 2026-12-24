import Flutter
import UIKit

public final class BusardMediaPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private let transcoder = VideoTranscoder()
  private let images = ImageNormalizer()
  private var sink: FlutterEventSink?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = BusardMediaPlugin()
    let methods = FlutterMethodChannel(
      name: "org.sauvbusard.busard_media/video", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methods)
    let progress = FlutterEventChannel(
      name: "org.sauvbusard.busard_media/progress", binaryMessenger: registrar.messenger())
    progress.setStreamHandler(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "probe":
      run(result) { try await self.transcoder.probe(try fileURL(args["source"])) }
    case "frame":
      run(result) {
        let data = try await self.transcoder.frame(
          try fileURL(args["path"]), atMs: try intArg(args["atMs"]), width: try intArg(args["width"]),
          height: try intArg(args["height"]))
        return FlutterStandardTypedData(bytes: data)
      }
    case "normalizeImage":
      run(result) {
        try self.images.normalize(
          path: try fileURL(args["path"]).path, maxLongSide: try intArg(args["maxLongSide"]),
          quality: Double(try intArg(args["quality"])) / 100)
      }
    case "transcode":
      run(result) {
        try await self.transcoder.transcode(try TranscodeRequest(args)) { value in
          DispatchQueue.main.async { self.sink?(value) }
        }
      }
    case "deviceInfo":
      var system = utsname()
      uname(&system)
      let model = withUnsafePointer(to: &system.machine) {
        $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
      }
      let device = UIDevice.current
      result(["model": model, "os": "\(device.systemName) \(device.systemVersion)", "abis": ""])
    case "cancel":
      transcoder.cancel()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func run(_ result: @escaping FlutterResult, _ body: @escaping () async throws -> Any) {
    Task {
      let reply: Any
      do {
        reply = try await body()
      } catch let error as MediaError {
        reply = FlutterError(code: error.code, message: error.message, details: nil)
      } catch {
        reply = FlutterError(code: "encoderFailed", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(reply) }
    }
  }
}
