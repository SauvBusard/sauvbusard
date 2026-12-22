import AVFoundation
import CoreGraphics

struct MediaError: Error {
  let code: String
  let message: String

  init(_ code: String, _ message: String) {
    self.code = code
    self.message = message
  }
}

func fileURL(_ value: Any?) throws -> URL {
  guard let path = value as? String, !path.isEmpty else {
    throw MediaError("unsupportedInput", "Chemin manquant")
  }
  if path.hasPrefix("file://"), let url = URL(string: path) {
    return url
  }
  return URL(fileURLWithPath: path)
}

func intArg(_ value: Any?) throws -> Int {
  guard let number = value as? NSNumber else {
    throw MediaError("unsupportedInput", "Paramètre manquant")
  }
  return number.intValue
}

struct TranscodeRequest {
  let source: URL
  let output: URL
  let startMs: Int
  let durationMs: Int
  let width: Int
  let height: Int
  let frameRate: Int
  let bitrateBps: Int
  let keyFrameIntervalS: Int

  init(_ args: [String: Any]) throws {
    source = try fileURL(args["source"])
    output = try fileURL(args["output"])
    startMs = try intArg(args["startMs"])
    durationMs = try intArg(args["durationMs"])
    width = try intArg(args["width"])
    height = try intArg(args["height"])
    frameRate = try intArg(args["frameRate"])
    bitrateBps = try intArg(args["bitrateBps"])
    keyFrameIntervalS = try intArg(args["keyFrameIntervalS"])
  }
}

final class VideoTranscoder {
  private let lock = NSLock()
  private var busy = false
  private var cancelled = false
  private var reader: AVAssetReader?

  func probe(_ url: URL) async throws -> [String: Any] {
    let asset = AVURLAsset(url: url)
    let track = try await videoTrack(asset)
    let (size, transform, frameRate, characteristics, decodable) = try await track.load(
      .naturalSize, .preferredTransform, .nominalFrameRate, .mediaCharacteristics, .isDecodable)
    guard decodable else {
      throw MediaError("unsupportedInput", "Codec vidéo non pris en charge par l'appareil")
    }
    let duration = try await asset.load(.duration)
    let audio = try await asset.loadTracks(withMediaType: .audio)
    let display = size.applying(transform)
    let degrees = Int((atan2(transform.b, transform.a) * 180 / .pi).rounded())
    return [
      "durationMs": Int((duration.seconds * 1000).rounded()),
      "width": Int(abs(display.width).rounded()),
      "height": Int(abs(display.height).rounded()),
      "rotation": (degrees + 360) % 360,
      "frameRate": Double(frameRate),
      "isHdr": characteristics.contains(.containsHDRVideo),
      "hasAudio": !audio.isEmpty,
    ]
  }

  func transcode(_ request: TranscodeRequest, progress: @escaping (Double) -> Void) async throws
    -> [String: Any]
  {
    try begin()
    defer { end() }
    guard request.durationMs <= 30500 else {
      throw MediaError("tooLong", "\(request.durationMs) ms")
    }
    guard request.durationMs >= 1000 else {
      throw MediaError("tooShort", "\(request.durationMs) ms")
    }
    let asset = AVURLAsset(url: request.source)
    let track = try await videoTrack(asset)
    let (size, transform, decodable) = try await track.load(
      .naturalSize, .preferredTransform, .isDecodable)
    guard decodable else {
      throw MediaError("unsupportedInput", "Codec vidéo non pris en charge par l'appareil")
    }
    let assetDuration = try await asset.load(.duration)
    let start = CMTime(value: CMTimeValue(request.startMs), timescale: 1000)
    let duration = CMTime(value: CMTimeValue(request.durationMs), timescale: 1000)

    let fileManager = FileManager.default
    try? fileManager.removeItem(at: request.output)
    try fileManager.createDirectory(
      at: request.output.deletingLastPathComponent(), withIntermediateDirectories: true)

    // The BT.709 colour properties make the compositor tone-map HDR (HLG, PQ, Dolby Vision) to SDR.
    let composition = AVMutableVideoComposition()
    composition.renderSize = CGSize(width: request.width, height: request.height)
    composition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(request.frameRate))
    composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
    composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
    composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
    let display = size.applying(transform)
    let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
    layer.setTransform(
      transform.concatenating(
        CGAffineTransform(
          scaleX: CGFloat(request.width) / abs(display.width),
          y: CGFloat(request.height) / abs(display.height))), at: .zero)
    let instruction = AVMutableVideoCompositionInstruction()
    instruction.timeRange = CMTimeRange(start: .zero, duration: assetDuration)
    instruction.layerInstructions = [layer]
    composition.instructions = [instruction]

    let reader = try AVAssetReader(asset: asset)
    reader.timeRange = CMTimeRange(start: start, duration: duration)
    let output = AVAssetReaderVideoCompositionOutput(
      videoTracks: [track],
      videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    output.videoComposition = composition
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else {
      throw MediaError("unsupportedInput", "Lecture de la vidéo impossible")
    }
    reader.add(output)

    let colour = [
      AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
      AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
      AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ]
    let compression: [String: Any] = [
      AVVideoAverageBitRateKey: request.bitrateBps,
      AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
      AVVideoMaxKeyFrameIntervalKey: request.frameRate * request.keyFrameIntervalS,
      AVVideoMaxKeyFrameIntervalDurationKey: request.keyFrameIntervalS,
      AVVideoExpectedSourceFrameRateKey: request.frameRate,
    ]
    let writer = try AVAssetWriter(outputURL: request.output, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    writer.metadata = []
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: request.width,
        AVVideoHeightKey: request.height,
        AVVideoColorPropertiesKey: colour,
        AVVideoCompressionPropertiesKey: compression,
      ])
    input.expectsMediaDataInRealTime = false
    guard writer.canAdd(input) else {
      throw MediaError("encoderFailed", "Encodeur H.264 indisponible")
    }
    writer.add(input)

