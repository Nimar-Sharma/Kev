import AVFoundation
import Speech

enum SpeechEvent: Sendable {
    case transcript(String, [SpeakingPace.Segment])
    case restart
    case failure(String)
}

@MainActor
protocol SpeechCapturing: AnyObject {
    func requestAccess() async -> Bool
    func start(notes: String, onEvent: @escaping @MainActor (SpeechEvent) -> Void) throws
    func stop()
}

@MainActor
final class SpeechCapture: SpeechCapturing {
    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer()
    private var recognition: SFSpeechRecognitionTask?

    func requestAccess() async -> Bool {
        let permission = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { @Sendable status in
                continuation.resume(returning: status)
            }
        }
        guard permission == .authorized, !Task.isCancelled else { return false }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start(notes: String, onEvent: @escaping @MainActor (SpeechEvent) -> Void) throws {
        guard let recognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw NSError(domain: "Kev", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "On-device speech recognition is unavailable for your system language."
            ])
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = [notes.split(whereSeparator: \.isWhitespace).suffix(8).joined(separator: " ")]
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(domain: "Kev", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "No microphone input is available."
            ])
        }
        Self.installAudioTap(on: input, format: format, request: request)
        recognition = recognizer.recognitionTask(with: request) { @Sendable result, error in
            let text = result?.bestTranscription.formattedString
            let segments = result?.bestTranscription.segments.map {
                SpeakingPace.Segment(text: $0.substring, timestamp: $0.timestamp, duration: $0.duration)
            } ?? []
            let isFinal = result?.isFinal ?? false
            let failure = error.map { $0 as NSError }
            Task { @MainActor in
                if let text { onEvent(.transcript(text, segments)) }
                // Silence ends the recognition task, but the slide can continue.
                if isFinal || (failure?.domain == "kAFAssistantErrorDomain" && failure?.code == 1110) {
                    onEvent(.restart)
                } else if let failure {
                    onEvent(.failure(failure.localizedDescription))
                }
            }
        }
        do {
            try engine.start()
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        guard let recognition else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        recognition.cancel()
        self.recognition = nil
    }

    // AVAudioEngine calls this tap on its audio thread.
    private nonisolated static func installAudioTap(
        on input: AVAudioInputNode, format: AVAudioFormat, request: SFSpeechAudioBufferRecognitionRequest
    ) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

}
