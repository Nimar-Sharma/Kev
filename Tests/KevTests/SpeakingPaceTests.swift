import Testing
@testable import Kev

struct SpeakingPaceTests {
    private let sentence = "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen"

    @Test func measuresSpeechAfterWaitingToBegin() {
        var pace = SpeakingPace()
        pace.beginCapture(at: 0)
        #expect(pace.wordsPerMinute(at: 100) == nil)
        pace.update(transcript: sentence,
                    segments: [.init(text: sentence, timestamp: 100, duration: 6)], at: 106)
        #expect(pace.wordsPerMinute(at: 106) == 150)
    }

    @Test func replacesPartialResultsInsteadOfCountingThemAgain() {
        var pace = SpeakingPace()
        pace.beginCapture(at: 0)
        let segments = [SpeakingPace.Segment(text: sentence, timestamp: 0, duration: 6)]
        pace.update(transcript: sentence, segments: segments, at: 6)
        pace.update(transcript: sentence, segments: segments, at: 6)
        #expect(pace.wordsPerMinute(at: 6) == 150)
        let corrected = "one two three four five six seven eight nine ten"
        pace.update(transcript: corrected,
                    segments: [.init(text: corrected, timestamp: 0, duration: 6)], at: 6)
        #expect(pace.wordsPerMinute(at: 6) == 100)
    }

    @Test func keepsPaceAcrossCapturesAndFallsDuringPauses() {
        var pace = SpeakingPace()
        pace.beginCapture(at: 0)
        pace.update(transcript: sentence,
                    segments: [.init(text: sentence, timestamp: 0, duration: 6)], at: 6)
        pace.beginCapture(at: 6)
        pace.update(transcript: sentence,
                    segments: [.init(text: sentence, timestamp: 0, duration: 4)], at: 10)
        #expect(pace.wordsPerMinute(at: 10) == 180)
        #expect(pace.wordsPerMinute(at: 21) == 60)
        #expect(pace.wordsPerMinute(at: 26) == 0)
    }

    @Test func handlesUntimedResultsAndCountsContractionsAsOneWord() {
        var pace = SpeakingPace()
        pace.beginCapture(at: 0)
        let speech = "I can’t wait to share this with everyone."
        pace.update(transcript: speech, segments: [], at: 10)
        #expect(pace.wordsPerMinute(at: 12) == nil)
        #expect(pace.wordsPerMinute(at: 13) == 160)
        pace.update(transcript: speech, segments: [], at: 13)
        #expect(pace.wordsPerMinute(at: 13) == 160)
        pace.update(transcript: speech,
                    segments: [.init(text: speech, timestamp: 8, duration: 2)], at: 13)
        #expect(pace.wordsPerMinute(at: 13) == 96)
    }

    @Test func classifiesPaceAgainstTheCustomTarget() {
        #expect(SpeakingPace.level(for: nil, target: 150) == nil)
        #expect(SpeakingPace.level(for: 0, target: 150) == nil)
        #expect(SpeakingPace.level(for: 100, target: 0) == nil)
        #expect(SpeakingPace.level(for: 134, target: 150) == .slow)
        #expect(SpeakingPace.level(for: 135, target: 150) == .onTarget)
        #expect(SpeakingPace.level(for: 165, target: 150) == .onTarget)
        #expect(SpeakingPace.level(for: 166, target: 150) == .fast)
        #expect(SpeakingPace.level(for: 125, target: 100) == .fast)
        #expect(SpeakingPace.level(for: 126, target: 100) == .tooFast)
    }

    @Test func paceChangesKeepTheSameCaptionLines() {
        let normal = CaptionPage(notes: sentence, position: 3, wordLimit: 8, fontSize: 32)
        let fast = CaptionPage(notes: sentence, position: 3, wordLimit: 8, fontSize: 32, pace: .fast)
        #expect(normal?.lines == fast?.lines)
        #expect(normal != fast)
        #expect(normal?.pace == nil)
        #expect(fast?.pace == .fast)
    }
}
