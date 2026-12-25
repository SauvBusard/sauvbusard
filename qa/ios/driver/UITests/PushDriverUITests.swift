import XCTest

final class PushDriverUITests: XCTestCase {
  private let dir = ProcessInfo.processInfo.environment["PUSHSIM_DIR"] ?? "/tmp/pushsim"
  private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  private func path(_ name: String) -> String { "\(dir)/\(name)" }

  private func exists(_ name: String) -> Bool {
    FileManager.default.fileExists(atPath: path(name))
  }

  private func write(_ name: String, _ text: String) {
    try? text.write(toFile: path(name), atomically: true, encoding: .utf8)
  }

  private func log(_ line: String) {
    print("PUSHDRV \(line)")
    let entry = "\(Date()) \(line)\n"
    if let handle = FileHandle(forWritingAtPath: path("watcher.log")) {
      handle.seekToEndOfFile()
      handle.write(Data(entry.utf8))
      handle.closeFile()
    } else {
      write("watcher.log", entry)
    }
  }

  private func tap(_ frame: CGRect) {
    springboard.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
      .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
  }

  private func answerAlert() {
    let alert = springboard.alerts.firstMatch
    guard alert.exists, let alertSnapshot = try? alert.snapshot() else { return }
    let allow = alert.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch
    guard allow.exists, let snapshot = try? allow.snapshot() else { return }
    log("alert \"\(alertSnapshot.label)\" tapping \"\(snapshot.label)\"")
    tap(snapshot.frame)
  }

  private func serveBanner() {
    guard exists("banner-request"),
      let request = try? String(contentsOfFile: path("banner-request"), encoding: .utf8)
    else { return }
    try? FileManager.default.removeItem(atPath: path("banner-request"))
    let lines = request.components(separatedBy: "\n")
    let needle = lines[0]
    let shot = lines.count > 1 ? lines[1] : ""
    write("banner-seen", needle)
    log("banner wait \"\(needle)\"")
    let banner = springboard.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS %@", needle)).firstMatch
    let found = banner.waitForExistence(timeout: 12)
    let png = XCUIScreen.main.screenshot().pngRepresentation
    if !shot.isEmpty { try? png.write(to: URL(fileURLWithPath: shot)) }
    if found, let snapshot = try? banner.snapshot() {
      log("banner found label \"\(snapshot.label)\" frame \(snapshot.frame)")
      tap(snapshot.frame)
      write("banner-result", "tapped")
    } else {
      log("banner not found, hierarchy:\n\(springboard.debugDescription)")
      write("banner-result", "not-found")
    }
  }

  func testDrive() {
    continueAfterFailure = true
    write("watcher-ready", "ready")
    log("ready")
    let deadline = Date().addingTimeInterval(2100)
    while Date() < deadline && !exists("stop") {
      if !exists("watch-go") {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "idle")], timeout: 1)
        continue
      }
      answerAlert()
      serveBanner()
      _ = springboard.alerts.firstMatch.waitForExistence(timeout: 1)
    }
    log("stopped")
  }
}
