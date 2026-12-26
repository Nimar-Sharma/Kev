import AppKit

@MainActor
protocol KeynoteControlling {
    var isOpen: Bool { get }
    func slide() throws -> Slide?
    func advance(from slide: Slide) throws -> AdvanceResult
}

@MainActor
final class Keynote: KeynoteControlling {
    private let bundleIdentifiers = ["com.apple.Keynote", "com.apple.iWork.Keynote"]

    var isOpen: Bool {
        bundleIdentifiers.contains {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
    }

    func slide() throws -> Slide? {
        for identifier in bundleIdentifiers {
            guard let application = NSRunningApplication.runningApplications(
                withBundleIdentifier: identifier
            ).first?.bundleURL else { continue }
            let target = quoted(application.path)
            let result = try run("""
            tell application \(target)
                if (count of documents) is 0 then return {}
                set isPlaying to playing
                tell front document
                    set liveSlide to current slide
                    if liveSlide is missing value then return {}
                    set notesText to presenter notes of liveSlide
                    if notesText is missing value then set notesText to ""
                    return {id, slide number of liveSlide, notesText as text, isPlaying, name as text}
                end tell
            end tell
            """)
            guard result.numberOfItems == 5,
                  let document = result.atIndex(1)?.stringValue,
                  let number = result.atIndex(2)?.int32Value, number > 0 else { continue }
            return Slide(application: application, document: document,
                         documentName: result.atIndex(5)?.stringValue ?? "", number: Int(number),
                         notes: result.atIndex(3)?.stringValue ?? "",
                         playing: result.atIndex(4)?.booleanValue ?? false)
        }
        return nil
    }

    func advance(from slide: Slide) throws -> AdvanceResult {
        let target = quoted(slide.application.path)
        let document = quoted(slide.document)
        let result = try run("""
        tell application \(target)
            if (count of documents) is 0 then return 0
            set isPlaying to playing
            if isPlaying is not \(slide.playing) then return 0
            tell front document
                if id is not \(document) then return 0
                if slide number of current slide is not \(slide.number) then return 0
                if not isPlaying then
                    repeat with candidate in (get every slide)
                        if slide number of candidate > \(slide.number) then
                            if not skipped of candidate then
                                set current slide to contents of candidate
                                return 1
                            end if
                        end if
                    end repeat
                    return 2
                end if
            end tell
            show next
            return 1
        end tell
        """)
        return AdvanceResult(rawValue: result.int32Value) ?? .slideChanged
    }

    private var compiled: [String: NSAppleScript] = [:]

    private func quoted(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private func run(_ source: String) throws -> NSAppleEventDescriptor {
        var error: NSDictionary?
        let script = compiled[source] ?? NSAppleScript(source: source)
        if let result = script?.executeAndReturnError(&error) {
            // Only keep the fixed polling scripts. Advance scripts include a slide ID.
            if source.contains("set liveSlide") { compiled[source] = script }
            return result
        }
        let code = error?[NSAppleScript.errorNumber] as? Int ?? 1
        let message = code == -1743
            ? "Allow Kev to control Keynote in System Settings → Privacy & Security → Automation, then try again."
            : error?[NSAppleScript.errorMessage] as? String ?? "Keynote automation failed."
        throw NSError(domain: "Keynote", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
