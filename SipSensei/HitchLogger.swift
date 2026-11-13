import QuartzCore
import UIKit

// TEMPORARY (13 Nov 2026): finds the occasional lag on Today. REMOVE BEFORE THE
// HAND-IN: delete this file and every `HitchLog.mark` line (grep "HitchLog").
//
// Debug builds only. A display link notices every stretch of dropped frames
// (slow main-thread work drops frames too) and writes one line per stretch to
// Documents/hitches.txt, which the Files app shows under On My iPhone › SipSensei:
//   time · how long the screen froze · frames lost · tab · what happened just before

/// Call sites stay one line; does nothing in release builds.
enum HitchLog {
    static func mark(_ event: @autoclosure () -> String) {
        #if DEBUG
        HitchLogger.shared.mark(event())
        #endif
    }

    static func tab(_ name: String) {
        #if DEBUG
        HitchLogger.shared.tab = name
        HitchLogger.shared.mark("tab \(name)")
        #endif
    }

    /// Runs only while the app is in front.
    static func setActive(_ active: Bool) {
        #if DEBUG
        if active { HitchLogger.shared.start() } else { HitchLogger.shared.stop() }
        #endif
    }
}

#if DEBUG
@MainActor
final class HitchLogger: NSObject {
    static let shared = HitchLogger()

    var tab = "today"
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var events: [(time: CFTimeInterval, text: String)] = []
    private let writer = DispatchQueue(label: "HitchLogger", qos: .utility)
    private let file = URL.documentsDirectory.appending(path: "hitches.txt")
    /// A freeze this long is noticeable; shorter dips are left out so the file stays readable.
    private let minimumGap: CFTimeInterval = 0.05

    func start() {
        guard link == nil, !AppEnvironment.isUITest else { return }
        lastFrame = 0
        let link = CADisplayLink(target: self, selector: #selector(frame))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func mark(_ event: String) {
        events.append((CACurrentMediaTime(), event))
        if events.count > 8 { events.removeFirst(events.count - 8) }
    }

    @objc private func frame(_ link: CADisplayLink) {
        defer { lastFrame = link.timestamp }
        guard lastFrame > 0 else { return }
        let frameLength = max(link.targetTimestamp - link.timestamp, 1.0 / 120)
        let gap = link.timestamp - lastFrame
        guard gap >= minimumGap, gap > 2 * frameLength else { return }

        let now = CACurrentMediaTime()
        let before = events.filter { now - $0.time < 2 }
            .map { "\($0.text) (\(Int(((now - $0.time) * 1000).rounded())) ms ago)" }
        let line = [Date.now.formatted(date: .numeric, time: .standard),
                    "\(Int((gap * 1000).rounded())) ms",
                    "\(Int((gap / frameLength).rounded()) - 1) frames lost",
                    tab,
                    before.isEmpty ? "–" : before.joined(separator: ", ")].joined(separator: " · ") + "\n"
        let file = self.file
        writer.async {
            guard let data = line.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: file) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: file)
            }
        }
    }
}
#endif