    guard reader.startReading() else {
      throw MediaError("unsupportedInput", reader.error?.localizedDescription ?? "Lecture impossible")
    }
    guard writer.startWriting() else {
      reader.cancelReading()
      throw MediaError("encoderFailed", writer.error?.localizedDescription ?? "Écriture impossible")
    }
    writer.startSession(atSourceTime: .zero)
    setReader(reader)

    let queue = DispatchQueue(label: "org.sauvbusard.busard_media.transcode")
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      var done = false
      input.requestMediaDataWhenReady(on: queue) {
        while !done && input.isReadyForMoreMediaData {
          guard !self.isCancelled, reader.status == .reading,
            let sample = output.copyNextSampleBuffer(),
            let shifted = retimed(sample, by: start), input.append(shifted)
          else {
            done = true
            input.markAsFinished()
            continuation.resume()
            return
          }
          let elapsed = CMSampleBufferGetPresentationTimeStamp(shifted).seconds
          progress(min(1, max(0, elapsed / duration.seconds)))
        }
      }
    }
    setReader(nil)

    if isCancelled {
      reader.cancelReading()
      writer.cancelWriting()
      try? fileManager.removeItem(at: request.output)
      throw MediaError("cancelled", "Transcodage annulé")
    }
    if reader.status == .failed {
      writer.cancelWriting()
      try? fileManager.removeItem(at: request.output)
      throw MediaError("unsupportedInput", reader.error?.localizedDescription ?? "Lecture impossible")
    }
    await writer.finishWriting()
    guard writer.status == .completed else {
      try? fileManager.removeItem(at: request.output)
      throw MediaError("encoderFailed", writer.error?.localizedDescription ?? "Écriture impossible")
    }
    let bytes = try request.output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    let result = try await probe(request.output)
    return [
      "path": request.output.path,
      "bytes": bytes,
      "durationMs": result["durationMs"]!,
      "width": result["width"]!,
      "height": result["height"]!,
    ]
  }

  func cancel() {
    lock.lock()
    cancelled = busy
    let current = reader
    lock.unlock()
    current?.cancelReading()
  }

  func frame(_ url: URL, atMs: Int, width: Int, height: Int) async throws -> Data {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.appliesPreferredTrackTransform = true
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    generator.maximumSize = CGSize(width: width, height: height)
    let time = CMTime(value: CMTimeValue(atMs), timescale: 1000)
    let image: CGImage
    if #available(iOS 16, *) {
      image = try await generator.image(at: time).image
    } else {
      image = try generator.copyCGImage(at: time, actualTime: nil)
    }
    var data = Data(count: width * height * 4)
    let drawn = data.withUnsafeMutableBytes { raw -> Bool in
      guard
        let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
          data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: space,
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
      else { return false }
      context.interpolationQuality = .high
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else {
      throw MediaError("encoderFailed", "Image de l'affiche impossible à dessiner")
    }
    for i in stride(from: 3, to: data.count, by: 4) {
      data[i] = 255
    }
    return data
  }

  private var isCancelled: Bool {
    lock.lock()
    defer { lock.unlock() }
    return cancelled
  }

  private func begin() throws {
    lock.lock()
    defer { lock.unlock() }
    guard !busy else {
      throw MediaError("busy", "Un transcodage est déjà en cours")
    }
    busy = true
    cancelled = false
  }

  private func end() {
    lock.lock()
    busy = false
    reader = nil
    lock.unlock()
  }

  private func setReader(_ value: AVAssetReader?) {
    lock.lock()
    reader = value
    lock.unlock()
  }

  private func videoTrack(_ asset: AVURLAsset) async throws -> AVAssetTrack {
    guard let track = try await asset.loadTracks(withMediaType: .video).first else {
      throw MediaError("unsupportedInput", "Aucune piste vidéo")
    }
    return track
  }
}

private func retimed(_ sample: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
  var count: CMItemCount = 0
  CMSampleBufferGetSampleTimingInfoArray(
    sample, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
  var timing = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
  CMSampleBufferGetSampleTimingInfoArray(
    sample, entryCount: count, arrayToFill: &timing, entriesNeededOut: &count)
  for i in timing.indices {
    timing[i].presentationTimeStamp = CMTimeSubtract(timing[i].presentationTimeStamp, offset)
    if timing[i].decodeTimeStamp.isValid {
      timing[i].decodeTimeStamp = CMTimeSubtract(timing[i].decodeTimeStamp, offset)
    }
  }
  var copy: CMSampleBuffer?
  CMSampleBufferCreateCopyWithNewTiming(
    allocator: kCFAllocatorDefault, sampleBuffer: sample, sampleTimingEntryCount: count,
    sampleTimingArray: &timing, sampleBufferOut: &copy)
  return copy
}
