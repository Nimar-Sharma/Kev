import Foundation

struct SpeakingPace {
    struct Segment: Sendable {
        let text: String
        let timestamp: TimeInterval
        let duration: TimeInterval
    }

    enum Level: String {
        case slow = "Below target"
        case onTarget = "On target"
        case fast = "A little fast"
        case tooFast = "Too fast"
    }

    private var previousWords: [TimeInterval] = []
    private var captureWords: [TimeInterval] = []
    private var captureStartedAt: TimeInterval = 0
    private var firstWordAt: TimeInterval?
    private static let window: TimeInterval = 15

    mutating func beginCapture(at time: TimeInterval) {
        previousWords = (previousWords + captureWords).filter { $0 > time - Self.window }
        captureWords = []
        captureStartedAt = time
    }

    mutating func update(transcript: String, segments: [Segment], at time: TimeInterval) {
        let wordCount = Self.wordCount(transcript)
        guard wordCount > 0 else { return }
        let timedSegments = segments.filter { Self.wordCount($0.text) > 0 }
        if !timedSegments.isEmpty, timedSegments.allSatisfy({
            $0.timestamp.isFinite && $0.timestamp >= 0 && $0.duration.isFinite && $0.duration > 0
        }) {
            // Replace this capture's hypothesis so corrections and repeated partial
            // results cannot count the same audio twice.
            captureWords = timedSegments.flatMap { segment in
                let count = Self.wordCount(segment.text)
                return (1...count).map {
                    min(time, captureStartedAt + segment.timestamp + segment.duration * Double($0) / Double(count))
                }
            }
            let start = min(time, captureStartedAt + timedSegments[0].timestamp)
            firstWordAt = min(firstWordAt ?? start, start)
        } else {
            // Some provisional results have no timing yet. Retain the arrival time
            // of existing words until the recognizer supplies audio timestamps.
            captureWords = Array(captureWords.prefix(wordCount))
            captureWords.append(contentsOf: repeatElement(time, count: max(0, wordCount - captureWords.count)))
            if firstWordAt == nil { firstWordAt = time }
        }
    }

    func wordsPerMinute(at time: TimeInterval) -> Int? {
        guard let firstWordAt, time - firstWordAt >= 3 else { return nil }
        let elapsed = min(Self.window, time - firstWordAt)
        let cutoff = time - Self.window
        let count = (previousWords + captureWords).filter { $0 > cutoff && $0 <= time }.count
        return Int((Double(count) * 60 / elapsed).rounded())
    }

    static func level(for wpm: Int?, target: Int) -> Level? {
        guard let wpm, wpm > 0, target > 0 else { return nil }
        let ratio = Double(wpm) / Double(target)
        if ratio > 1.25 { return .tooFast }
        if ratio > 1.10 { return .fast }
        if ratio < 0.90 { return .slow }
        return .onTarget
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).filter {
            $0.contains { $0.isLetter || $0.isNumber }
        }.count
    }
}
