import Foundation

// 只让一个探测进程运行。取消排队任务时也要阻止它在稍后启动。
final class FFProbe: @unchecked Sendable {
    private static let queue = DispatchQueue(label: "com.wangke.LookSize.ffprobe", qos: .userInitiated)
    private let lock = NSLock()
    private var cancelled = false
    private let process = Process()

    static func executableURL() -> URL? {
        let paths = [
            ProcessInfo.processInfo.environment["LOOKSIZE_FFPROBE"],
            "/opt/homebrew/bin/ffprobe", "/usr/local/bin/ffprobe", "/usr/bin/ffprobe"
        ]
        return paths.compactMap { $0 }.first {
            $0.hasPrefix("/") && FileManager.default.isExecutableFile(atPath: $0)
        }.map(URL.init(fileURLWithPath:))
    }

    func read(_ url: URL) async -> MediaDisplayMetadata? {
        guard let tool = Self.executableURL() else { return nil }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                Self.queue.async {
                    continuation.resume(returning: self.run(tool, url: url))
                }
            }
        } onCancel: {
            self.cancel()
        }
    }

    private func cancel() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
        if process.isRunning { process.terminate() }
    }

    private func run(_ tool: URL, url: URL) -> MediaDisplayMetadata? {
        let output = Pipe()
        process.executableURL = tool
        process.arguments = [
            "-v", "error", "-select_streams", "V:0", "-read_intervals", "%+#150",
            "-show_entries", "stream=width,height,avg_frame_rate,r_frame_rate,codec_name,pix_fmt,bits_per_raw_sample,color_transfer,color_space:stream_tags=rotate:stream_side_data=rotation:format=duration:packet=pts_time",
            "-of", "json", url.path
        ]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        lock.lock()
        guard !cancelled else { lock.unlock(); return nil }
        do {
            try process.run()
        } catch {
            lock.unlock()
            return nil
        }
        lock.unlock()
        let timeout = DispatchWorkItem { [weak self] in self?.cancel() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 2, execute: timeout)
        // 边运行边读，避免管道写满后子进程无法退出。
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        guard process.terminationStatus == 0 else { return nil }
        return Self.decode(data)
    }

    static func decode(_ data: Data) -> MediaDisplayMetadata? {
        guard let result = try? JSONDecoder().decode(Output.self, from: data),
              let s = result.streams.first, s.width > 0, s.height > 0 else { return nil }
        let angle: Double = s.side_data_list?.compactMap(\.rotation).first
            ?? Double(s.tags?["rotate"] ?? "") ?? 0
        let rotate = abs(angle.rounded().truncatingRemainder(dividingBy: 180)) == 90
        let average = MetadataFormatting.parseRational(s.avg_frame_rate)
        let base = MetadataFormatting.parseRational(s.r_frame_rate)
        let times = result.packets?.compactMap { $0.pts_time.flatMap(Double.init) } ?? []
        let bits = s.bits_per_raw_sample.flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
        return MediaDisplayMetadata(
            kind: .video, width: rotate ? s.height : s.width, height: rotate ? s.width : s.height,
            frameRate: average ?? base, isVariableFrameRate: variable(times, average: average, base: base),
            codec: MediaMetadataReader.codecName(s.codec_name),
            bitDepth: bits ?? bitDepth(s.pix_fmt),
            color: MediaMetadataReader.colorName(s.color_transfer, space: s.color_space),
            duration: result.format?.duration.flatMap(Double.init)
        )
    }

    static func variable(_ times: [Double], average: Double?, base: Double?) -> Bool {
        // 按显示时间排序消除 B 帧乱序，忽略毫秒时间基的量化误差和样本末端的不完整帧组。
        let sorted = times.filter(\.isFinite).sorted()
        if sorted.count >= 12 {
            let intervals = zip(sorted.dropFirst(), sorted).dropLast(3).map { $0 - $1 }.filter { $0 > 0 }
            if intervals.count >= 8 {
                let median = intervals.sorted()[intervals.count / 2]
                let tolerance = max(0.0015, median * 0.06)
                if intervals.filter({ abs($0 - median) > tolerance }).count >= 2 { return true }
            }
        }
        guard let average, let base else { return false }
        return abs(average - base) / max(average, 1) > 0.02
    }

    private static func bitDepth(_ format: String?) -> Int? {
        guard let format else { return nil }
        for n in [9, 10, 12, 14, 16] where format.hasSuffix("\(n)le") || format.hasSuffix("\(n)be") {
            return n
        }
        if ["yuv420p", "yuv422p", "yuv444p", "nv12", "yuvj420p", "rgb24", "rgba"].contains(format) { return 8 }
        return nil
    }

    private struct Output: Decodable {
        struct Packet: Decodable { let pts_time: String? }
        struct Format: Decodable { let duration: String? }
        struct Stream: Decodable {
            struct SideData: Decodable { let rotation: Double? }
            let width, height: Int
            let avg_frame_rate, r_frame_rate, codec_name, pix_fmt, bits_per_raw_sample: String?
            let color_transfer, color_space: String?
            let tags: [String: String]?
            let side_data_list: [SideData]?
        }
        let streams: [Stream]
        let packets: [Packet]?
        let format: Format?
    }
}
