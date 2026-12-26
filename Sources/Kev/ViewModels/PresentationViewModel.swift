import Foundation
import Observation

@MainActor
@Observable
final class PresentationViewModel {
    var mode = DecisionMode.speech
    var rehearsal = false
    var lookAhead = 5
    var settings: PresentationSettings {
        didSet {
            preferences.save(settings)
            updateOverlay()
        }
    }

    private(set) var status = "Open your deck in Keynote, then click Start listening. You can practice in the editor or play the slideshow."
    private(set) var liveWPM: Int?
    private var session = PresentationSession(slide: nil)
    var progress: NotesFollower.Progress { session.progress }
    var followedWords: Int { progress.nextWord }
    var totalWords: Int { session.wordCount }
    var notes: String? { session.slide?.notes }
    var documentName: String? { session.slide?.documentName }
    var slideIdentity: String? { session.slide.map { "\($0.document):\($0.number)" } }
    var running: Bool { monitor != nil }
    var canTestAdvance: Bool { running && session.slide != nil && !rehearsal && advanceDeadline == nil }

    private let keynote: any KeynoteControlling
    private let speech: any SpeechCapturing
    private let endingModel: any EndingEvaluating
    private let preferences: PresentationPreferences
    private let showCaption: @MainActor (CaptionPage?) -> Void
    private var monitor: Task<Void, Never>?
    private var judging: Task<Void, Never>?
    private var captureID: UUID?
    private var speakingPace = SpeakingPace()
    private var advanceDeadline: ContinuousClock.Instant?

    init(keynote: any KeynoteControlling, speech: any SpeechCapturing,
         endingModel: any EndingEvaluating, preferences: PresentationPreferences,
         showCaption: @escaping @MainActor (CaptionPage?) -> Void) {
        self.keynote = keynote
        self.speech = speech
        self.endingModel = endingModel
        self.preferences = preferences
        self.settings = preferences.load()
        self.showCaption = showCaption
    }

    func toggle() {
        if running {
            stop("Listening stopped.")
            return
        }
        guard mode != .model || endingModel.isAvailable else {
            status = "Enable Apple Intelligence in System Settings, or use Speech Framework."
            return
        }
        status = "Checking permissions…"
        monitor = Task { [weak self, speech] in
            let allowed = await speech.requestAccess()
            guard !Task.isCancelled else { return }
            guard allowed else {
                self?.stop("Allow speech recognition and microphone access in System Settings.")
                return
            }
            do {
                while !Task.isCancelled {
                    guard let self else { return }
                    try self.refreshSlide()
                    try await Task.sleep(for: .milliseconds(350))
                }
            } catch {
                if !Task.isCancelled { self?.stop(error.localizedDescription) }
            }
        }
    }

    private func refreshSlide() throws {
        let current = try keynote.slide()
        if current != session.slide {
            clearRecognition()
            session = PresentationSession(slide: current)
            if let current {
                if session.wordCount == 0 {
                    status = "Slide \(current.number) has no presenter notes."
                } else {
                    status = advanceDeadline != nil
                        ? "Advanced to slide \(current.number). Listening…"
                        : "Slide \(current.number) · Listening"
                    try listen(to: current)
                }
            }
            advanceDeadline = nil
        }
        if let deadline = advanceDeadline, .now >= deadline, let current {
            advanceDeadline = nil
            status = current.playing
                ? "Keynote is still on slide \(current.number). If an animation played, finish the remaining builds."
                : "Keynote stayed on slide \(current.number). Try Test next slide."
        }
        if current == nil {
            status = keynote.isOpen
                ? "Open a deck and select a slide in Keynote."
                : "Waiting for Keynote. Open a deck to begin."
        }
        refreshPace()
    }

