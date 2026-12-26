import SwiftUI

struct PresentationView: View {
    @Bindable var viewModel: PresentationViewModel
    @State private var showOverlaySettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            controls
            notes
            footer
        }
        .padding(22)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 44, height: 44)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.documentName ?? "Kev")
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(viewModel.documentName ?? "Kev")
                Text(viewModel.status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button {
                showOverlaySettings.toggle()
            } label: {
                Label("Floating Notes", systemImage: viewModel.settings.overlayVisibility == .off ? "rectangle.bottomthird.inset.filled" : "text.rectangle.fill")
            }
            .popover(isPresented: $showOverlaySettings, arrowEdge: .bottom) {
                overlaySettings
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Decision mode", selection: $viewModel.mode) {
                ForEach(DecisionMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(viewModel.running)
            .help("Speech Framework follows the words in your notes. Decision Model uses Apple Intelligence to interpret paraphrases.")

            HStack {
                Toggle("Rehearsal only", isOn: $viewModel.rehearsal)
                    .disabled(viewModel.running)
                Spacer()
                Picker("Look ahead", selection: $viewModel.lookAhead) {
                    ForEach(1...15, id: \.self) { count in
                        Text(count == 1 ? "1 word" : "\(count) words").tag(count)
                    }
                }
                .fixedSize()
                .help("How many words Kev can look past its current position to recover from a skipped or misheard word.")
            }
        }
    }

    private var overlaySettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Show floating notes", selection: $viewModel.settings.overlayVisibility) {
                ForEach(PresenterNotesVisibility.allCases) { visibility in
                    Text(visibility.rawValue).tag(visibility)
                }
            }
            Stepper("Maximum words: \(viewModel.settings.overlayWordLimit)", value: $viewModel.settings.overlayWordLimit, in: 1...30)
            Stepper("Font size: \(viewModel.settings.overlayFontSize) pt", value: $viewModel.settings.overlayFontSize,
                    in: 16...56, step: 2)
            Text("Follows your place in the notes, even when Kev’s window is hidden.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()
            HStack {
                Text("Target WPM")
                Spacer()
                TextField("Target WPM", value: $viewModel.settings.targetWPM, format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .labelsHidden()
                Stepper("Target WPM", value: $viewModel.settings.targetWPM, in: 50...350, step: 5)
                    .labelsHidden()
            }
            Toggle("Color border by speaking pace", isOn: $viewModel.settings.paceFeedbackEnabled)
            Text("Blue below 90% of target · Green 90–110% · Orange over 110% · Red over 125%")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 320)
    }

    private var highlightedNotes: AttributedString {
        let progress = viewModel.progress
        let lookAhead = viewModel.lookAhead
        guard let notes = viewModel.notes, !notes.isEmpty else {
            var placeholder = AttributedString("The current slide’s notes will appear here.")
            placeholder.foregroundColor = .secondary
            return placeholder
        }
        var highlighted = AttributedString()
        var cursor = notes.startIndex
        for (index, word) in NotesFollower.noteWords(notes).enumerated() {
            highlighted += AttributedString(String(notes[cursor..<word.startIndex]))
            var token = AttributedString(String(word))
            if progress.matched.contains(index) {
                token.foregroundColor = .green
            } else if index >= progress.nextWord && index < progress.nextWord + lookAhead {
                token.foregroundColor = .accentColor
            }
            highlighted += token
            cursor = word.endIndex
        }
        highlighted += AttributedString(String(notes[cursor...]))
        return highlighted
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Presenter notes").font(.headline)
                Spacer()
                Text(viewModel.liveWPM.map { "\($0) WPM" } ?? "— WPM")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .help("Speaking pace over the last 15 seconds. Updates during speech and pauses, after a short warm-up.")
                if viewModel.totalWords > 0 {
                    Text("\(viewModel.followedWords) / \(viewModel.totalWords) words")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("At word \(viewModel.followedWords) of \(viewModel.totalWords)")
                }
            }
            if viewModel.totalWords > 0 {
                ProgressView(value: Double(viewModel.followedWords), total: Double(viewModel.totalWords))
                    .accessibilityHidden(true)
            }
            ScrollView {
                Text(highlightedNotes)
                    .font(.system(size: 17))
                    .lineSpacing(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(.vertical, 3)
            }
            .id(viewModel.slideIdentity)
            .frame(minHeight: 110)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var footer: some View {
        HStack {
            Button("Test next slide") { viewModel.testAdvance() }
                .disabled(!viewModel.canTestAdvance)
            Spacer()
            Button {
                viewModel.toggle()
            } label: {
                Label(viewModel.running ? "Stop listening" : "Start listening",
                      systemImage: viewModel.running ? "stop.fill" : "mic.fill")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
    }
}
