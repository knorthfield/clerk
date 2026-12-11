import SwiftUI

/// One column: the controls on top, the talking points below (if there are any).
struct MeetingView: View {
    let meeting: Meeting

    var body: some View {
        let hasTalkingPoints = !meeting.talkingPoints.isEmpty
        VStack(alignment: .leading, spacing: 12) {
            MeetingControls(meeting: meeting)
            if hasTalkingPoints {
                Divider()
                TalkingPointsList(meeting: meeting)
            }
        }
        .padding(16)
        // With no talking points, the panel is only as high as the controls.
        .frame(width: MainWindow.panelWidth, height: hasTalkingPoints ? MainWindow.panelHeightWithTalkingPoints : nil)
        .fixedSize(horizontal: false, vertical: true)
        // Solid enough to read over any window, and still glass at the edge.
        .background(.thickMaterial, in: .rect(cornerRadius: 24))
        .glassEffect(.clear, in: .rect(cornerRadius: 24))
    }
}

private struct MeetingControls: View {
    let meeting: Meeting

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlassEffectContainer {
                HStack(spacing: 8) {
                    RecordingIndicator(startedAt: meeting.startedAt)
                    Spacer()
                    // A borderless panel never becomes active, so system buttons look disabled. Draw it ourselves.
                    Button { meeting.stop() } label: {
                        Text("Stop").font(.callout.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .glassEffect(.regular.tint(.red).interactive(), in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
            if !meeting.participants.isEmpty {
                SpeakerButtons(meeting: meeting)
            }
        }
    }
}

/// A Liquid Glass capsule with a red dot that breathes, and the time. The dot is a copy of the one in
/// Stenographer's recording bubble.
private struct RecordingIndicator: View {
    let startedAt: Date?

    private static let dotSize: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 8) {
            dot
            if let startedAt {
                Text(startedAt, style: .timer).font(.headline).monospacedDigit()
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        // The panel behind is flat, so the glass needs a hairline and a dim layer to show.
        .background { rim }
        .background { Capsule().fill((colorScheme == .dark ? Color.black : .white).opacity(0.35)) }
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Recording")
    }

    /// One breath per 1.6 s, with a soft red glow on the glass.
    private var dot: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let breath = reduceMotion ? 0.6 : (sin(timeline.date.timeIntervalSinceReferenceDate * 2 * .pi / 1.6) + 1) / 2
            ZStack {
                Circle().fill(.red)
                    .frame(width: Self.dotSize * 2.2, height: Self.dotSize * 2.2)
                    .blur(radius: Self.dotSize * 0.9)
                    .scaleEffect(0.85 + 0.3 * breath)
                    .opacity(0.035 + 0.085 * breath)
                    .blendMode(.plusLighter)
                Circle().fill(.red)
                    .frame(width: Self.dotSize, height: Self.dotSize)
                    .opacity(0.75 + 0.25 * breath)
            }
        }
        .frame(width: Self.dotSize * 1.5, height: Self.dotSize * 1.5)
    }

    /// A hairline, brighter at the top (where light hits) and faint at the bottom.
    private var rim: some View {
        Capsule().strokeBorder(
            LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.11), .white.opacity(0.22)],
                           startPoint: .top, endPoint: .bottom),
            lineWidth: 1)
    }
}

/// Tap a participant when they talk. After the meeting, Clerk uses the taps to fill in their names.
private struct SpeakerButtons: View {
    let meeting: Meeting

    var body: some View {
        let lastName = meeting.speakerMarks.last?.name
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(meeting.participants, id: \.self) { name in
                    let isLast = name == lastName
                    // The panel never becomes active, so draw the buttons ourselves (see Stop).
                    Button { meeting.markSpeaker(name) } label: {
                        Text(name).font(.caption.weight(.medium))
                            .foregroundStyle(isLast ? .white : .primary)
                            .padding(.horizontal, 10).padding(.vertical, 3)
                            .background(isLast ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .help("\(name) is talking now")
                }
            }
        }
        .scrollIndicators(.never)
    }
}

private struct TalkingPointsList: View {
    let meeting: Meeting

    private var open: [TalkingPoint] { meeting.talkingPoints.filter { !$0.isCovered } }
    private var covered: [TalkingPoint] { meeting.talkingPoints.filter(\.isCovered) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Talking points").font(.headline)
                Spacer()
                Text("\(covered.count) of \(meeting.talkingPoints.count)")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(open + covered) { point in
                        PointRow(point: point) { meeting.toggle(point) }
                    }
                }
                .animation(.snappy, value: meeting.talkingPoints)
            }
            .scrollIndicators(.automatic)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct PointRow: View {
    let point: TalkingPoint
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: point.isCovered ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(point.isCovered ? .green : .secondary)
                Text(point.text)
                    .foregroundStyle(point.isCovered ? .secondary : .primary)
                    .strikethrough(point.isCovered, color: .secondary)
                    .multilineTextAlignment(.leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(point.isCovered ? "Mark as not covered" : "Mark as covered")
    }
}
