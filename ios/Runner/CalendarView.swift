import SwiftUI

/// Uses the system's own paging, so a swipe follows the finger.
private struct Pager<Page: View>: View {
    let pages: [Int]
    let current: Int
    /// Measured by the caller. The container’s own height includes the space
    /// behind the navigation bar, and the page would start underneath it.
    let height: CGFloat
    let select: (Int) -> Void
    @ViewBuilder let page: (Int) -> Page
    /// iOS ignores a new position while another pager is being swiped. The day
    /// strip therefore follows the meals from `onChange`, not from a binding.
    @State private var position: Int?

    var body: some View {
        let place = pages.firstIndex(of: current) ?? 0
        // Only the neighbours can come into view during a swipe.
        let built = pages[max(0, place - 1)...min(pages.count - 1, place + 1)]
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(pages, id: \.self) { index in
                    ZStack {
                        if built.contains(index) { page(index) }
                    }
                    .containerRelativeFrame(.horizontal)
                    .frame(height: height)
                    .accessibilityHidden(index != current)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $position)
        .onChange(of: position) { _, index in
            if let index, index != current { select(index) }
        }
        .onChange(of: current, initial: true) { _, index in
            guard position != index else { return }
            // Slide to a neighbour. The pages on a longer way aren't drawn.
            let near = position.map { built.contains($0) } ?? false
            withAnimation(near ? .snappy : nil) { position = index }
        }
    }
}

/// Schedule and the canteen's day strip page through weeks.
struct WeekPager<Page: View>: View {
    @Binding var day: Date
    var range = PagedWeek.timetable
    let height: CGFloat
    @ViewBuilder let page: (Date) -> Page

    var body: some View {
        let current = PagedWeek.index(of: day, in: range)
        Pager(pages: Array(range), current: current, height: height) { index in
            // Keep the weekday, so the canteen stays on the same day.
            day = day.adding(days: (index - current) * 7)
        } page: { index in
            page(PagedWeek.anchor.adding(days: index * 7))
        }
    }
}

/// Pages through the days of a menu. A swipe goes from Friday to Monday.
/// The weekend only has a page while it is open from the day strip.
struct DayPager<Page: View>: View {
    @Binding var day: Date
    let height: CGFloat
    @ViewBuilder let page: (Date) -> Page
    /// Weekends the student swiped away from. Removing one mid-swipe would jump.
    @State private var weekends: Set<Int> = []

    var body: some View {
        let monday = PagedWeek.index(of: day, in: PagedWeek.menu) * 7
        let current = monday + day.weekdayIndex
        let pages = PagedWeek.menu.flatMap { week in
            (0..<7).map { week * 7 + $0 }.filter { index in
                index - week * 7 < 5 || index == current || weekends.contains(index)
            }
        }
        Pager(pages: pages, current: current, height: height) { index in
            if current - monday > 4 { weekends.insert(current) }
            day = PagedWeek.anchor.adding(days: index)
        } page: { index in
            page(PagedWeek.anchor.adding(days: index))
        }
    }
}

/// Pages are numbered from the week the app was opened in.
enum PagedWeek {
    /// Half a year back and a year ahead covers every timetable a course publishes.
    static let timetable = -26...52
    /// Canteens only publish the next few weeks.
    static let menu = -4...8
    static let anchor = Date().monday

    static var menuDays: ClosedRange<Date> {
        anchor.adding(days: menu.lowerBound * 7)...anchor.adding(days: menu.upperBound * 7 + 6)
    }

    static func index(of day: Date, in range: ClosedRange<Int>) -> Int {
        let days = Calendar.current.dateComponents([.day], from: anchor, to: day.monday).day ?? 0
        return min(max(days / 7, range.lowerBound), range.upperBound)
    }
}

/// Keep every teaching day visible at once. Display hours, weekend columns
/// and simultaneous lectures come from the same week model as Android.
/// Every size is explicit. Nested flexible stacks measure their children
/// repeatedly, which makes a swipe stutter.
struct WeekGrid<Notices: View>: View {
    let week: Week
    let bottomInset: CGFloat
    let pickEvent: (CampusEvent) -> Void
    @ViewBuilder let notices: Notices
    @EnvironmentObject private var campus: CampusService
    @ScaledMetric(relativeTo: .caption) private var minimumHour: CGFloat = 46
    @ScaledMetric(relativeTo: .caption2) private var gutter: CGFloat = 42
    private var hours: Int { max(1, week.endHour - week.startHour) }
    private var dates: [Date] { (0..<week.days).map { week.start.adding(days: $0) } }

