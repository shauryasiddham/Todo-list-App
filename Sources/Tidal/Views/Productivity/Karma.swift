import Charts
import SwiftData
import SwiftUI
import TidalCore

/// Reads the completion log and turns it into a Karma summary using the user's goals.
struct KarmaReader {
    static func summary(_ logs: [CompletionLog]) -> KarmaSummary {
        KarmaCalculator(
            dailyGoal: Prefs.dailyGoalValue,
            weeklyGoal: Prefs.weeklyGoalValue,
            daysOff: Prefs.daysOffValue
        ).summarize(logs.map(\.date))
    }
}

/// Profile chip at the top of the sidebar: a daily-goal ring plus Karma points. Click for details.
struct KarmaChip: View {
    @Environment(AppState.self) private var app
    @Environment(\.theme) private var theme
    @Query private var logs: [CompletionLog]

    var body: some View {
        @Bindable var app = app
        let s = KarmaReader.summary(logs)

        Button {
            app.showProductivity.toggle()
        } label: {
            HStack(spacing: 8) {
                GoalRing(progress: Double(s.todayCount) / Double(s.dailyGoal), lineWidth: 3.5)
                    .frame(width: 26, height: 26)
                    .overlay(Text("\(s.todayCount)").font(.system(size: 10, weight: .bold)).monospacedDigit())
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.level.name).font(theme.smallFont.weight(.semibold))
                    Text("\(s.points) karma").font(theme.smallFont).foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        .animation(.tidal, value: s.points)
                }
                if s.currentStreak > 1 {
                    Label("\(s.currentStreak)", systemImage: "flame.fill")
                        .font(theme.smallFont.weight(.bold))
                        .foregroundStyle(.orange)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $app.showProductivity, arrowEdge: .bottom) {
            ProductivityPopover(summary: s)
                .environment(\.theme, theme)
        }
        .help("Productivity")
    }
}

struct GoalRing: View {
    let progress: Double
    var lineWidth: CGFloat = 6

    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(progress >= 1 ? AnyShapeStyle(Color.green.gradient) : AnyShapeStyle(theme.accentColor.gradient),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.tidal, value: progress)
        }
    }
}

struct ProductivityPopover: View {
    let summary: KarmaSummary

    @Environment(\.theme) private var theme
    @AppStorage(Prefs.dailyGoal) private var dailyGoal = 5
    @AppStorage(Prefs.weeklyGoal) private var weeklyGoal = 25

    private struct Bar: Identifiable {
        let id = UUID()
        let label: String
        let value: Int
        let isCurrent: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                GoalRing(progress: Double(summary.todayCount) / Double(summary.dailyGoal), lineWidth: 8)
                    .frame(width: 70, height: 70)
                    .overlay {
                        VStack(spacing: 0) {
                            Text("\(summary.todayCount)/\(summary.dailyGoal)").font(theme.headlineFont).monospacedDigit()
                            Text("today").font(theme.smallFont).foregroundStyle(.secondary)
                        }
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary.level.name).font(theme.scaled(18, .bold))
                    Text("\(summary.points) karma").foregroundStyle(.secondary).font(theme.metaFont)
                    ProgressView(value: summary.levelProgress)
                        .tint(theme.accentColor)
                    if let next = summary.level.next {
                        Text("\(next.threshold - summary.points) to \(next.name)")
                            .font(theme.smallFont).foregroundStyle(.tertiary)
                    }
                }
            }

            HStack(spacing: 12) {
                stat("flame.fill", .orange, "\(summary.currentStreak)", "day streak")
                stat("trophy.fill", .yellow, "\(summary.longestStreak)", "longest")
                stat("calendar", theme.accentColor, "\(summary.weekCount)/\(summary.weeklyGoal)", "this week")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Last 7 days").font(theme.headlineFont)
                Chart(days) { bar in
                    BarMark(x: .value("Day", bar.label), y: .value("Tasks", bar.value))
                        .foregroundStyle(bar.isCurrent ? AnyShapeStyle(theme.accentColor.gradient)
                                                       : AnyShapeStyle(theme.accentColor.opacity(0.45)))
                        .cornerRadius(4)
                    RuleMark(y: .value("Goal", summary.dailyGoal))
                        .foregroundStyle(.green.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 120)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Last 4 weeks").font(theme.headlineFont)
                Chart(weeks) { bar in
                    BarMark(x: .value("Week", bar.label), y: .value("Tasks", bar.value))
                        .foregroundStyle(bar.isCurrent ? AnyShapeStyle(theme.accentColor.gradient)
                                                       : AnyShapeStyle(theme.accentColor.opacity(0.45)))
                        .cornerRadius(4)
                }
                .frame(height: 90)
            }

            Divider()
            HStack {
                Stepper("Daily goal: \(dailyGoal)", value: $dailyGoal, in: 1...50)
                Spacer()
                Stepper("Weekly: \(weeklyGoal)", value: $weeklyGoal, in: 1...300, step: 5)
            }
            .font(theme.metaFont)
        }
        .padding(18)
        .frame(width: 400)
    }

    private var days: [Bar] {
        let today = Calendar.current.startOfDay(for: .now)
        return summary.last7Days.enumerated().map { i, value in
            let day = Calendar.current.date(byAdding: .day, value: i - 6, to: today) ?? today
            return Bar(label: day.formatted(.dateTime.weekday(.abbreviated)), value: value, isCurrent: i == 6)
        }
    }

    private var weeks: [Bar] {
        summary.last4Weeks.enumerated().map { i, value in
            Bar(label: i == 3 ? "This week" : "\(3 - i)w ago", value: value, isCurrent: i == 3)
        }
    }

    private func stat(_ symbol: String, _ color: Color, _ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(value).font(theme.headlineFont).monospacedDigit()
            Text(label).font(theme.smallFont).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: theme.cornerRadius))
    }
}
