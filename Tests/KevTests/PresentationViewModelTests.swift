import Foundation
import Testing
@testable import Kev

@MainActor
struct PresentationViewModelTests {
    private final class Deck: KeynoteControlling {
        var isOpen = true
        var current: Slide?
        var advances: [Int] = []
        var result = AdvanceResult.sent

        func slide() throws -> Slide? { current }

        func advance(from slide: Slide) throws -> AdvanceResult {
            guard slide == current else { return .slideChanged }
            advances.append(slide.number)
            return result
        }
    }

    private final class Speech: SpeechCapturing {
        var allowed = true
        var captures: [@MainActor (SpeechEvent) -> Void] = []
        var listening = false

        func requestAccess() async -> Bool { allowed }
        func start(notes: String, onEvent: @escaping @MainActor (SpeechEvent) -> Void) throws {
            captures.append(onEvent)
            listening = true
        }
        func stop() { listening = false }
    }

    private struct Judge: EndingEvaluating {
        var isAvailable = true
        func matches(notes: String, transcript: String) async throws -> Bool {
            false
        }
    }

    @MainActor
    private final class DelayedJudge: EndingEvaluating {
        nonisolated let isAvailable = true
        var pending: CheckedContinuation<Bool, Never>?
        var requests: [String] = []

        func matches(notes: String, transcript: String) async throws -> Bool {
            requests.append(transcript)
            return await withCheckedContinuation { pending = $0 }
        }

        func answer(_ finished: Bool) {
            let request = pending
            pending = nil
            request?.resume(returning: finished)
        }
    }

    private let deck = Deck()
    private let speech = Speech()
    private let defaults = UserDefaults(suiteName: "KevTests.\(UUID().uuidString)")!

    private func makeViewModel(judge: any EndingEvaluating = Judge(),
                               overlay: @escaping @MainActor (CaptionPage?) -> Void = { _ in }) -> PresentationViewModel {
        deck.current = Slide(application: URL(fileURLWithPath: "/Applications/Keynote.app"),
                             document: "deck", documentName: "Demo", number: 1,
                             notes: "Today we share our results.", playing: true)
        return PresentationViewModel(keynote: deck, speech: speech, endingModel: judge,
                                     preferences: PresentationPreferences(defaults: defaults), showCaption: overlay)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let end = ContinuousClock.now.advanced(by: .seconds(4))
        while !condition() {
            try #require(ContinuousClock.now < end)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func deniesAccessWithoutStartingRecognition() async throws {
        speech.allowed = false
        let vm = makeViewModel()
        vm.toggle()
        try await waitUntil { !vm.running }
        #expect(speech.captures.isEmpty)
        #expect(vm.status.contains("microphone"))
    }

    @Test func unavailableModelDoesNotStartSpeech() {
        let vm = makeViewModel(judge: Judge(isAvailable: false))
        vm.mode = .model
        vm.toggle()
        #expect(!vm.running)
        #expect(vm.status.contains("Apple Intelligence"))
    }

    @Test func staleDecisionCannotAdvanceAfterTranscriptCorrection() async throws {
        let judge = DelayedJudge()
        let vm = makeViewModel(judge: judge)
        vm.mode = .model
        vm.toggle()
        defer {
            if vm.running { vm.toggle() }
            judge.answer(false)
        }
        try await waitUntil { speech.listening }
        let deliver = try #require(speech.captures.first)
        deliver(.transcript("Today we share our results", []))
        try await waitUntil { judge.pending != nil }
        deliver(.transcript("Today we cannot share our results", []))
        judge.answer(true)
        try await waitUntil { judge.requests.count == 2 }
        #expect(deck.advances.isEmpty)
        #expect(judge.requests.last == "Today we cannot share our results")
        judge.answer(true)
        try await waitUntil { !speech.listening }
        #expect(deck.advances == [1])
    }

    @Test func ignoresLateCallbacksAndKeepsProgressAfterRecognitionRestarts() async throws {
        let vm = makeViewModel()
        vm.toggle()
        defer { if vm.running { vm.toggle() } }
        try await waitUntil { speech.listening }
        let original = try #require(speech.captures.first)
        original(.transcript("Today we", []))
        original(.restart)
        #expect(speech.captures.count == 2)
        original(.failure("Expired capture"))
        #expect(vm.running)
        let resumed = try #require(speech.captures.last)
        resumed(.transcript("share our results", []))
        #expect(vm.followedWords == vm.totalWords)
        try await waitUntil { !speech.listening }
        #expect(deck.advances == [1])
        resumed(.restart)
        #expect(speech.captures.count == 2)
    }

    @Test func rehearsalFinishesWithoutSendingAKeynoteCommand() async throws {
        let vm = makeViewModel()
        vm.rehearsal = true
        vm.toggle()
        defer { if vm.running { vm.toggle() } }
        try await waitUntil { speech.listening }
        #expect(!vm.canTestAdvance)
        vm.testAdvance()
        let deliver = try #require(speech.captures.first)
        deliver(.transcript("Today we share our results", []))
        try await waitUntil { !speech.listening }
        #expect(vm.status.contains("Would advance"))
        #expect(deck.advances.isEmpty)
    }

    @Test func stopsAndResetsFloatingNotesOnFailure() async throws {
        var page: CaptionPage?
        let vm = makeViewModel { page = $0 }
        vm.settings.overlayVisibility = .always
        vm.toggle()
        defer { if vm.running { vm.toggle() } }
        try await waitUntil { speech.listening }
        #expect(page != nil)
        let deliver = try #require(speech.captures.first)
        deliver(.transcript("Today we", []))
        #expect(vm.followedWords == 2)
        deliver(.failure("Input disconnected"))
        #expect(vm.status.contains("Input disconnected"))
        #expect(!vm.running && !speech.listening)
        #expect(page == nil)
        #expect(vm.notes == nil && vm.followedWords == 0 && vm.liveWPM == nil)
    }

    @Test func preferencesRestoreLegacyVisibilityAndClampPace() {
        defaults.set(true, forKey: "captions.enabled")
        let vm = makeViewModel()
        #expect(vm.settings.overlayVisibility == .slideshow)
        vm.settings.overlayVisibility = .off
        vm.settings.targetWPM = 900
        vm.settings.overlayFontSize = 44
        let restored = makeViewModel()
        #expect(restored.settings.overlayVisibility == .off)
        #expect(restored.settings.targetWPM == 350)
        #expect(restored.settings.overlayFontSize == 44)
    }

    @Test func emptyNotesPermitManualAdvanceAndBlockDuplicateCommands() async throws {
        let vm = makeViewModel()
        deck.current = Slide(application: URL(fileURLWithPath: "/Applications/Keynote.app"),
                             document: "deck", documentName: "Demo", number: 2, notes: "", playing: false)
        vm.toggle()
        defer { if vm.running { vm.toggle() } }
        try await waitUntil { vm.canTestAdvance }
        #expect(speech.captures.isEmpty)
        vm.testAdvance()
        vm.testAdvance()
        #expect(deck.advances == [2])
        #expect(!vm.canTestAdvance)
    }
}
