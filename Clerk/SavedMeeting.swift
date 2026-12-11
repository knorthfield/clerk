import Foundation

/// A finished meeting in the notes folder. Its folder is the record; the name gives the date and the title.
struct SavedMeeting: Identifiable, Hashable {
    /// The meeting's folder.
    let url: URL
    let startedAt: Date
    let title: String

    var id: URL { url }

    /// Nil if the folder's name does not start with the date and time (`MeetingNotes.folderName`), or
    /// if it has no summary yet (the meeting still records or Clerk still writes the notes).
    init?(folder: URL) {
        guard let match = folder.lastPathComponent.wholeMatch(of: /(\d{4}-\d{2}-\d{2} \d{4})(?: (.+))?/),
              let startedAt = Self.dateFormatter.date(from: String(match.1)),
              FileManager.default.fileExists(atPath: folder.appending(path: MeetingNotes.summaryFile).path)
        else { return nil }
        url = folder
        self.startedAt = startedAt
        // "2026-11-13 1405 2" is a second folder with no title, not the title "2".
        let title = match.2.map(String.init) ?? ""
        self.title = title.isEmpty || title.allSatisfy(\.isNumber) ? "Meeting" : title
    }

    /// The meetings in the notes folder, newest first.
    static func all(in folder: URL) -> [SavedMeeting] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap(SavedMeeting.init).sorted { ($0.startedAt, $0.url.path) > ($1.startedAt, $1.url.path) }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HHmm"
        return formatter
    }()
}
