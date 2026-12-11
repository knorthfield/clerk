import AVFoundation

/// With speakers, the microphone also hears the other people, so their words show twice in the
/// transcript: one time on their track and one time as yours. The words cannot tell a copy from your
/// own words (the speech model hears the echo differently: "Past frozen outside" for "Car's frozen
/// outside"). The sound can: an echo follows the others track at a steady delay and a steady level.
/// Like kleoth's `LeakModel` and yogurt's `EchoDetector`.
struct Echo: Sendable {
    /// Levels are in dB, one for each 10 ms.
    static let levelsPerSecond = 100
    /// The delay is found for each 10 s, every 5 s: the tracks can move apart during a meeting.
    private static let window = 10 * levelsPerSecond
    private static let step = 5 * levelsPerSecond
    /// The microphone can be this far before or behind the others track.
    private static let lags = -levelsPerSecond...(3 * levelsPerSecond)
    /// A window where the microphone follows the others track. Unrelated speech gets 0.2 to 0.5.
    private static let followsAt: Float = 0.6
    /// The microphone hears the others if it follows them in this share of the windows where they talk.
    private static let minimumShare = 0.4
    /// Your own voice is this much louder than the echo at that moment.
    private static let margin: Float = 6
    /// The echo of a sound continues for this time (the room), and the delay is not exact.
    private static let slack = 15

    private let mic: [Float]
    private let others: [Float]
    /// For each window, how many levels the microphone is behind the others track.
    private let windowLags: [Int]
    /// The level of the echo on the microphone, relative to the others track.
    private let gain: Float
    private let micVoiced: Float

    /// The echo between the two tracks of a meeting. Nil if the microphone does not hear the others.
    static func between(mic: URL, others: URL) async throws -> Echo? {
        Echo(mic: try levels(of: mic), others: try levels(of: others))
    }

    /// Nil if the microphone does not hear the others (headphones).
    init?(mic: [Float], others: [Float]) {
        guard !mic.isEmpty, !others.isEmpty else { return nil }
        let othersVoiced = Self.percentile(others, 0.95) - 10
        var found: [Int?] = []
        var talking = 0
        for start in stride(from: 0, to: others.count, by: Self.step) {
            let end = min(start + Self.window, others.count)
            guard others[start..<end].count(where: { $0 >= othersVoiced }) >= Self.levelsPerSecond else {
                found.append(nil)
                continue
            }
            talking += 1
            var best = (lag: 0, correlation: Float(-1))
            for lag in Self.lags where start + lag >= 0 && end + lag <= mic.count {
                let correlation = Self.correlation(others[start..<end], mic[(start + lag)..<(end + lag)])
                if correlation > best.correlation { best = (lag, correlation) }
            }
            found.append(best.correlation >= Self.followsAt ? best.lag : nil)
        }
        let following = found.compactMap { $0 }
        guard let first = following.first, Double(following.count) >= Self.minimumShare * Double(talking) else { return nil }
        // A window with no answer takes the delay of the last window that had one.
        var last = first
        windowLags = found.map { lag in
            last = lag ?? last
            return last
        }
        self.mic = mic
        self.others = others
        micVoiced = Self.percentile(mic, 0.1) + 15
        var differences: [Float] = []
        for index in others.indices where others[index] >= othersVoiced {
            let micIndex = index + windowLags[Self.window(at: index, of: windowLags.count)]
            if mic.indices.contains(micIndex) { differences.append(mic[micIndex] - others[index]) }
        }
        gain = Self.percentile(differences, 0.75)
    }

    /// The share of the microphone's sound from `start` to `end` that is louder than the echo: your
    /// own voice. 1 if the microphone has no sound there.
    func ownShare(from start: TimeInterval, to end: TimeInterval) -> Double {
        let range = max(0, Int(start * Double(Self.levelsPerSecond)))..<min(mic.count, Int(end * Double(Self.levelsPerSecond)))
        var voiced = 0
        var own = 0
        for index in range where mic[index] >= micVoiced {
            voiced += 1
            let source = index - windowLags[Self.window(at: index, of: windowLags.count)]
            let near = max(0, min(others.count - 1, source - Self.slack))...max(0, min(others.count - 1, source + Self.slack))
            if mic[index] > others[near].max()! + gain + Self.margin { own += 1 }
        }
        return voiced == 0 ? 1 : Double(own) / Double(voiced)
    }

    /// The window whose centre is nearest to a level.
    private static func window(at index: Int, of count: Int) -> Int {
        min(max(0, (index - window / 2) / step), count - 1)
    }

    /// The level of a track in dB for each 10 ms.
    static func levels(of url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let perLevel = Int(file.processingFormat.sampleRate) / levelsPerSecond
        guard perLevel > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(perLevel * levelsPerSecond))
        else { return [] }
        var levels: [Float] = []
        while file.framePosition < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0, let samples = buffer.floatChannelData?[0] else { break }
            for first in stride(from: 0, to: Int(buffer.frameLength) - perLevel + 1, by: perLevel) {
                var sum: Float = 0
                for index in first..<(first + perLevel) { sum += samples[index] * samples[index] }
                levels.append(20 * log10(max((sum / Float(perLevel)).squareRoot(), 1e-7)))
            }
        }
        return levels
    }

    private static func percentile(_ values: [Float], _ share: Double) -> Float {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))]
    }

    private static func correlation(_ a: ArraySlice<Float>, _ b: ArraySlice<Float>) -> Float {
        let count = Float(a.count)
        let meanA = a.reduce(0, +) / count
        let meanB = b.reduce(0, +) / count
        var covariance: Float = 0
        var varianceA: Float = 0
        var varianceB: Float = 0
        for (x, y) in zip(a, b) {
            covariance += (x - meanA) * (y - meanB)
            varianceA += (x - meanA) * (x - meanA)
            varianceB += (y - meanB) * (y - meanB)
        }
        return varianceA > 0 && varianceB > 0 ? covariance / (varianceA * varianceB).squareRoot() : 0
    }
}
