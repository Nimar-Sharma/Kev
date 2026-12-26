import AppKit
import SwiftUI

extension SpeakingPace.Level {
    var color: Color {
        switch self {
        case .slow: .blue
        case .onTarget: .green
        case .fast: .orange
        case .tooFast: .red
        }
    }
}

@MainActor
final class CaptionOverlay {
    private var panel: FloatingNotesPanel?
    private var hostingView: NSHostingView<FloatingNotesContent>?
    private var requestedPage: CaptionPage?
    private var shownPage: CaptionPage?
    private var shownBounds: NSRect?
    private var preferredCenter: NSPoint? = {
        guard let point = UserDefaults.standard.array(forKey: "captions.position") as? [Double],
              point.count == 2 else { return nil }
        return NSPoint(x: point[0], y: point[1])
    }()

    func show(_ page: CaptionPage?) {
        requestedPage = page
        let preferredScreen = preferredCenter.flatMap { center in
            NSScreen.screens.first { $0.frame.contains(center) }
        }
        guard let page, let screen = preferredScreen ?? NSScreen.main ?? NSScreen.screens.first else {
            panel?.orderOut(nil)
            shownPage = nil
            return
        }
        let panel = panel ?? makePanel()
        guard !panel.dragging else { return }
        let bounds = screen.visibleFrame
        if page == shownPage, bounds == shownBounds, panel.isVisible { return }
        shownPage = page
        shownBounds = bounds
        let width = min(960, bounds.width - 60)
        let fontSize = fittedFontSize(page, width: width - 40, height: bounds.height * 0.25 - 24)
        let caption = FloatingNotesContent(page: page, fontSize: fontSize, width: width)
        let view = hostingView ?? NSHostingView(rootView: caption)
        view.rootView = caption
        if hostingView == nil {
            hostingView = view
            panel.contentView = view
        }
        let size = view.fittingSize
        let center = preferredScreen == nil ? nil : preferredCenter
        panel.setFrame(Self.frame(for: size, in: bounds, near: center), display: true)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    static func frame(for size: NSSize, in bounds: NSRect, near center: NSPoint?) -> NSRect {
        let width = min(size.width, bounds.width)
        let height = min(size.height, bounds.height)
        let x = (center?.x ?? bounds.midX) - width / 2
        let y = center.map { $0.y - height / 2 } ?? (bounds.minY + 34)
        return NSRect(x: min(max(x, bounds.minX), bounds.maxX - width),
                      y: min(max(y, bounds.minY), bounds.maxY - height),
                      width: width, height: height)
    }

    private func fittedFontSize(_ page: CaptionPage, width: CGFloat, height: CGFloat) -> CGFloat {
        var size = CGFloat(page.fontSize)
        while size > 12 {
            let font = NSFont.systemFont(ofSize: size, weight: .semibold)
            let fits = page.lines.allSatisfy {
                ($0.text as NSString).size(withAttributes: [.font: font]).width <= width
            }
            if fits && ceil(size * 1.25) * CGFloat(page.rowCount) <= height { break }
            size -= 1
        }
        return size
    }

    private func makePanel() -> FloatingNotesPanel {
        let panel = FloatingNotesPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.sharingType = .none
        panel.onDragFinished = { [weak self] frame in
            guard let self else { return }
            preferredCenter = NSPoint(x: frame.midX, y: frame.midY)
            UserDefaults.standard.set([Double(frame.midX), Double(frame.midY)], forKey: "captions.position")
            shownBounds = nil
            show(requestedPage)
        }
        self.panel = panel
        return panel
    }
}

private struct FloatingNotesContent: View {
    let page: CaptionPage
    let fontSize: CGFloat
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let rowHeight = ceil(fontSize * 1.25)
        VStack(spacing: 0) {
            ForEach(page.lines) { line in
                Text(line.text)
                    .foregroundStyle(.white.opacity(line.id == page.lines.first?.id ? 1 : 0.65))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(height: rowHeight)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
            }
        }
        .frame(height: rowHeight * CGFloat(page.rowCount), alignment: .top)
        .frame(maxWidth: width - 40)
        .clipped()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: page.lines)
        .font(.system(size: fontSize, weight: .semibold))
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(page.pace?.color ?? .white.opacity(0.18), lineWidth: page.pace == nil ? 1 : 2)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: page.pace)
        }
    }
}

private final class FloatingNotesPanel: NSPanel {
    private(set) var dragging = false
    var onDragFinished: ((NSRect) -> Void)?

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .leftMouseDown else {
            super.sendEvent(event)
            return
        }
        dragging = true
        performDrag(with: event)
        dragging = false
        onDragFinished?(frame)
    }
}