    var body: some View {
        TimelineView(.everyMinute) { context in
            GeometryReader { page in
                let width = max(1, (page.size.width - gutter - 6) / CGFloat(week.days))
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(dates, id: \.self) { header($0, now: context.date).frame(width: width) }
                    }
                    .padding(.leading, gutter).padding(.bottom, 6)
                    notices
                    Divider()
                    GeometryReader { area in
                        // Fit the whole day when there is room and scroll when there isn't.
                        let hour = max(minimumHour, (area.size.height - bottomInset - 20) / CGFloat(hours))
                        ScrollView {
                            grid(width: width, hour: hour, now: context.date).padding(.vertical, 10)
                        }
                        .contentMargins(.bottom, bottomInset, for: .scrollContent)
                        .refreshable { await campus.send("refreshWeek") }
                    }
                }
            }
        }
    }

    private func header(_ date: Date, now: Date) -> some View {
        let today = date.sameDay(now)
        return VStack(spacing: 2) {
            VStack(spacing: 2) {
                Text(date, format: .dateTime.weekday(.abbreviated))
                    .font(.caption).foregroundStyle(today ? Color.red : Color.secondary)
                Text(date, format: .dateTime.day())
                    .font(.title3.weight(today ? .semibold : .regular))
                    .foregroundStyle(today ? Color.white : Color.primary)
                    .frame(minWidth: 34, minHeight: 34)
                    .background { if today { Circle().fill(.red) } }
            }
            .accessibilityElement(children: .combine)
            ForEach(week.events.filter { $0.marker && $0.touches(date) }) { event in
                Button {
                    pickEvent(event)
                } label: {
                    Text(event.title).font(.caption2.weight(.medium)).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4).padding(.vertical, 3)
                        .background(event.color.opacity(0.2), in: RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain).padding(.horizontal, 1.5)
            }
        }
    }

    private func grid(width: CGFloat, hour: CGFloat, now: Date) -> some View {
        let size = CGSize(width: width * CGFloat(week.days), height: hour * CGFloat(hours))
        return ZStack(alignment: .topLeading) {
            Path { path in
                for line in 0...hours {
                    path.move(to: CGPoint(x: gutter, y: CGFloat(line) * hour))
                    path.addLine(to: CGPoint(x: gutter + size.width, y: CGFloat(line) * hour))
                }
                for line in 0..<week.days {
                    path.move(to: CGPoint(x: gutter + CGFloat(line) * width, y: 0))
                    path.addLine(to: CGPoint(x: gutter + CGFloat(line) * width, y: size.height))
                }
            }
            .stroke(Color.secondary.opacity(0.2), lineWidth: 0.5)
            ForEach(week.startHour..<week.endHour, id: \.self) { value in
                Text(week.start.addingTimeInterval(Double(value) * 3600), format: hourLabel)
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: gutter - 6, height: 16, alignment: .trailing)
                    .offset(y: CGFloat(value - week.startHour) * hour - 8)
                    .accessibilityHidden(true)
            }
            ForEach(dates, id: \.self) { date in
                column(date, size: CGSize(width: width, height: size.height), hour: hour, now: now)
                    .offset(x: gutter + width * CGFloat(dates.firstIndex(of: date) ?? 0))
            }
        }
        .frame(width: gutter + size.width, height: size.height, alignment: .topLeading)
    }

    private func column(_ date: Date, size: CGSize, hour: CGFloat, now: Date) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(week.events.filter { !$0.marker && $0.touches(date) }) { event in
                let top = event.start < date ? 0 : max(0, position(event.start, hour))
                let bottom =
                    event.end >= date.adding(days: 1) ? size.height : min(size.height, position(event.end, hour))
                let left = CGFloat(event.left ?? 0)
                let span = CGFloat((event.right ?? 1) - (event.left ?? 0))
                LectureCard(
                    event: event,
                    size: CGSize(width: max(1, size.width * span - 3), height: max(14, bottom - top - 2)),
                    elapsed: event.elapsed(at: now)
                ) { pickEvent(event) }
                .offset(x: size.width * left + 1.5, y: top + 1)
            }
            let line = position(now, hour)
            if date.sameDay(now), line >= 0, line < size.height {
                // Thin, because it crosses the name of a class that just began.
                ZStack(alignment: .leading) {
                    Rectangle().frame(width: size.width, height: 1)
                    Circle().frame(width: 7, height: 7).offset(x: -3.5)
                }
                .foregroundStyle(.red).frame(height: 7).offset(y: line - 3.5)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    private func position(_ date: Date, _ hour: CGFloat) -> CGFloat {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (CGFloat((parts.hour ?? 0) - week.startHour) + CGFloat(parts.minute ?? 0) / 60) * hour
    }
}

