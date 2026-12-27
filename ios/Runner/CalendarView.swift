import SwiftUI

/// Keep every teaching day visible at once. Display hours, weekend columns
/// and simultaneous lectures come from the same week model as Android.
struct TimeGrid: View {
    let week: Week
    let availableHeight: CGFloat
    let pickEvent: (CampusEvent) -> Void
    @ScaledMetric(relativeTo: .caption) private var minimumHour: CGFloat = 52
    private let headerHeight: CGFloat = 56
    private let gutter: CGFloat = 38
    private var hours: Int { max(1, week.endHour - week.startHour) }
    private var hourHeight: CGFloat {
        max(minimumHour, (availableHeight - headerHeight - 12) / CGFloat(hours))
    }
    private var height: CGFloat { CGFloat(hours) * hourHeight }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(week.events.filter(\.marker)) { event in
                Button {
                    pickEvent(event)
                } label: {
                    HStack {
                        Text(event.start, format: .dateTime.weekday(.abbreviated))
                        Text(event.title).bold()
                    }.font(.subheadline)
                }.padding(.horizontal)
            }
            GeometryReader { geometry in
                let width = (geometry.size.width - gutter) / CGFloat(week.days)
                HStack(alignment: .top, spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        Color.clear
                        ForEach(week.startHour...week.endHour, id: \.self) { hour in
                            Text(String(format: "%02d:00", hour))
                                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                .lineLimit(1).minimumScaleFactor(0.75)
                                .offset(y: headerHeight + CGFloat(hour - week.startHour) * hourHeight - 7)
                        }
                    }.padding(.trailing, 4).frame(width: gutter)
                    ForEach(0..<week.days, id: \.self) { index in
                        column(week.start.adding(days: index), width: width)
                    }
                }
            }.frame(height: headerHeight + height + 10)
        }.padding(.trailing, 4)
    }

    private func column(_ date: Date, width: CGFloat) -> some View {
        let today = date.sameDay(Date())
        return VStack(spacing: 0) {
            VStack(spacing: 2) {
                Text(date, format: .dateTime.weekday(.abbreviated))
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(date, format: .dateTime.day())
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(today ? Color.white : Color.primary)
                    .frame(width: 28, height: 28)
                    .background(today ? Color.red : .clear, in: Circle())
            }
            .accessibilityElement(children: .combine)
            .frame(width: width, height: headerHeight)
            ZStack(alignment: .topLeading) {
                Color.clear
                Rectangle().fill(Color.secondary.opacity(0.18)).frame(width: 0.5, height: height)
                ForEach(0...hours, id: \.self) { hour in
                    Divider().offset(y: CGFloat(hour) * hourHeight)
                }
                ForEach(
                    week.events.filter {
                        !$0.marker && $0.start < date.adding(days: 1) && $0.end > date
                    }
                ) { event in
                    let top = event.start < date ? 0 : max(0, position(event.start))
                    let bottom = event.end >= date.adding(days: 1) ? height : min(height, position(event.end))
                    let left = CGFloat(event.left ?? 0)
                    let span = CGFloat((event.right ?? 1) - (event.left ?? 0))
                    lecture(event, width: width * span - 3, height: bottom - top - 2)
                        .offset(x: width * left + 1.5, y: top + 1)
                }
                if today {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let now = position(context.date)
                        if now >= 0 && now < height {
                            Rectangle().fill(.red).frame(height: 1)
                                .overlay(alignment: .leading) { Circle().fill(.red).frame(width: 6, height: 6) }
                                .offset(y: now).allowsHitTesting(false)
                        }
                    }
                }
            }.frame(width: width, height: height)
        }
    }

    private func lecture(_ event: CampusEvent, width: CGFloat, height: CGFloat) -> some View {
        Button {
            pickEvent(event)
        } label: {
            ViewThatFits(in: .vertical) {
                contents(event, room: true, time: true)
                contents(event, room: true, time: false)
                contents(event, room: false, time: false)
            }
            .padding(.leading, 5).padding(.trailing, 2).padding(.vertical, 4)
            .frame(width: max(1, width), height: max(14, height), alignment: .topLeading)
            .clipped()
            .background(event.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
            .overlay(alignment: .leading) { Capsule().fill(event.color).frame(width: 2.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Text(event.title) + Text(", ") + Text(event.start, format: .dateTime.weekday(.wide).hour().minute())
                + Text(", " + event.room))
    }

    private func contents(_ event: CampusEvent, room: Bool, time: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(event.title).font(.caption.bold()).fontWidth(.condensed)
                .lineLimit(3).allowsTightening(true).minimumScaleFactor(0.86)
                .foregroundStyle(Color.primary)
            if room && !event.room.isEmpty {
                Text(event.room).font(.caption2).lineLimit(1).foregroundStyle(Color.secondary)
            }
            if time {
                Text(event.start, style: .time).font(.caption2.monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Color.secondary)
            }
        }
    }

    private func position(_ date: Date) -> CGFloat {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (CGFloat((parts.hour ?? 0) - week.startHour) + CGFloat(parts.minute ?? 0) / 60) * hourHeight
    }
}
