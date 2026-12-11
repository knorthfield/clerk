import SwiftUI

enum SidebarItem: Hashable {
    case newMeeting
    /// A saved meeting's folder.
    case meeting(URL)
}

/// A sidebar with New Meeting and the saved meetings; the prep or a meeting's notes beside it.
/// During a meeting, only the panel.
struct ContentView: View {
    let meeting: Meeting
    let prep: Prep
    let setMeetingMode: (Bool) -> Void
    @State private var selection: SidebarItem? = .newMeeting
    @State private var meetings: [SavedMeeting] = []

    var body: some View {
        Group {
            if meeting.isRecording {
                MeetingView(meeting: meeting)
            } else {
                NavigationSplitView {
                    sidebar
                } detail: {
                    detail
                }
            }
        }
        .background {
            Button("New Meeting") { selection = .newMeeting }
                .keyboardShortcut("n")
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onChange(of: meeting.isRecording) { _, isRecording in setMeetingMode(isRecording) }
        .onChange(of: meeting.finished) { _, finished in
            reload()
            if let saved = meetings.first(where: { $0.url.path == finished?.folder.path }) {
                selection = .meeting(saved.url)
            }
        }
        .onAppear(perform: reload)
        // The notes folder can change in Settings or in Finder.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in reload() }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Label("New Meeting", systemImage: "square.and.pencil").tag(SidebarItem.newMeeting)
            Section("Meetings") {
                ForEach(meetings) { saved in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(saved.title).lineLimit(1)
                        Text(saved.startedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(SidebarItem.meeting(saved.url))
                    .contextMenu {
                        Button("Show in Finder") { NSWorkspace.shared.open(saved.url) }
                    }
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 180, ideal: 230)
    }

    @ViewBuilder private var detail: some View {
        switch selection ?? .newMeeting {
        case .newMeeting:
            if meeting.stage == .processing {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Writing the meeting notes…").font(.headline)
                    Text("Clerk writes the transcript, finds who spoke when, then writes the summary.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PrepScreen(meeting: meeting, prep: prep)
            }
        case .meeting(let url):
            let finished = meeting.finished.flatMap { $0.folder.path == url.path ? $0 : nil }
            NotesView(url: url, suggestedNames: finished?.suggestedNames)
                .id(url)
        }
    }

    /// Reads the meetings again. A selected meeting that is gone gives the prep.
    private func reload() {
        meetings = SavedMeeting.all(in: OutputFolder.url)
        if case .meeting(let url) = selection, !meetings.contains(where: { $0.url == url }) {
            selection = .newMeeting
        }
    }
}

private struct PrepScreen: View {
    let meeting: Meeting
    let prep: Prep

    var body: some View {
        VStack(spacing: 0) {
            PrepView(prep: prep)
            Divider()
            HStack(spacing: 12) {
                if let error = meeting.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).lineLimit(2)
                } else if let status = meeting.modelStatus {
                    Text(status).foregroundStyle(.secondary)
                }
                if meeting.modelFailed {
                    Button("Try Again") { meeting.loadModel() }
                }
                Spacer()
                let count = prep.talkingPointList.count
                Text(count == 1 ? "1 talking point" : "\(count) talking points").foregroundStyle(.secondary)
                Button("Start Meeting") { meeting.start() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!meeting.canStart)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }
}
