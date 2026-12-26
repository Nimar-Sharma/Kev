struct PresentationSettings {
    private var target = 150
    var targetWPM: Int {
        get { target }
        set { target = min(350, max(50, newValue)) }
    }
    var paceFeedbackEnabled = false
    var overlayVisibility = PresenterNotesVisibility.off
    var overlayWordLimit = 12
    var overlayFontSize = 32
}
