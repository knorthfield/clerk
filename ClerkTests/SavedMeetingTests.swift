import Foundation
import Testing
@testable import Clerk

@Test func savedMeetingsAreTheFoldersWithADateAndASummaryNewestFirst() throws {
    let parent = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: parent) }
    func makeFolder(_ name: String, hasSummary: Bool = true) throws {
        let folder = parent.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if hasSummary { try "# Title\n".write(to: folder.appending(path: MeetingNotes.summaryFile), atomically: true, encoding: .utf8) }
    }
    try makeFolder("2026-11-13 1405 Q3 budget review")
    try makeFolder("2026-11-24 1000")
    try makeFolder("2026-11-24 1000 2")
    try makeFolder("2026-11-25 0900 Still recording", hasSummary: false)
    try makeFolder("Holiday photos")
    try "old".write(to: parent.appending(path: "2026-11-13 0610 Q3 budget review.md"), atomically: true, encoding: .utf8)

    let meetings = SavedMeeting.all(in: parent)

    #expect(meetings.map(\.url.lastPathComponent) == ["2026-11-24 1000 2", "2026-11-24 1000", "2026-11-13 1405 Q3 budget review"])
    #expect(meetings.map(\.title) == ["Meeting", "Meeting", "Q3 budget review"])
    #expect(MeetingNotes.folderName(startedAt: meetings[2].startedAt) == "2026-11-13 1405")
    #expect(SavedMeeting.all(in: parent.appending(path: "none")).isEmpty)
}
