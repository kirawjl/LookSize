import AppKit
import LookSizeCore

final class TitleOverlayController {
    private enum Placement {
        case titleBar
        case previewContent
    }

    private let panel: PassthroughPanel
    private let contentView: NSView
    private let label: NSTextField
    private var anchorOffset = CGPoint.zero
    private var placement: Placement = .titleBar
    private(set) var isVisible = false

    init() {
        panel = PassthroughPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = .popUpMenu
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .transient,
            .ignoresCycle
        ]

        contentView = NSView(frame: .zero)
        contentView.wantsLayer = true

        label = NSTextField(labelWithString: "")
        label.alignment = .left
        label.lineBreakMode = .byClipping
        label.maximumNumberOfLines = 1
        label.drawsBackground = false
        label.isBezeled = false
        contentView.addSubview(label)

        panel.contentView = contentView
        panel.setAccessibilityElement(false)
        applyTitleBarAppearance()
    }

    func show(
        text: String, preferences: DisplayPreferences,
        anchor: QuickLookOverlayAnchor?, within frame: CGRect
    ) {
        let font = NSFont.systemFont(ofSize: CGFloat(preferences.fontSize))
        label.font = font
        let naturalWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 2
        let height = ceil(font.ascender - font.descender + font.leading) + 3
        let size: CGSize
        if preferences.position == .automatic, let anchor,
           anchor.fileNameFrame.maxX + 16 + naturalWidth <= anchor.titleRightBoundary {
            placement = .titleBar
            applyTitleBarAppearance()
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byClipping
            size = CGSize(width: naturalWidth, height: height)
            anchorOffset = CGPoint(x: anchor.fileNameFrame.maxX - frame.minX + 8,
                                   y: anchor.fileNameFrame.midY - frame.minY - height / 2)
        } else {
            placement = .previewContent
            applyPreviewContentAppearance()
            let safeArea = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height - 44)
            let content = anchor?.contentFrame?.intersection(safeArea) ?? safeArea
            let bounds = content.width >= 170 && content.height >= 90 ? content : safeArea
            let width = min(bounds.width - 20, naturalWidth + 16)
            let measured = (text as NSString).boundingRect(
                with: CGSize(width: width - 16, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font]
            )
            label.maximumNumberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            label.preferredMaxLayoutWidth = width - 16
            size = CGSize(width: width, height: min(bounds.height - 20, max(height, ceil(measured.height) + 3) + 8))
            let x = preferences.position == .topRight ? bounds.maxX - width - 10 : bounds.minX + 10
            let y = preferences.position == .bottomLeft ? bounds.minY + 10 : bounds.maxY - size.height - 10
            anchorOffset = CGPoint(x: x - frame.minX, y: y - frame.minY)
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = label.alignment
        paragraph.lineBreakMode = label.lineBreakMode
        let value = NSMutableAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: label.textColor ?? NSColor.labelColor, .paragraphStyle: paragraph
        ])
        if preferences.highlights {
            for part in text.components(separatedBy: " · ") {
                let low = part.contains("fps") && (Double(part.prefix { $0 != " " }) ?? 30) < 23
                guard part.hasPrefix("HDR") || low || part.contains("VFR") else { continue }
                let color: NSColor = part.hasPrefix("HDR") ? .systemTeal : .systemOrange
                value.addAttribute(.foregroundColor, value: color, range: (text as NSString).range(of: part))
            }
        }
        label.attributedStringValue = value
        let padding: CGFloat = placement == .previewContent ? 8 : 0
        label.frame = NSRect(origin: .zero, size: size).insetBy(dx: padding, dy: padding / 2)
        panel.setFrame(CGRect(x: frame.minX + anchorOffset.x, y: frame.minY + anchorOffset.y,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        isVisible = true
    }

    func reposition(within frame: CGRect) {
        guard isVisible else { return }
        panel.setFrameOrigin(CGPoint(x: frame.minX + anchorOffset.x, y: frame.minY + anchorOffset.y))
    }

    func hide() {
        guard isVisible else { return }
        panel.orderOut(nil)
        isVisible = false
    }

    private func applyTitleBarAppearance() {
        contentView.layer?.backgroundColor = NSColor.clear.cgColor
        contentView.layer?.cornerRadius = 0
        label.textColor = .secondaryLabelColor
        label.alignment = .left
        panel.hasShadow = false
    }

    private func applyPreviewContentAppearance() {
        contentView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
        contentView.layer?.cornerRadius = 5
        label.textColor = .white
        label.alignment = .center
        panel.hasShadow = false
    }
}

private final class PassthroughPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
