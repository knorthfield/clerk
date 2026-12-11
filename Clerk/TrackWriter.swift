import AVFoundation

/// The clock of the audio buffers' host times, in seconds.
enum AudioClock {
    static var now: TimeInterval { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }
}

/// Writes 16 kHz mono samples to a file as they arrive, so a crash does not lose the meeting.
/// File time is meeting time: the transcript's times and the echo test compare the two tracks.
final class TrackWriter: @unchecked Sendable {
    /// A track this far behind the meeting's clock has lost sound.
    private static let maximumDelay = 0.25

    let url: URL
    private let file: AVAudioFile
    private let lock = NSLock()
    private var frameCount = 0

    init(url: URL) throws {
        self.url = url
        file = try AVAudioFile(forWriting: url, settings: Resampler.format.settings)
    }

    /// `time`: when the source heard the first sample, in seconds from the start of the meeting.
    func append(_ samples: [Float], heardAt time: TimeInterval) {
        guard !samples.isEmpty else { return }
        lock.withLock {
            // The source gave no sound for some time: it started late, or macOS stopped the device for a
            // moment (in one meeting the tap lost 2 s when the call started). Without silence for that
            // time, all later sound is too early in the file. Like yogurt's `padTo`.
            let missing = Int((time * Resampler.format.sampleRate).rounded()) - frameCount
            if Double(missing) > Self.maximumDelay * Resampler.format.sampleRate {
                write(Array(repeating: 0, count: missing))
            }
            write(samples)
        }
    }

    private func write(_ samples: [Float]) {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: Resampler.format, frameCapacity: AVAudioFrameCount(samples.count))
        else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        guard (try? file.write(from: buffer)) != nil else { return }
        frameCount += samples.count
    }

    /// Writes the end of the file. Call after the last `append`.
    func close() {
        lock.withLock { file.close() }
    }

    /// Replaces "name.caf" with "name.m4a" (AAC, about 20 times smaller). The CAF stays if this fails.
    /// AVAudioFile, not AVAssetExportSession: the export session took 90 s for 6 minutes, this takes 1 s.
    static func compress(_ url: URL) throws {
        let destination = url.deletingPathExtension().appendingPathExtension("m4a")
        let source = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let aac: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: source.processingFormat.sampleRate,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 24_000,
        ]
        do {
            let output = try AVAudioFile(
                forWriting: destination, settings: aac, commonFormat: .pcmFormatFloat32, interleaved: false)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: 65_536)
            else { throw CocoaError(.fileWriteUnknown) }
            while source.framePosition < source.length {
                try source.read(into: buffer)
                try output.write(from: buffer)
            }
            output.close()
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
        try FileManager.default.removeItem(at: url)
    }

    /// Reads a track back as 16 kHz mono samples.
    static func read(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 65_536) else { return [] }
        var samples: [Float] = []
        // One call does not always give all the frames.
        while file.framePosition < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            samples += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        }
        return samples
    }
}
