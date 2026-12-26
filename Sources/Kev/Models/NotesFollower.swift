struct NotesFollower {
    private static let negations: Set<String> = ["no", "not", "never", "cannot", "without", "neither", "nor",
                                                "dont", "cant", "wont", "isnt", "didnt", "t"]

    static func words(_ text: String) -> [String] {
        noteWords(text).map { $0.lowercased() }
    }

    struct Progress {
        var matched: Set<Int> = []
        var nextWord = 0
        var finished = false
        fileprivate var endingNegated = false
    }

    static func noteWords(_ text: String) -> [Substring] {
        text.split { !$0.isLetter && !$0.isNumber }
    }

    private(set) var progress = Progress()
    private var previousWords: [String] = []
    private var recovery: (anchor: Progress, prefix: ArraySlice<String>, heard: [String])?

    mutating func update(notes: String, transcript: String, lookAhead: Int) {
        let script = Self.words(notes)
        let said = Self.words(transcript)
        let direct = Self.align(script, said, lookAhead: lookAhead)
        if direct.nextWord >= progress.nextWord {
            progress = direct
            recovery = nil
        } else {
            // A revised hypothesis may lose earlier audio. Preserve the last position
            // and consider only the part of the hypothesis after its unchanged prefix.
            if recovery.map({ !said.starts(with: $0.prefix) }) ?? true {
                let shared = zip(previousWords, said).prefix { $0 == $1 }.count
                recovery = (progress, said.prefix(shared), previousWords)
            }
            if let recovery {
                let tail = said.dropFirst(recovery.prefix.count)
                // A replacement can replay the end of the old hypothesis.
                let maxOverlap = min(tail.count, recovery.heard.count)
                let overlap = stride(from: maxOverlap, to: 0, by: -1).first {
                    recovery.heard.suffix($0).elementsEqual(tail.prefix($0))
                } ?? 0
                let resumed = Self.align(script, Array(tail.dropFirst(overlap)),
                                         lookAhead: lookAhead, from: recovery.anchor)
                if resumed.nextWord >= progress.nextWord {
                    progress = resumed
                } else {
                    progress.finished = false
                }
            }
        }
        previousWords = said
    }

    private static func align(
        _ script: [String], _ said: [String], lookAhead: Int, from start: Progress = Progress()
    ) -> Progress {
        var progress = start
        var endingNegated = start.endingNegated
        var consumedThrough = -1

        for (offset, word) in said.enumerated() {
            guard offset > consumedThrough else { continue }
            let next = progress.nextWord
            guard next < script.count else { break }
            if script[next] == "cannot", word == "can", offset + 1 < said.count,
               ["not", "t"].contains(said[offset + 1]) {
                progress.matched.insert(next)
                progress.nextWord += 1
                consumedThrough = offset + 1
                continue
            }
            if wordMatches(script[next], word) {
                progress.matched.insert(next)
                progress.nextWord += 1
                continue
            }

            let limit = min(next + lookAhead, script.count - 2)
            var anchor: (first: Int, second: Int, heard: Int)?
            if next < limit, offset + 1 < said.count, !negations.contains(word) {
                for position in (next + 1)...limit where wordMatches(script[position], word) {
                    let endingStart = max(next, script.count - 8)
                    if endingStart < position, script[endingStart..<position].contains(where: negations.contains) {
                        break
                    }
                    if let match = confirmation(script, said, after: position, heardAt: offset) {
                        anchor = (position, match.note, match.heard)
                        break
                    }
                }
            }
            if let anchor {
                progress.matched.insert(anchor.first)
                progress.matched.insert(anchor.second)
                progress.nextWord = anchor.second + 1
                consumedThrough = anchor.heard
            } else if negations.contains(word), next >= script.count - 8 {
                endingNegated = true
            }
        }

        progress.endingNegated = endingNegated
        progress.finished = start.nextWord < script.count && progress.nextWord == script.count
            && progress.matched.count >= (script.count + 1) / 2 && !endingNegated
        return progress
    }

    // Confirm a move with a second word, allowing one filler or misheard word between matches.
    private static func confirmation(
        _ script: [String], _ said: [String], after note: Int, heardAt heard: Int
    ) -> (note: Int, heard: Int)? {
        for (noteGap, heardGap) in [(1, 1), (1, 2), (2, 1), (2, 2)] {
            let nextNote = note + noteGap
            let nextHeard = heard + heardGap
            guard nextNote < script.count, nextHeard < said.count,
                  !script[(note + 1)..<nextNote].contains(where: negations.contains),
                  !said[(heard + 1)..<nextHeard].contains(where: negations.contains) else { continue }
            if wordMatches(script[nextNote], said[nextHeard]) { return (nextNote, nextHeard) }
        }
        return nil
    }

    private static func wordMatches(_ expected: String, _ heard: String) -> Bool {
        expected == heard || (min(expected.count, heard.count) >= 5
            && !negations.contains(expected) && !negations.contains(heard)
            && oneSpellingEdit(expected, heard))
    }

    private static func oneSpellingEdit(_ first: String, _ second: String) -> Bool {
        let a = Array(first)
        let b = Array(second)
        guard min(a.count, b.count) >= 4, abs(a.count - b.count) <= 1 else { return false }
        let prefix = zip(a, b).prefix { $0 == $1 }.count
        if a.count == b.count {
            return a.dropFirst(prefix + 1).elementsEqual(b.dropFirst(prefix + 1))
        }
        let longer = a.count > b.count ? a : b
        let shorter = a.count > b.count ? b : a
        return longer.dropFirst(prefix + 1).elementsEqual(shorter.dropFirst(prefix))
    }
}
