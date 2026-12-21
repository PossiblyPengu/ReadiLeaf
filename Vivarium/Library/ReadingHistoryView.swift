import SwiftUI

/// Book Info's **Your history**: every sitting this book has had — on this phone and on BookMaster, one log — newest
/// first: the day, how long it lasted, whether it was read or listened to, and where in the book it stopped, with the
/// first and last time it was read. A book never opened here says so (`ReadingHistory`).
struct ReadingHistorySheet: View {
    let book: Book
    @ObservedObject private var log = ReadingLog.shared
    @Environment(\.dismiss) private var dismiss

    private var history: ReadingHistory { ReadingHistory.of(log.sessions, bookID: book.id) }

    /// The sittings a day at a time, newest day first, each day's own newest first — the list's sections.
    private var days: [(date: Date, sittings: [ReadingHistory.Sitting], minutes: Double)] {
        let calendar = Calendar.current
        var order: [Date] = []
        var grouped: [Date: [ReadingHistory.Sitting]] = [:]
        for sitting in history.sittings {
            let day = calendar.startOfDay(for: sitting.date)
            if grouped[day] == nil { order.append(day) }
            grouped[day, default: []].append(sitting)
        }
        return order.map { day in
            let sittings = grouped[day] ?? []
            return (day, sittings, sittings.reduce(0.0) { $0 + $1.minutes })
        }
    }

    var body: some View {
        let history = self.history
        return NavigationStack {
            Group {
                if history.isEmpty {
                    PTEmpty {
                        Label("Not Read Here Yet", systemImage: "clock")
                    } description: {
                        Text("No sittings with this book yet. Sittings read here and sittings logged on BookMaster both appear here.")
                    }
                } else {
                    PTList(ends: true) {
                        Section {
                            figures(history)
                        }
                        ForEach(days, id: \.date) { day in
                            Section {
                                ForEach(day.sittings) { sitting in row(sitting) }
                            } header: {
                                PTRunningHead(title: Self.dayTitle(day.date),
                                              folio: ReadingStats.duration(minutes: day.minutes))
                            }
                        }
                        Section {
                            Text("Sittings from this iPhone and BookMaster are one history. Removing one takes it out of both.")
                                .font(.caption)
                                .foregroundStyle(Color.ptMuted)
                        }
                    }
                }
            }
            .navigationTitle("Your History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    /// The book in total: how long it has taken, over how many sittings and days, read and listened to — and when it was
    /// first and last read here.
    private func figures(_ history: ReadingHistory) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PTIconTile(systemImage: "clock.arrow.circlepath", size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ReadingStats.duration(minutes: history.minutesTotal))
                        .font(.ptFigure(.title2))
                    Text("over \(history.sittings.count) \(history.sittings.count == 1 ? "sitting" : "sittings") on \(history.days == 1 ? "1 day" : "\(history.days) days")")
                        .font(.caption)
                        .foregroundStyle(Color.ptMuted)
                }
                Spacer(minLength: 0)
            }
            if history.listenMinutes > 0 {
                Text("\(ReadingStats.duration(minutes: history.listenMinutes)) of it listened to")
                    .font(.caption)
                    .foregroundStyle(Color.ptMuted)
            }
            if let first = history.first, let last = history.last {
                Divider().opacity(0.5)
                LabeledContent("First read", value: first.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Last read", value: last.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// One sitting: when, how long, read or listened to, and where it stopped.
    private func row(_ sitting: ReadingHistory.Sitting) -> some View {
        let finishOnly = sitting.finished && sitting.minutes <= 0
        return HStack(spacing: 10) {
            Image(systemName: sitting.audio ? "headphones" : "book.closed.fill")
                .font(.footnote)
                .foregroundStyle(Color.ptAccent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(sitting.date.formatted(date: .omitted, time: .shortened))
                    .font(.subheadline.weight(.medium))
                Text(finishOnly ? "Finished" : (sitting.audio ? "Listened" : "Read"))
                    .font(.caption)
                    .foregroundStyle(Color.ptMuted)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(finishOnly ? "Finished" : ReadingStats.duration(minutes: sitting.minutes))
                    .font(.subheadline)
                    .monospacedDigit()
                if !sitting.stoppedText.isEmpty {
                    Text("stopped at \(sitting.stoppedText)")
                        .font(.caption2)
                        .foregroundStyle(Color.ptMuted)
                }
            }
            .foregroundStyle(Color.ptMuted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(sitting.date.formatted(date: .abbreviated, time: .shortened)), \(finishOnly ? "finished" : "\(sitting.audio ? "listened to" : "read"), \(ReadingStats.duration(minutes: sitting.minutes))")\(sitting.stoppedText.isEmpty ? "" : ", stopped at \(sitting.stoppedText)")")
    }

    /// "Today", "Yesterday", or the day's own name.
    private static func dayTitle(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year())
    }
}
