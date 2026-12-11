import FluidAudio
import Foundation
import Testing
@testable import Clerk

/// Levels of speech-like sound: syllables of different loudness with short pauses. The same seed gives
/// the same sound.
private func speech(seconds: Int, seed: UInt64) -> [Float] {
    var state = seed
    func next() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float(state >> 40) / Float(1 << 24)
    }
    var levels: [Float] = []
    while levels.count < seconds * Echo.levelsPerSecond {
        let level: Float = next() < 0.25 ? -70 : -30 + 18 * next()
        levels += Array(repeating: level, count: 10 + Int(next() * 20))
    }
    return Array(levels.prefix(seconds * Echo.levelsPerSecond))
}

private func silence(seconds: Int) -> [Float] {
    Array(repeating: -70, count: seconds * Echo.levelsPerSecond)
}

/// The others track on the microphone: later and not as loud.
private func echo(of others: [Float], lateBy levels: Int) -> [Float] {
    (silence(seconds: 1).prefix(levels) + others).map { max($0 - 8, -70) }
}

@Test func theEchoOfTheSpeakersIsNotYourOwnVoice() throws {
    // They talk for 60 s. Then you talk for 10 s while they are silent.
    let others = speech(seconds: 60, seed: 1) + silence(seconds: 10)
    let mic = echo(of: Array(others.prefix(60 * Echo.levelsPerSecond)), lateBy: 12) + speech(seconds: 10, seed: 2)
    let echo = try #require(Echo(mic: mic, others: others))
    #expect(echo.ownShare(from: 10, to: 14) < 0.1)
    #expect(echo.ownShare(from: 62, to: 66) > 0.9)
}

@Test func theEchoIsFoundWhenTheTracksMoveApart() throws {
    // The others track loses 2 s of sound after 30 s, so from there the microphone is 2 s behind.
    let said = speech(seconds: 90, seed: 3)
    let others = Array(said.prefix(30 * Echo.levelsPerSecond) + said.dropFirst(32 * Echo.levelsPerSecond))
    let mic = echo(of: said, lateBy: 12)
    let echo = try #require(Echo(mic: mic, others: others))
    #expect(echo.ownShare(from: 10, to: 14) < 0.1)
    #expect(echo.ownShare(from: 70, to: 74) < 0.1)
}

@Test func yourVoiceOverTheirEchoIsYourOwn() throws {
    let others = speech(seconds: 60, seed: 4)
    var mic = echo(of: others, lateBy: 12)
    // You talk from 40 s to 44 s, louder than the echo.
    for index in (40 * Echo.levelsPerSecond)..<(44 * Echo.levelsPerSecond) { mic[index] = -8 }
    let echo = try #require(Echo(mic: mic, others: others))
    #expect(echo.ownShare(from: 40, to: 44) > 0.9)
}

@Test func withHeadphonesThereIsNoEcho() {
    // The microphone has only your voice, at the same time as theirs.
    #expect(Echo(mic: speech(seconds: 60, seed: 5), others: speech(seconds: 60, seed: 6)) == nil)
    #expect(Echo(mic: [], others: []) == nil)
}

@Test func linesLeaveOutTheEchoesAndKeepYourOwnWords() throws {
    let others = speech(seconds: 60, seed: 7) + silence(seconds: 10)
    let mic = echo(of: Array(others.prefix(60 * Echo.levelsPerSecond)), lateBy: 12) + speech(seconds: 10, seed: 8)
    let echo = try #require(Echo(mic: mic, others: others))
    func chunk(_ text: String, isMe: Bool, start: TimeInterval) -> Chunk {
        let tokens = text.split(separator: " ").enumerated().map { index, word in
            TokenTiming(token: " " + word, tokenId: 0, startTime: start + Double(index),
                        endTime: start + Double(index) + 0.9, confidence: 1)
        }
        return Chunk(isMe: isMe, text: text, tokens: tokens)
    }
    let chunks = [
        chunk("We should cut travel.", isMe: false, start: 10),
        chunk("We should put travel.", isMe: true, start: 10.1),
        chunk("Very nice.", isMe: true, start: 20),
        chunk("We need the numbers first.", isMe: false, start: 30),
        chunk("I agree.", isMe: true, start: 62),
    ]
    // "Very nice." is their voice from the speakers. "I agree." is yours.
    let lines = FinalTranscript.lines(chunks: chunks, otherSpeakers: [], echo: echo).lines
    #expect(lines.map(\.text) == ["We should cut travel. We need the numbers first.", "I agree."])
}
