import SwiftUI
import DevmachineCore

enum ScheduleOccurrences {
    static func dates(_ schedule: ScheduledSchedule, days: Int, from start: Date, calendar base: Calendar = .current) -> [Date] {
        var calendar = base
        if let zone = TimeZone(identifier: schedule.timezone) { calendar.timeZone = zone }
        let parts = (schedule.at ?? "00:00").split(separator: ":").compactMap { Int($0) }
        let hour = parts.first ?? 0
        let minute = parts.count > 1 ? parts[1] : 0
        let first = calendar.startOfDay(for: start)
        var out: [Date] = []
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: first) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
            switch schedule.every {
            case "hourly":
                for h in 0..<24 {
                    if let d = calendar.date(bySettingHour: h, minute: schedule.minute ?? 0, second: 0, of: day) { out.append(d) }
                }
            case "daily":
                if let at { out.append(at) }
            case "weekdays":
                if (2...6).contains(weekday), let at { out.append(at) }
            case "weekly":
                let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
                if names[weekday - 1] == schedule.weekday, let at { out.append(at) }
            case "monthly":
                if calendar.component(.day, from: day) == (schedule.day ?? 1), let at { out.append(at) }
            case "once":
                let f = DateFormatter()
                f.calendar = calendar
                f.timeZone = calendar.timeZone
                f.dateFormat = "yyyy-MM-dd"
                if f.string(from: day) == schedule.date, let at { out.append(at) }
            default:
                break
            }
        }
        return out.filter { $0 >= start.addingTimeInterval(-86_400) }
    }
}

struct ScheduleWeekView: View {
    let rows: [ScheduledRow]
    let select: (String) -> Void
    @Environment(\.dmMetrics) private var m

    private let firstHour = 6.0
    private let lastHour = 24.0

    var body: some View {
        TimelineView(.everyMinute) { context in
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: context.date)
            let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            VStack(alignment: .leading, spacing: m.pt(8)) {
                HStack {
                    Text(verbatim: "This week").font(.dm(13, weight: .semibold)).foregroundStyle(Color.dmInk)
                    Text(verbatim: "next runs of every task").font(.dm(12)).foregroundStyle(Color.dmMuted)
                    Spacer()
                }
                HStack(alignment: .top, spacing: m.pt(4)) {
                    axis
                    ForEach(days, id: \.self) { day in
                        column(day, now: context.date, isToday: calendar.isDate(day, inSameDayAs: context.date))
                    }
                }
            }
            .padding(m.pt(14))
            .background(Color.dmSidebarBg.opacity(0.6), in: RoundedRectangle(cornerRadius: m.radius.panel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: m.radius.panel, style: .continuous).strokeBorder(Color.dmDivider, lineWidth: 1))
        }
    }

    private var slotHeight: CGFloat { m.pt(150) }

    private var axis: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Color.clear.frame(height: m.pt(34))
            ZStack(alignment: .topTrailing) {
                ForEach([6, 12, 18, 24], id: \.self) { hour in
                    Text(verbatim: String(format: "%02d", hour % 24 == 0 ? 24 : hour))
                        .font(.dm(10, design: .monospaced))
                        .foregroundStyle(Color.dmMuted)
                        .offset(y: y(Double(hour)) - m.pt(6))
                }
            }
            .frame(width: m.pt(22), height: slotHeight, alignment: .topTrailing)
        }
    }

    private func y(_ hour: Double) -> CGFloat {
        slotHeight * CGFloat((min(max(hour, firstHour), lastHour) - firstHour) / (lastHour - firstHour))
    }

    private func column(_ day: Date, now: Date, isToday: Bool) -> some View {
        let calendar = Calendar.current
        let events = rows.flatMap { row in
            ScheduleOccurrences.dates(row.task.schedule, days: 7, from: now)
                .filter { calendar.isDate($0, inSameDayAs: day) && !row.task.paused }
                .map { (row: row, date: $0) }
        }
        return VStack(spacing: m.pt(4)) {
            VStack(spacing: 0) {
                Text(day, format: .dateTime.weekday(.abbreviated))
                    .font(.dm(10.5, weight: .semibold))
                    .foregroundStyle(isToday ? Color.dmAccent : Color.dmMuted)
                Text(verbatim: "\(calendar.component(.day, from: day))")
                    .font(.dm(13, weight: .bold))
                    .foregroundStyle(isToday ? Color.dmInk : Color.dmRowText)
            }
            .frame(height: m.pt(30))
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: m.radius.tile, style: .continuous)
                    .fill(isToday ? Color.dmActive : Color.dmBand)
                if isToday {
                    let hour = Double(calendar.component(.hour, from: now)) + Double(calendar.component(.minute, from: now)) / 60
                    Rectangle().fill(Color.dmDanger).frame(height: 1.5).offset(y: y(hour))
                }
                GeometryReader { proxy in
                    ForEach(events, id: \.date) { event in
                        let hour = Double(calendar.component(.hour, from: event.date)) + Double(calendar.component(.minute, from: event.date)) / 60
                        VStack(alignment: .leading, spacing: 0) {
                            Text(event.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                                .font(.dm(9.5, weight: .bold))
                            Text(verbatim: event.row.task.name).font(.dm(9.5)).lineLimit(1)
                        }
                        .foregroundStyle(Color.dmOnAccent)
                        .padding(.horizontal, m.pt(4))
                        .padding(.vertical, m.pt(2))
                        .frame(width: proxy.size.width - m.pt(6), alignment: .leading)
                        .background(Color.dmAccent.opacity(0.9), in: RoundedRectangle(cornerRadius: m.pt(5), style: .continuous))
                        .offset(x: m.pt(3), y: min(y(hour), slotHeight - m.pt(26)))
                        .contentShape(Rectangle())
                        .onTapGesture { select(event.row.id) }
                    }
                }
            }
            .frame(height: slotHeight)
            .clipShape(RoundedRectangle(cornerRadius: m.radius.tile, style: .continuous))
        }
        .frame(maxWidth: .infinity)
    }
}

