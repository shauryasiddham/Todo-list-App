import SwiftData
import SwiftUI
import TidalCore

/// One horizontal slice of a rounded panel. Sections are drawn slice by slice so that long
/// lists stay lazy: a single box around 1,000 tasks would have to load all of them.
struct SliceShape: Shape {
    var first = true, last = true
    var radius: Double

    func path(in rect: CGRect) -> Path {
        let top = first ? radius : 0, bottom = last ? radius : 0
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                      bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous).path(in: rect)
    }
}

/// The outline of a slice, left open where it meets the next one.
struct SliceEdge: Shape {
    var first = true, last = true
    var radius: Double

    func path(in rect: CGRect) -> Path {
        if first && last { return SliceShape(radius: radius).path(in: rect) }
        let r = min(radius, rect.width / 2, rect.height)
        var path = Path()
        if first {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + r, y: rect.minY), radius: r)
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + r), radius: r)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else if last {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - r))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX + r, y: rect.maxY), radius: r)
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.maxY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY - r), radius: r)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        return path
    }
}

/// Paints the section panel behind one slice of it.
struct SectionSlice: ViewModifier {
    var first = false, last = false
    var isOn = true

    @Environment(\.palette) private var p

    func body(content: Content) -> some View {
        let d = p.design
        content.background {
            if isOn && d.framesSections {
                if first || last {
                    SliceShape(first: first, last: last, radius: d.sectionRadius).fill(p.sectionFill)
                    SliceEdge(first: first, last: last, radius: max(d.sectionRadius - 0.5, 0))
                        .stroke(p.sectionEdge, lineWidth: 1)
                        .padding(.horizontal, 0.5)
                        .padding(.top, first ? 0.5 : 0)
                        .padding(.bottom, last ? 0.5 : 0)
                } else {
                    // Nearly every slice of a long list is one of these: plain rectangles draw fastest.
                    Rectangle().fill(p.sectionFill)
                    HStack(spacing: 0) {
                        Rectangle().fill(p.sectionEdge).frame(width: 1)
                        Spacer(minLength: 0)
                        Rectangle().fill(p.sectionEdge).frame(width: 1)
                    }
                }
            }
        }
    }
}

/// The top of a section: spacing, and the strip or rule the design asks for.
struct SectionTop: ViewModifier {
    /// Nothing follows it, so the panel ends here.
    var alone = false

    @Environment(\.palette) private var p

    func body(content: Content) -> some View {
        let d = p.design
        let framed = d.framesSections
        let strip = framed && d.headerStrip
        content
            .padding(.horizontal, framed ? max(d.sectionPadding, 8) + 4 : 2)
            .padding(.top, framed ? 10 : (d.sectionStyle == .line ? 13 : 0))
            .padding(.bottom, framed ? (strip ? 10 : 8) : 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if strip { SliceShape(first: true, last: alone, radius: d.sectionRadius).fill(p.sectionStrip) }
            }
            .overlay(alignment: .bottom) {
                if strip && !alone { Rectangle().fill(p.sectionEdge).frame(height: 1).padding(.horizontal, 1) }
            }
            .overlay(alignment: .top) {
                if d.sectionStyle == .line { Rectangle().fill(p.sectionEdge).frame(height: 1) }
            }
            .padding(.bottom, strip && !alone ? d.sectionPadding : 0)
            .modifier(SectionSlice(first: true, last: alone))
            .contentShape(.rect)
            .padding(.top, d.sectionGap)
    }
}

struct SectionCount: View {
    let count: Int
    @Environment(\.palette) private var p

    var body: some View {
        if p.design.showCount {
            Text("\(count)")
                .font(p.body(12, .medium))
                .monospacedDigit()
                .foregroundStyle(p.quiet)
                .contentTransition(.numericText())
                .accessibilityLabel(count == 1 ? "1 task" : "\(count) tasks")
        }
    }
}

/// The heading above a group of cards.
struct GroupHeading<Trailing: View>: View {
    let title: String
    var detail: String?
    var strong = false
    var count = 0
    /// A board column goes on below its heading even when it's empty.
    var isLane = false
    /// Given, the group gets an arrow that shows and hides its tasks.
    var fold: Fold?
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.palette) private var p

    private var isClosed: Bool { fold?.isClosed == true }

    var body: some View {
        let bold = strong || p.design.sectionStyle != .none
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if let fold { FoldArrow(name: title, fold: fold) }
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(title)
                    .font(p.body(13, bold ? .semibold : .regular))
                    .foregroundStyle(bold ? p.text : p.quiet)
                if let detail { Text(detail).font(p.body(13)).foregroundStyle(p.quiet) }
                if isClosed { FoldedCount(count: count) }
            }
            .contentShape(.rect)
            .onTapGesture { fold?.toggle() }
            Spacer(minLength: 8)
            trailing().padding(.trailing, p.design.showCount ? 8 : 0)
            SectionCount(count: count)
        }
        .modifier(SectionTop(alone: isClosed || (count == 0 && !isLane)))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}

extension GroupHeading where Trailing == EmptyView {
    init(title: String, detail: String? = nil, strong: Bool = false, count: Int, isLane: Bool = false, fold: Fold? = nil) {
        self.init(title: title, detail: detail, strong: strong, count: count, isLane: isLane, fold: fold) { EmptyView() }
    }
}

/// The cards of one group, each sitting on its slice of the section, closing up as tasks leave.
struct CardStack: View {
    let tasks: [TaskItem]
    let place: CardPlace
    /// False where no heading sits above, so there's no section to draw.
    var inSection = true

    @Environment(\.palette) private var p

    var body: some View {
        let d = p.design
        let framed = inSection && d.framesSections
        let joined = d.cardStyle == .joined
        let firstID = tasks.first?.persistentModelID, lastID = tasks.last?.persistentModelID
        ForEach(tasks) { task in
            let id = task.persistentModelID
            let last = id == lastID
            TaskCardView(task: task, place: place, first: id == firstID, last: last)
                .padding(.horizontal, framed ? d.sectionPadding : 0)
                .padding(.bottom, last && framed ? d.sectionPadding : (joined ? 0 : d.cardGap))
                .modifier(SectionSlice(last: last, isOn: framed))
                .id(id)
                .transition(.opacity)
        }
    }
}
