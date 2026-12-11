import AppKit
import SwiftUI
import Testing
@testable import Clerk

@MainActor
private func panelSize(talkingPoints: [TalkingPoint]) -> NSSize {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let meeting = Meeting(prep: Prep(folder: folder))
    meeting.talkingPoints = talkingPoints
    return NSHostingView(rootView: MeetingView(meeting: meeting)).fittingSize
}

@Test @MainActor
func panelWithTalkingPointsHasItsFullHeight() {
    let size = panelSize(talkingPoints: [TalkingPoint(id: 0, text: "Budget")])
    #expect(size == NSSize(width: MainWindow.panelWidth, height: MainWindow.panelHeightWithTalkingPoints))
}

@Test @MainActor
func panelWithoutTalkingPointsIsOnlyAsHighAsTheControls() {
    let size = panelSize(talkingPoints: [])
    #expect(size.width == MainWindow.panelWidth)
    #expect(size.height > 40 && size.height < 100)
}
