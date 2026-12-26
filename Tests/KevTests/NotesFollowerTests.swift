import Foundation
import Testing
@testable import Kev

struct NotesFollowerTests {
    @Test func recoversWhenAnExtraWordSeparatesTheMatchingWords() {
        let notes = "First we reviewed the draft development process and then discussed new ideas."
        let speech = "First we reviewed the draft and so then discussed new ideas."
        var follower = NotesFollower()
        follower.update(notes: notes, transcript: speech, lookAhead: 2)
        #expect(follower.progress.finished)
    }

    @Test func recognizesCannotWhenItIsContracted() {
        var follower = NotesFollower()
        follower.update(notes: "Could it help someone who cannot see?",
                        transcript: "Could it help someone who can’t see?", lookAhead: 5)
        #expect(follower.progress.finished)
    }

    @Test func captionRespectsWordLimitAndKeepsContractions() {
        let notes = "We can't stay forever. Let's go now."
        let page = CaptionPage(notes: notes, position: 4, wordLimit: 3, fontSize: 32)
        #expect(page?.lines.map(\.text) == ["forever.", "Let's"])
        #expect(page?.fontSize == 32)
        #expect(CaptionPage(notes: notes, position: 99, wordLimit: 3, fontSize: 32) == nil)
    }

    @Test func floatingNotesFollowReadingAcrossPages() {
        let notes = "First we checked the results. Then we shared them."
        var follower = NotesFollower()
        follower.update(notes: notes, transcript: "First we", lookAhead: 5)
        let before = CaptionPage(notes: notes, position: follower.progress.nextWord, wordLimit: 4, fontSize: 32)
        #expect(before?.lines.map(\.text) == ["checked the", "results. Then"])

        follower.update(notes: notes, transcript: "First we checked", lookAhead: 5)
        #expect(CaptionPage(notes: notes, position: follower.progress.nextWord, wordLimit: 4, fontSize: 32) == before)

        follower.update(notes: notes, transcript: "First we checked the", lookAhead: 5)
        let after = CaptionPage(notes: notes, position: follower.progress.nextWord, wordLimit: 4, fontSize: 32)
        #expect(after?.lines.map(\.text) == ["results. Then", "we shared"])
        #expect(after?.lines.first == before?.lines.last)
        #expect(CaptionPage(notes: notes, position: 0, wordLimit: 1, fontSize: 32)?.lines.map(\.text) == ["First"])
        #expect(PresenterNotesVisibility.always.shows(playing: false))
        #expect(!PresenterNotesVisibility.slideshow.shows(playing: false))
        #expect(PresenterNotesVisibility.slideshow.shows(playing: true))
        #expect(!PresenterNotesVisibility.off.shows(playing: true))
    }

    @MainActor
    @Test func floatingNotesStayOnScreenWhenResizedNearAnEdge() {
        let screen = CGRect(x: -900, y: 0, width: 900, height: 600)
        let center = CGPoint(x: -25, y: 550)
        let resized = CaptionOverlay.frame(for: CGSize(width: 400, height: 150), in: screen, near: center)
        #expect(screen.contains(resized))
        #expect(resized.maxX == screen.maxX)
        #expect(resized.maxY == screen.maxY)
        let middle = CGPoint(x: -450, y: 300)
        let smaller = CaptionOverlay.frame(for: CGSize(width: 200, height: 75), in: screen, near: middle)
        #expect(smaller.midX == middle.x && smaller.midY == middle.y)
    }

    @Test func keepsPositionWhenTranscriptRestarts() {
        let notes = "First we reviewed the examples. The system could interpret visual information. Then we tested it again."
        var follower = NotesFollower()
        follower.update(notes: notes, transcript: "First we reviewed the examples. The system could interpret", lookAhead: 5)
        let previous = follower.progress
        #expect(previous.nextWord == 9)

        follower.update(notes: notes, transcript: "", lookAhead: 5)
        #expect(follower.progress.nextWord == previous.nextWord)
        #expect(follower.progress.matched == previous.matched)
        #expect(!follower.progress.finished)

        follower.update(notes: notes, transcript: "visual information. Then we tested it again.", lookAhead: 5)
        #expect(follower.progress.finished)
        #expect(follower.progress.nextWord == NotesFollower.words(notes).count)
    }

    @Test func resumesAfterRevisionsWithAnUnchangedPrefix() {
        let notes = "First we read the draft out loud. Then we discussed the findings and shared them."
        var follower = NotesFollower()
        follower.update(notes: notes, transcript: "First we read the draft out loud.", lookAhead: 2)
        follower.update(notes: notes, transcript: "First we read", lookAhead: 2)
        #expect(follower.progress.nextWord == 7)
        follower.update(notes: notes, transcript: "First we read then we discussed the findings and shared them.", lookAhead: 2)
        #expect(follower.progress.finished)
    }

    @Test func doesNotAdvanceOnEarlierRepeatedEnding() {
        let ending = "We can review the results together."
        let notes = ending + " First collect all three samples. " + ending
        var follower = NotesFollower()
        follower.update(notes: notes, transcript: ending, lookAhead: 15)
        #expect(follower.progress.nextWord == 6)
        #expect(!follower.progress.finished)
        follower.update(notes: notes, transcript: notes, lookAhead: 15)
        #expect(follower.progress.finished)
    }

    @Test func respectsTheConfiguredLookAhead() {
        let notes = "Start here alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron followed by the closing words now."
        let transcript = "Start here followed by the closing words now."
        var shortWindow = NotesFollower()
        shortWindow.update(notes: notes, transcript: transcript, lookAhead: 1)
        #expect(shortWindow.progress.nextWord == 2)

        var longWindow = NotesFollower()
        longWindow.update(notes: notes, transcript: transcript, lookAhead: 15)
        #expect(longWindow.progress.nextWord == NotesFollower.words(notes).count)
        #expect(!longWindow.progress.finished)
    }

    @Test func doesNotCountReplayedSpeechAsTheEnding() {
        let opening = "This is our starting point."
        let repeated = "We can review the results together."
        let middle = "We collected new samples today."
        let notes = "\(opening) \(repeated) \(middle) \(repeated)"
        var follower = NotesFollower()
        follower.update(notes: notes, transcript: "\(opening) \(repeated)", lookAhead: 15)
        follower.update(notes: notes, transcript: repeated, lookAhead: 15)
        #expect(follower.progress.nextWord == NotesFollower.words("\(opening) \(repeated)").count)
        #expect(!follower.progress.finished)
        follower.update(notes: notes, transcript: "\(repeated) \(middle) \(repeated)", lookAhead: 15)
        #expect(follower.progress.finished)
    }

    @Test func neverKeepsARevokedEnding() {
        let notes = "We can review the results together."
        var follower = NotesFollower()
        follower.update(notes: notes, transcript: notes, lookAhead: 5)
        #expect(follower.progress.finished)
        follower.update(notes: notes, transcript: "We can never review the results together.", lookAhead: 5)
        #expect(!follower.progress.finished)
        #expect(follower.progress.nextWord == NotesFollower.words(notes).count)
    }
}
