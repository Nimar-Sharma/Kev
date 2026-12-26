import Foundation

struct PresentationPreferences {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> PresentationSettings {
        var settings = PresentationSettings()
        settings.targetWPM = defaults.object(forKey: "pace.targetWPM") as? Int ?? settings.targetWPM
        settings.paceFeedbackEnabled = defaults.bool(forKey: "pace.borderEnabled")
        let visibility = defaults.string(forKey: "captions.visibility").flatMap(PresenterNotesVisibility.init(rawValue:))
        settings.overlayVisibility = visibility ?? (defaults.bool(forKey: "captions.enabled") ? .slideshow : .off)
        settings.overlayWordLimit = defaults.object(forKey: "captions.wordLimit") as? Int ?? settings.overlayWordLimit
        settings.overlayFontSize = defaults.object(forKey: "captions.fontSize") as? Int ?? settings.overlayFontSize
        return settings
    }

    func save(_ settings: PresentationSettings) {
        defaults.set(settings.targetWPM, forKey: "pace.targetWPM")
        defaults.set(settings.paceFeedbackEnabled, forKey: "pace.borderEnabled")
        defaults.set(settings.overlayVisibility.rawValue, forKey: "captions.visibility")
        defaults.set(settings.overlayWordLimit, forKey: "captions.wordLimit")
        defaults.set(settings.overlayFontSize, forKey: "captions.fontSize")
    }
}
