import Foundation

public enum MediaKind: String, Sendable {
    case image
    case video
}

public struct MediaDisplayMetadata: Equatable, Sendable {
    public let kind: MediaKind
    public let width: Int
    public let height: Int
    public let frameRate: Double?
    public let isVariableFrameRate: Bool

    public let codec: String?
    public let bitDepth: Int?
    public let color: String?
    public let duration: Double?
    public var fileSize: Int64?

    public init(
        kind: MediaKind,
        width: Int,
        height: Int,
        frameRate: Double? = nil,
        isVariableFrameRate: Bool = false,
        codec: String? = nil,
        bitDepth: Int? = nil,
        color: String? = nil,
        duration: Double? = nil,
        fileSize: Int64? = nil
    ) {
        self.kind = kind
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.isVariableFrameRate = isVariableFrameRate
        self.codec = codec
        self.bitDepth = bitDepth
        self.color = color
        self.duration = duration
        self.fileSize = fileSize
    }
}

public enum MetadataFormatting {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    public static func title(fileName: String, metadata: MediaDisplayMetadata) -> String {
        [fileName, overlayText(metadata: metadata)].joined(separator: " · ")
    }

    public static func overlayText(
        metadata m: MediaDisplayMetadata,
        fields: Set<DisplayField> = DisplayPreset.simple.fields
    ) -> String {
        let dimensions = "\(m.width)×\(m.height)"
        var parts: [String] = []
        for field in DisplayField.allCases where fields.contains(field) {
            switch field {
            case .resolution: parts.append(dimensions)
            case .frameRate:
                if let fps = m.frameRate, fps.isFinite, fps > 0 {
                    let suffix = fields.contains(.variableRate) && m.isVariableFrameRate ? " (VFR)" : ""
                    parts.append(formatFrameRate(fps) + suffix)
                }
            case .variableRate: break
            case .codec: if let codec = m.codec { parts.append(codec) }
            case .bitDepth: if let bits = m.bitDepth, bits > 0 { parts.append("\(bits)-bit") }
            case .color: if let color = m.color { parts.append(color) }
            case .duration:
                if let seconds = m.duration, seconds.isFinite, seconds >= 0, seconds < 1e10 {
                    let t = Int(seconds.rounded())
                    let prefix = t >= 3600 ? "\(t / 3600):" : ""
                    parts.append(prefix + String(format: "%02d:%02d", t / 60 % 60, t % 60))
                }
            case .size:
                if let bytes = m.fileSize {
                    parts.append(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                }
            case .ratio:
                var a = m.width, b = m.height
                while b > 0 { (a, b) = (b, a % b) }
                if a > 0 { parts.append("\(m.width / a):\(m.height / a)") }
            }
        }
        return parts.isEmpty ? dimensions : parts.joined(separator: " · ")
    }

    public static func formatFrameRate(_ frameRate: Double) -> String {
        guard frameRate.isFinite, frameRate > 0, frameRate < Double(Int.max) else { return "" }

        let rounded = frameRate.rounded()
        if abs(frameRate - rounded) < 0.0005 {
            return "\(Int(rounded)) fps"
        }

        var value = String(format: "%.3f", locale: posixLocale, frameRate)
        while value.last == "0" {
            value.removeLast()
        }
        if value.last == "." {
            value.removeLast()
        }
        return "\(value) fps"
    }

    public static func parseRational(_ value: String?) -> Double? {
        guard let value, !value.isEmpty else { return nil }

        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        if parts.count == 2,
           let numerator = Double(parts[0]),
           let denominator = Double(parts[1]),
           denominator != 0 {
            let result = numerator / denominator
            return result.isFinite && result > 0 ? result : nil
        }

        if let result = Double(value), result.isFinite, result > 0 {
            return result
        }

        return nil
    }
}
