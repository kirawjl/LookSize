import Foundation
import Testing
@testable import LookSizeCore

@Test func selectionRequiresAUniqueMatch() {
    let a = URL(fileURLWithPath: "/one/IMG.jpg")
    let b = URL(fileURLWithPath: "/two/Video.mov")
    let c = URL(fileURLWithPath: "/two/IMG.jpg")
    #expect(PreviewSelection.choose([a, b], title: "Video") == b)
    #expect(PreviewSelection.choose([a, b], title: "video.MOV") == b)
    #expect(PreviewSelection.choose([a, b], title: "快速查看") == nil)
    #expect(PreviewSelection.choose([a, c], title: "IMG.jpg") == nil)
    #expect(PreviewSelection.choose([a], title: "Video.mov") == nil)
    #expect(PreviewSelection.choose([a], title: nil) == a)
}

@Test func audioIsNotVideo() {
    for ext in ["mp3", "m4a", "wav"] {
        #expect(!MediaMetadataReader.supports(URL(fileURLWithPath: "/audio.\(ext)")))
    }
}

@Test func sampleTimingIgnoresRounding() {
    let times = (0..<90).map { (Double($0) * 1001 / 30).rounded() / 1000 }
    #expect(!FFProbe.variable(times, average: 29.97, base: 30))
    let gaps = times.enumerated().filter { ![20, 45].contains($0.offset) }.map(\.element)
    #expect(FFProbe.variable(gaps, average: 29.6, base: 30))
}

@Test func extendedMediaFieldsAndRotation() throws {
    let data = Data("""
    {"streams":[{"width":1920,"height":1080,"avg_frame_rate":"30000/1001","codec_name":"hevc",
    "pix_fmt":"yuv420p10le","color_transfer":"arib-std-b67","side_data_list":[{"rotation":-90}]}],
    "format":{"duration":"3661.2"}}
    """.utf8)
    let media = try #require(FFProbe.decode(data))
    #expect(MetadataFormatting.overlayText(metadata: media) == "1080×1920 · 29.97 fps")
    let details = MetadataFormatting.overlayText(metadata: media, fields: DisplayPreset.detailed.fields)
    #expect(details == "1080×1920 · 29.97 fps · HEVC · 10-bit · HDR HLG · 1:01:01 · 9:16")
    #expect(FFProbe.decode(Data(#"{"streams":[]}"#.utf8)) == nil)
}

@Test func displayPreferencesRoundTrip() throws {
    var options = DisplayPreferences()
    #expect(options.preset == .simple)
    #expect(!options.checkAutomatically)
    options.fields = DisplayPreset.editing.fields
    options.position = .topRight
    options.fontSize = 16
    #expect(try JSONDecoder().decode(DisplayPreferences.self, from: JSONEncoder().encode(options)) == options)
}

@Test func releaseVersionComparison() {
    #expect(ReleaseVersion.isNewer("v0.2.10", than: "0.2.9"))
    #expect(!ReleaseVersion.isNewer("v0.1.8", than: "0.2.0"))
    #expect(!ReleaseVersion.isNewer("v0.2.0", than: "0.2.0"))
    #expect(!ReleaseVersion.isNewer("v0.3.0-beta", than: "0.2.0"))
}
