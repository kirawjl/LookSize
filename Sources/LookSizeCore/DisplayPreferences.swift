import Foundation

public enum DisplayField: String, CaseIterable, Codable, Sendable {
    case resolution, frameRate, variableRate, codec, bitDepth, color, duration, size, ratio

    public var title: String {
        switch self {
        case .resolution: return "分辨率"
        case .frameRate: return "帧率"
        case .variableRate: return "可变帧率标记"
        case .codec: return "编码格式"
        case .bitDepth: return "色深"
        case .color: return "色彩信息"
        case .duration: return "时长"
        case .size: return "文件大小"
        case .ratio: return "画面比例"
        }
    }
}

public enum DisplayPreset: String, CaseIterable, Sendable {
    case simple = "简洁", editing = "剪辑", detailed = "详细"

    public var fields: Set<DisplayField> {
        switch self {
        case .simple: return [.resolution, .frameRate, .variableRate]
        case .editing: return Self.simple.fields.union([.codec, .bitDepth, .color])
        case .detailed: return Set(DisplayField.allCases)
        }
    }
}

public struct DisplayPreferences: Equatable, Codable, Sendable {
    public enum Position: String, CaseIterable, Codable, Sendable {
        case automatic = "跟随文件名", topLeft = "左上角", topRight = "右上角", bottomLeft = "左下角"
    }

    public var fields = DisplayPreset.simple.fields
    public var fontSize = 13
    public var position = Position.automatic
    public var highlights = false
    public var checkAutomatically = false

    public init() {}

    public var preset: DisplayPreset? {
        DisplayPreset.allCases.first { $0.fields == fields }
    }
}

public enum PreviewSelection {
    public static func choose(_ candidates: [URL], title: String?) -> URL? {
        guard !candidates.isEmpty else { return nil }
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let generic = ["", "Quick Look", "快速查看", "快速檢視", "クイックルック", "빠른 보기"]
        if generic.contains(name) { return candidates.count == 1 ? candidates.first : nil }

        // 搜索结果可能包含多个同名文件。只有唯一匹配时才展示，避免沿用上一项。
        let exact = candidates.filter { $0.lastPathComponent == name }
        if !exact.isEmpty { return exact.count == 1 ? exact.first : nil }
        let matches = candidates.filter {
            [$0.lastPathComponent, $0.deletingPathExtension().lastPathComponent].contains {
                $0.compare(name, options: .caseInsensitive) == .orderedSame
            }
        }
        return matches.count == 1 ? matches.first : nil
    }
}

public enum ReleaseVersion {
    public static func isNewer(_ tag: String, than local: String) -> Bool {
        func components(_ text: String) -> [Int]? {
            let parts = (text.hasPrefix("v") ? String(text.dropFirst()) : text)
                .split(separator: ".", omittingEmptySubsequences: false)
            let numbers = parts.compactMap { Int($0) }
            guard parts.count == 3, numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }) else { return nil }
            return numbers
        }
        guard let latest = components(tag), let current = components(local) else { return false }
        return current.lexicographicallyPrecedes(latest)
    }
}
