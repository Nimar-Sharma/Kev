import Foundation

enum DecisionMode: String, CaseIterable, Identifiable {
    case speech = "Speech Framework"
    case model = "Decision Model"
    var id: Self { self }
}

/// Progress belongs to a single slide. Restarting speech capture keeps the
/// previous transcript, whereas selecting another slide starts a new session.
struct PresentationSession {
    let slide: Slide?
    private(set) var follower = NotesFollower()
    private(set) var transcript = ""
    private var previousSpeech = ""
    var triggered = false
    var lastChecked = ""

    init(slide: Slide?) {
        self.slide = slide
    }

    var progress: NotesFollower.Progress { follower.progress }
    var wordCount: Int { NotesFollower.words(slide?.notes ?? "").count }

    mutating func resumeAfterCapture() {
        previousSpeech = transcript
    }

    mutating func update(_ text: String, lookAhead: Int) {
        guard let slide, !triggered else { return }
        transcript = previousSpeech.isEmpty ? text : previousSpeech + " " + text
        follower.update(notes: slide.notes, transcript: transcript, lookAhead: lookAhead)
    }

    var needsModelCheck: Bool {
        !triggered && transcript != lastChecked && NotesFollower.words(transcript).count >= min(4, wordCount)
    }
}