    private func listen(to slide: Slide) throws {
        let id = UUID()
        captureID = id
        speakingPace.beginCapture(at: ProcessInfo.processInfo.systemUptime)
        try speech.start(notes: slide.notes) { [weak self] event in
            // Recognition callbacks can arrive after the slide or capture has changed.
            guard let self, captureID == id else { return }
            switch event {
            case let .transcript(text, segments):
                speakingPace.update(transcript: text, segments: segments, at: ProcessInfo.processInfo.systemUptime)
                session.update(text, lookAhead: lookAhead)
                refreshPace()
                checkEnding()
            case .restart:
                session.resumeAfterCapture()
                stopCapture()
                do { try listen(to: slide) } catch { stop(error.localizedDescription) }
            case .failure(let message):
                stop("Speech recognition stopped. \(message)")
            }
        }
    }

    private func checkEnding() {
        guard let slide = session.slide, !session.triggered, judging == nil else { return }
        switch mode {
        case .speech:
            guard progress.finished else { return }
            judging = Task {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                judging = nil
                if progress.finished { complete(slide) }
            }
        case .model:
            guard session.needsModelCheck else { return }
            let text = session.transcript
            session.lastChecked = text
            judging = Task {
                do {
                    try await Task.sleep(for: .milliseconds(450))
                    guard !Task.isCancelled else { return }
                    if text != session.transcript {
                        judging = nil
                        checkEnding()
                        return
                    }
                    status = "Decision Model is checking slide \(slide.number)’s ending…"
                    let finished = try await endingModel.matches(notes: slide.notes, transcript: text)
                    // A cancelled model request may still return after the next slide starts.
                    guard !Task.isCancelled else { return }
                    judging = nil
                    if finished, NotesFollower.words(text) == NotesFollower.words(session.transcript) {
                        complete(slide)
                    } else {
                        status = "Listening on slide \(slide.number). Ending not confirmed yet."
                        if text != session.transcript { checkEnding() }
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    judging = nil
                    status = "Decision Model unavailable. \(error.localizedDescription)"
                }
            }
        }
    }

    func testAdvance() {
        guard canTestAdvance, let slide = session.slide else { return }
        complete(slide, manual: true)
    }

    private func complete(_ expected: Slide, manual: Bool = false) {
        guard manual || !session.triggered else { return }
        do {
            if rehearsal {
                guard try keynote.slide() == expected else { return }
                status = "Would advance from slide \(expected.number). Move to the next slide to continue."
            } else {
                switch try keynote.advance(from: expected) {
                case .slideChanged:
                    return
                case .sent:
                    advanceDeadline = .now.advanced(by: .seconds(2))
                    status = manual ? "Testing Keynote advance…" : "Ending matched. Advancing Keynote…"
                case .lastSlide:
                    status = "Finished the last slide."
                }
            }
            session.triggered = true
            clearRecognition()
        } catch {
            stop(error.localizedDescription)
        }
    }

    private func refreshPace() {
        liveWPM = captureID == nil ? nil : speakingPace.wordsPerMinute(at: ProcessInfo.processInfo.systemUptime)
        updateOverlay()
    }

    private func updateOverlay() {
        guard running, let slide = session.slide, settings.overlayVisibility.shows(playing: slide.playing) else {
            showCaption(nil)
            return
        }
        let pace = settings.paceFeedbackEnabled ? SpeakingPace.level(for: liveWPM, target: settings.targetWPM) : nil
        showCaption(CaptionPage(notes: slide.notes, position: followedWords,
                                wordLimit: settings.overlayWordLimit, fontSize: settings.overlayFontSize, pace: pace))
    }

    private func clearRecognition() {
        judging?.cancel()
        judging = nil
        stopCapture()
    }

    private func stopCapture() {
        captureID = nil
        speech.stop()
    }

    private func stop(_ message: String) {
        monitor?.cancel()
        monitor = nil
        clearRecognition()
        session = PresentationSession(slide: nil)
        speakingPace = SpeakingPace()
        liveWPM = nil
        updateOverlay()
        advanceDeadline = nil
        status = message
    }
}
