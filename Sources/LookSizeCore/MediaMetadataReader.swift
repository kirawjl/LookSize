import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct MediaMetadataReader: Sendable {
    private static let imageExtensions = Set([
        "jpg", "jpeg", "png", "gif", "tif", "tiff", "heic", "heif",
        "webp", "avif", "bmp", "jp2", "j2k", "psd", "dng", "raw",
        "cr2", "cr3", "nef", "arw", "orf", "rw2"
    ])

    private static let videoExtensions = Set([
        "mp4", "mov", "m4v", "avi", "mkv", "webm", "flv", "wmv",
        "mpeg", "mpg", "m2v", "3gp", "3g2", "mts", "m2ts", "ts",
        "vob", "mxf", "dv"
    ])

    public init() {}

    public static var ffprobeURL: URL? { FFProbe.executableURL() }

    public static func supports(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) || videoExtensions.contains(ext) { return true }
        guard let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .video)
    }

    public func metadata(for url: URL) async -> MediaDisplayMetadata? {
        guard !Task.isCancelled, Self.supports(url) else { return nil }
        let ext = url.pathExtension.lowercased()
        var result: MediaDisplayMetadata?
        if Self.imageExtensions.contains(ext) || UTType(filenameExtension: ext)?.conforms(to: .image) == true {
            result = Self.imageMetadata(for: url)
        } else {
            result = await FFProbe().read(url)
            if result == nil, !Task.isCancelled {
                result = await Self.avFoundationMetadata(for: url)
            }
        }
        guard !Task.isCancelled else { return nil }
        result?.fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init)
        return result
    }

    static func codecName(_ name: String?) -> String? {
        switch name?.lowercased() {
        case "avc1", "avc3", "h264": return "H.264"
        case "hvc1", "hev1", "hevc": return "HEVC"
        case "apcn", "apch", "apcs", "apco", "ap4h", "ap4x", "prores": return "ProRes"
        case "av01": return "AV1"
        case "vp09": return "VP9"
        default: return name?.uppercased()
        }
    }

    static func colorName(_ transfer: String?, space: String? = nil) -> String? {
        switch transfer {
        case "arib-std-b67", "ITU_R_2100_HLG": return "HDR HLG"
        case "smpte2084", "SMPTE_ST_2084_PQ": return "HDR PQ"
        case "bt709", "ITU_R_709_2": return "Rec.709"
        default: return space == "bt709" ? "Rec.709" : nil
        }
    }

    private static func imageMetadata(for url: URL) -> MediaDisplayMetadata? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
              var width = integerValue(properties[kCGImagePropertyPixelWidth]),
              var height = integerValue(properties[kCGImagePropertyPixelHeight]),
              width > 0,
              height > 0 else {
            return nil
        }

        // EXIF 5～8 代表画面需要旋转 90°，显示尺寸应交换宽高。
        if let orientation = integerValue(properties[kCGImagePropertyOrientation]),
           (5...8).contains(orientation) {
            swap(&width, &height)
        }

        return MediaDisplayMetadata(
            kind: .image, width: width, height: height,
            codec: CGImageSourceGetType(source).flatMap { UTType($0 as String)?.preferredFilenameExtension?.uppercased() },
            bitDepth: integerValue(properties[kCGImagePropertyDepth]),
            color: properties[kCGImagePropertyProfileName] as? String
        )
    }

    private static func avFoundationMetadata(for url: URL) async -> MediaDisplayMetadata? {
        let asset = AVURLAsset(url: url)

        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first,
              let naturalSize = try? await videoTrack.load(.naturalSize),
              let preferredTransform = try? await videoTrack.load(.preferredTransform) else {
            return nil
        }

        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(preferredTransform)
            .standardized
        let transformedWidth = Int(abs(transformedRect.width).rounded())
        let transformedHeight = Int(abs(transformedRect.height).rounded())
        let width = transformedWidth > 0 ? transformedWidth : Int(abs(naturalSize.width).rounded())
        let height = transformedHeight > 0 ? transformedHeight : Int(abs(naturalSize.height).rounded())

        guard width > 0, height > 0 else { return nil }

        let nominalFrameRate = (try? await videoTrack.load(.nominalFrameRate)).map(Double.init)
        let validFrameRate = nominalFrameRate.flatMap { value in
            value.isFinite && value > 0 ? value : nil
        }

        let duration = try? await asset.load(.duration)
        let format = try? await videoTrack.load(.formatDescriptions).first
        let codec = format.flatMap { description -> String? in
            var code = CMFormatDescriptionGetMediaSubType(description).bigEndian
            return withUnsafeBytes(of: &code) { String(bytes: $0, encoding: .ascii) }
        }
        let extensions = format.flatMap { CMFormatDescriptionGetExtensions($0) as NSDictionary? }
        let transfer = extensions?[kCMFormatDescriptionExtension_TransferFunction] as? String
        let depth = (extensions?[kCMFormatDescriptionExtension_BitsPerComponent] as? NSNumber)?.intValue
        return MediaDisplayMetadata(
            kind: .video, width: width, height: height, frameRate: validFrameRate,
            codec: codecName(codec), bitDepth: depth, color: colorName(transfer),
            duration: duration?.seconds
        )
    }

    private static func integerValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            return number.intValue
        }
        if let value = value as? Int {
            return value
        }
        return nil
    }
}