/// "7 AM" or "07:00", depending on the phone's clock.
private let hourLabel: Date.FormatStyle = {
    let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
    return pattern.contains("a") ? .dateTime.hour() : .dateTime.hour().minute()
}()

private struct LectureCard: View {
    let event: CampusEvent
    let size: CGSize
    let elapsed: Double
    let pick: () -> Void
    @ScaledMetric(relativeTo: .caption) private var fontSize: CGFloat = 12

    var body: some View {
        let name = ClassName(event.title, width: size.width - 9, fontSize: fontSize)
        // The name comes first. Room and time only take the lines it leaves.
        let spare = Int((size.height - 8) / (fontSize * 1.25)) - name.lines
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name.text).font(.system(size: fontSize, weight: .semibold)).foregroundStyle(Color.primary)
                if spare > 0 && !event.room.isEmpty { Text(event.room).lineLimit(1) }
                if spare > 1 { Text(event.start, style: .time).lineLimit(1) }
            }
            .font(.system(size: fontSize - 1)).fontWidth(.condensed).foregroundStyle(Color.secondary)
            .padding(.leading, 7).padding(.trailing, 2).padding(.vertical, 4)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background {
                HStack(spacing: 0) {
                    Rectangle().fill(shade(0.95, 0.4)).frame(width: 3)
                    Rectangle().fill(shade(0.18, 0.08))
                }
            }
            // Opaque, or the hour lines run through the text.
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if event.minutes != nil {
                    Image(systemName: "bell.fill").font(.system(size: 9)).foregroundStyle(Color.secondary)
                        .padding(4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Text(event.title) + Text(", ") + Text(event.start, format: .dateTime.weekday(.wide).hour().minute())
                + Text(", " + event.room))
    }

    /// Finished classes fade. A running one fades up to the current time.
    private func shade(_ full: Double, _ past: Double) -> LinearGradient {
        let full = event.color.opacity(full)
        let past = event.color.opacity(past)
        return LinearGradient(
            stops: [
                .init(color: elapsed > 0 ? past : full, location: 0),
                .init(color: elapsed > 0 ? past : full, location: elapsed),
                .init(color: elapsed < 1 ? full : past, location: elapsed),
                .init(color: elapsed < 1 ? full : past, location: 1),
            ], startPoint: .top, endPoint: .bottom)
    }
}

/// Class names take as few lines as possible and are never hyphenated, like
/// on Android. SwiftUI hyphenates a word that is wider than its line, so
/// allow a plain break after every letter when that is needed or saves a line.
@MainActor
struct ClassName {
    let text: String
    let lines: Int
    private static var advances: [CGFloat: [Character: CGFloat]] = [:]

    init(_ title: String, width: CGFloat, fontSize: CGFloat) {
        var known = Self.advances[fontSize] ?? [:]
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold, width: .condensed)
        let letters = title.map { letter -> CGFloat in
            if let advance = known[letter] { return advance }
            let advance = (String(letter) as NSString).size(withAttributes: [.font: font]).width
            known[letter] = advance
            return advance
        }
        Self.advances[fontSize] = known

        let words = zip(title, letters).split { $0.0 == " " }.map { $0.reduce(0) { $0 + $1.1 } }
        let whole = Self.lines(words, gap: known[" "] ?? 0, width: width)
        let split = Self.lines(letters, gap: 0, width: width)
        let anywhere = split < whole || words.contains { $0 > width }
        text = anywhere ? title.map(String.init).joined(separator: "\u{200B}") : title
        lines = anywhere ? split : whole
    }

    private static func lines(_ parts: [CGFloat], gap: CGFloat, width: CGFloat) -> Int {
        var count = 1
        var used: CGFloat = 0
        for part in parts {
            if used > 0 && used + gap + part > width {
                count += 1
                used = part
            } else {
                used += (used > 0 ? gap : 0) + part
            }
        }
        return count
    }
}
