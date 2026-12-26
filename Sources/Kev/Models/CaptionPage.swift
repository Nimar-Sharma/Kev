import Foundation

enum PresenterNotesVisibility: String, CaseIterable, Identifiable {
    case off = "Off"
    case slideshow = "Slideshow only"
    case always = "Always while listening"

    var id: Self { self }

    func shows(playing: Bool) -> Bool {
        self == .always || (self == .slideshow && playing)
    }
}

struct CaptionPage: Equatable {
    struct Line: Equatable, Identifiable {
        let id: Int
        let text: String
    }

    let lines: [Line]
    let rowCount: Int
    let fontSize: Int
    let pace: SpeakingPace.Level?

    init?(notes: String?, position: Int, wordLimit: Int, fontSize: Int, pace: SpeakingPace.Level? = nil) {
        guard let notes else { return nil }
        let words = notes.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty, wordLimit > 0 else { return nil }

        // Speech alignment splits contractions. Map its cursor to display words so
        // the caption can keep punctuation and contractions intact.
        var remaining = position
        guard let active = words.firstIndex(where: { word in
            remaining -= NotesFollower.noteWords(String(word)).count
            return remaining < 0
        }) else { return nil }
        rowCount = wordLimit == 1 ? 1 : 2
        let wordsPerLine = wordLimit / rowCount
        let firstLine = active / wordsPerLine * wordsPerLine
        lines = (0..<rowCount).compactMap { row in
            let start = firstLine + row * wordsPerLine
            guard start < words.count else { return nil }
            let text = words.dropFirst(start).prefix(wordsPerLine).joined(separator: " ")
            return Line(id: start, text: text)
        }
        self.fontSize = fontSize
        self.pace = pace
    }
}