struct ScheduleFactTiles: View {
    let task: ScheduledTask
    let runs: [ScheduledRun]
    @Environment(\.dmMetrics) private var m

    private var successRate: String {
        let ended = runs.filter { $0.status != .running }
        guard !ended.isEmpty else { return "—" }
        let ok = ended.filter { $0.status == .succeeded }.count
        return "\(ok) of \(ended.count)"
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: m.pt(8)), GridItem(.flexible(), spacing: m.pt(8))], spacing: m.pt(8)) {
            tile("Next run", accent: true) {
                if let next = task.nextRunAt {
                    Text(next, style: .relative)
                } else {
                    Text(verbatim: task.paused ? "Paused" : "—")
                }
            }
            tile("Schedule") { Text(verbatim: task.schedule.describe) }
            tile("Stops after") { Text(verbatim: task.timeout ?? "No limit") }
            tile("Success") { Text(verbatim: successRate) }
        }
    }

    private func tile<V: View>(_ label: String, accent: Bool = false, @ViewBuilder value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: m.pt(4)) {
            Text(verbatim: label.uppercased()).font(.dm(10, weight: .semibold)).kerning(0.5).foregroundStyle(Color.dmMuted)
            value()
                .font(.dm(14, weight: .semibold))
                .foregroundStyle(accent ? Color.dmAccent : Color.dmInk)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(m.pt(10))
        .background(Color.dmContentBg, in: RoundedRectangle(cornerRadius: m.radius.tile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m.radius.tile, style: .continuous).strokeBorder(Color.dmDivider, lineWidth: 1))
    }
}

struct ScheduleRunBars: View {
    let runs: [ScheduledRun]
    @Environment(\.dmMetrics) private var m

    var body: some View {
        let shown = Array(runs.sorted { $0.startedAt < $1.startedAt }.suffix(12))
        let longest = max(shown.map(\.durationMS).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: m.pt(6)) {
            Text(verbatim: "RUNS").font(.dm(10, weight: .semibold)).kerning(0.5).foregroundStyle(Color.dmMuted)
            HStack(alignment: .bottom, spacing: m.pt(4)) {
                ForEach(shown, id: \.id) { run in
                    RoundedRectangle(cornerRadius: m.pt(3), style: .continuous)
                        .fill(run.status == .succeeded ? Color.dmSuccess : run.status == .running ? Color.dmInfo : Color.dmDanger)
                        .frame(height: max(m.pt(4), m.pt(60) * CGFloat(run.durationMS) / CGFloat(longest)))
                        .frame(maxWidth: .infinity)
                        .dmHelp(Duration.milliseconds(run.durationMS).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated)))
                }
                if shown.isEmpty {
                    Text(verbatim: "No runs yet").font(.dm(12)).foregroundStyle(Color.dmMuted)
                }
            }
            .frame(height: m.pt(60), alignment: .bottom)
        }
        .padding(m.pt(10))
        .background(Color.dmContentBg, in: RoundedRectangle(cornerRadius: m.radius.tile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m.radius.tile, style: .continuous).strokeBorder(Color.dmDivider, lineWidth: 1))
    }
}
