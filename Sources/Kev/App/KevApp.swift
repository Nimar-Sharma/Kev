import SwiftUI

@main
struct KevApp: App {
    @State private var viewModel = PresentationViewModel(
        keynote: Keynote(),
        speech: SpeechCapture(),
        endingModel: EndingModel(),
        preferences: PresentationPreferences(),
        showCaption: CaptionOverlay().show
    )

    var body: some Scene {
        Window("Kev", id: "presentation") {
            PresentationView(viewModel: viewModel)
                .frame(minWidth: 540, minHeight: 420)
        }
        .defaultSize(width: 660, height: 520)
    }
}
