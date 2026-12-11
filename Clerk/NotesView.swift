import SwiftUI

/// The finished meeting notes, formatted: the summary, then the transcript. The files in the
/// meeting's folder are the record; this reads them. While the transcript has numbered speakers,
/// "Who spoke?" is at the top.
struct NotesView: View {
    /// The meeting's folder.
    let url: URL
    /// The names from the taps in the panel, for the meeting that Clerk just recorded.
    let suggestedNames: [String: String]?
    @State private var blocks: [NoteBlock] = []
    @State private var speakers: [SpeakerNamesView.Speaker] = []
    @State private var participants: [String] = []
    @State private var isNaming: Bool

    init(url: URL, suggestedNames: [String: String]? = nil) {
        self.url = url
        self.suggestedNames = suggestedNames
        // Open for the meeting just recorded; one line for an older meeting.
        _isNaming = State(initialValue: suggestedNames != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !speakers.isEmpty {
                        whoSpoke
                    }
                    ForEach(blocks.indices, id: \.self) { index in
                        BlockView(block: blocks[index])
                    }
                    .textSelection(.enabled)
                }
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(24)
            }
            Divider()
            HStack(spacing: 12) {
                Button("Open Summary") { NSWorkspace.shared.open(url.appending(path: MeetingNotes.summaryFile)) }
                Button("Show in Finder") { NSWorkspace.shared.open(url) }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .onAppear(perform: load)
    }

    /// Click the heading to open or close it. (A `DisclosureGroup` opens only on its small arrow.)
    private var whoSpoke: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { isNaming.toggle() } label: {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isNaming ? 90 : 0))
                    Text("Who spoke?").font(.headline)
                    Text(speakers.count == 1 ? "1 speaker has no name" : "\(speakers.count) speakers have no name")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isNaming ? "Open" : "Closed")
            if isNaming {
                SpeakerNamesView(
                    speakers: speakers, participants: participants, suggestedNames: suggestedNames ?? [:]
                ) { names in
                    MeetingNotes.rename(in: url, names: names)
                    load()
                }
                // After Save, start again with the speakers that are left.
                .id(speakers)
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private func load() {
        func text(of file: String) -> String {
            (try? String(contentsOf: url.appending(path: file), encoding: .utf8)) ?? ""
        }
        let transcript = text(of: MeetingNotes.transcriptFile)
        blocks = NoteBlock.blocks(of: text(of: MeetingNotes.summaryFile)) + NoteBlock.blocks(of: transcript)
        let turns = MeetingNotes.turns(ofTranscript: transcript)
        speakers = MeetingNotes.numberedSpeakers(in: turns).map { label in
            SpeakerNamesView.Speaker(label: label, exampleTexts: SpeakerNamesView.exampleTexts(of: label, in: turns))
        }
        // A participant who has a turn already has their name in the transcript.
        let named = Set(turns.map(\.speaker))
        participants = MeetingNotes.participants(ofPrep: text(of: MeetingNotes.prepFile)).filter { !named.contains($0) }
    }
}

private struct BlockView: View {
    let block: NoteBlock

    var body: some View {
        switch block {
        case .title(let text):
            Text(inline(text)).font(.largeTitle.bold())
        case .heading(let text):
            Text(inline(text)).font(.title2.bold()).padding(.top, 12)
        case .task(let isDone, let text):
            Label { Text(inline(text)) } icon: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isDone ? .green : .secondary)
            }
        case .bullet(let text):
            Label { Text(inline(text)) } icon: { Text("•") }
        case .paragraph(let text):
            Text(inline(text))
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// The parts of Clerk's own markdown: no more is needed to show its notes.
enum NoteBlock: Equatable {
    case title(String)
    case heading(String)
    case task(isDone: Bool, text: String)
    case bullet(String)
    case paragraph(String)

    static func blocks(of markdown: String) -> [NoteBlock] {
        var blocks: [NoteBlock] = []
        var paragraph: [String] = []
        func endParagraph() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
            paragraph = []
        }
        var lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // Front matter: not shown.
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            lines.removeSubrange(...end)
        }
        for line in lines {
            let block: NoteBlock? =
                if line.hasPrefix("# ") { .title(String(line.dropFirst(2))) }
                else if line.hasPrefix("## ") { .heading(String(line.dropFirst(3))) }
                else if line.hasPrefix("- [ ] ") { .task(isDone: false, text: String(line.dropFirst(6))) }
                else if line.lowercased().hasPrefix("- [x] ") { .task(isDone: true, text: String(line.dropFirst(6))) }
                else if line.hasPrefix("- ") { .bullet(String(line.dropFirst(2))) }
                else { nil }
            if let block {
                endParagraph()
                blocks.append(block)
            } else if line.trimmingCharacters(in: .whitespaces).isEmpty {
                endParagraph()
            } else {
                paragraph.append(line)
            }
        }
        endParagraph()
        return blocks
    }
}
