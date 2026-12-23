import SwiftUI

/// Logging reading on a book's BookMaster page: where you are, set with BookMaster's own quick chips and
/// "Finish"; how long you read, typed in or counted by a reading timer; and the Log button that writes it
/// through the bridge's session and progress routes. It answers with what the log did — the new progress, the
/// new sitting and any badge — for the page to show at once.
struct BMReadingLogSheet: View {
    let row: BMShelfRow
    let ref: BMBookRef
    let format: String
    let onLogged: (BMReadingLog.Receipt) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String?
    @State private var duration = ""
    @State private var saving = false
    @State private var failure: String?
    @State private var timer = BMReadingTimer()
    @State private var now = Date()
    private let bookMaster = BookMaster.shared

    var body: some View {
        let log = BMReadingLog(row)
        let plan = log.plan(draft: draft)
        NavigationStack {
            PTForm {
                Section {
                    field(log, plan)
                    chips(log, plan)
                } footer: {
                    Text("It goes to BookMaster as your bookmark — a stretch further on logs a sitting, and the last page finishes the book.")
                }
                Section(head: "How long you read") {
                    TextField("Minutes (optional)", text: $duration)
                        .keyboardType(.numberPad)
                        .onChange(of: duration) { _, text in fill(log, text) }
                    timerRow(log)
                }
                Section {
                    submit(log, plan)
                    if let failure {
                        Text(failure)
                            .font(.footnote)
                            .foregroundStyle(Color.ptDanger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .navigationTitle("Log Reading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear { now = Date() }
            .task(id: timer.state == .running) {
                guard timer.state == .running else { return }
                while !Task.isCancelled {
                    now = Date()
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// The field: BookMaster's own — where you are, in the units the copy goes by — with the end beside it and
    /// the way back to the bookmark once something is typed.
    @ViewBuilder
    private func field(_ log: BMReadingLog, _ plan: BMReadingLog.Plan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(log.heading)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(Color.ptMuted)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField(log.spell(log.here), text: Binding(
                    get: { draft ?? log.spell(log.here) },
                    set: { draft = $0 }
                ))
                    .font(.ptFigure(.title3))
                    .keyboardType(log.timed ? .numbersAndPunctuation : .numberPad)
                    .accessibilityLabel(log.timed ? "Minutes listened" : log.audio ? "Percent through" : "Current page")
                if plan.tooFar, let ceiling = log.ceiling {
                    Text("max \(log.spell(ceiling))")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ptDanger)
                } else if let suffix = log.suffix {
                    Text(suffix)
                        .font(.footnote)
                        .foregroundStyle(Color.ptMuted)
                }
            }
            if draft != nil {
                Button { draft = nil } label: {
                    Label("Back to Your Bookmark", systemImage: "arrow.uturn.backward")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.ptAccent)
            }
        }
        .padding(.vertical, 4)
    }

    /// BookMaster's quick stretches, the Finish chip when the book has an end, and how each sets the field:
    /// a stretch is added to what is typed (or the bookmark) and held to the end of the book.
    private func chips(_ log: BMReadingLog, _ plan: BMReadingLog.Plan) -> some View {
        BMFlow(spacing: 8) {
            ForEach(log.offered, id: \.self) { step in
                Button { add(step, to: log, plan) } label: {
                    Text(log.stepLabel(step)).font(.footnote.weight(.semibold)).ptChip(false)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(log.stepName(step))
            }
            if log.finishOffered, let ceiling = log.ceiling {
                Button { draft = log.spell(ceiling) } label: {
                    Text("Finish").font(.footnote.weight(.semibold)).ptChip(plan.finishing)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(plan.finishing ? .isSelected : [])
                .accessibilityLabel("Finish book")
            }
        }
        .padding(.vertical, 4)
    }

    private func add(_ step: Double, to log: BMReadingLog, _ plan: BMReadingLog.Plan) {
        let base = plan.typed && !plan.tooFar ? plan.next : log.here
        draft = log.spell(log.adding(step, to: base))
    }

    /// The reading timer: counts up while you read — Start, Pause, Done — and Done brings the minutes read
    /// into the form, with the end of the sitting set a little on from where you are while the field still
    /// shows the bookmark.
    @ViewBuilder
    private func timerRow(_ log: BMReadingLog) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(timer.clock(at: now))
                    .font(.ptFigure(.title3))
                    .monospacedDigit()
                    .foregroundStyle(timer.state == .running ? Color.ptAccent : Color.primary)
                    .accessibilityLabel("Reading timer")
                    .accessibilityValue("\(timer.minutes(at: now)) minutes")
                Spacer(minLength: 0)
                timerButtons(log)
            }
            Text(timerLine)
                .font(.caption)
                .foregroundStyle(Color.ptMuted)
        }
        .padding(.vertical, 4)
    }

    private var timerLine: String {
        switch timer.state {
        case .idle: return "Start the timer and press Done when you stop — the minutes go in above."
        case .running: return "Timing your reading."
        case .paused: return "Paused."
        }
    }

    @ViewBuilder
    private func timerButtons(_ log: BMReadingLog) -> some View {
        switch timer.state {
        case .idle:
            Button("Start") {
                now = Date()
                timer.start(at: now)
            }
            .ptButtonStyle()
        case .running:
            Button("Pause") {
                now = Date()
                timer.pause(at: now)
            }
            .ptButtonStyle()
            Button("Done") { done(log) }
                .ptButtonStyle(prominent: true)
        case .paused:
            Button("Resume") {
                now = Date()
                timer.start(at: now)
            }
            .ptButtonStyle()
            Button("Done") { done(log) }
                .ptButtonStyle(prominent: true)
        }
    }

    private func done(_ log: BMReadingLog) {
        now = Date()
        let minutes = timer.minutes(at: now)
        timer.reset()
        guard minutes > 0 else { return }
        duration = String(minutes)
        if draft == nil {
            let end = log.defaultEnd()
            if end != log.here { draft = log.spell(end) }
        }
    }

    /// Minutes typed in while the field still shows the bookmark propose the end of the sitting — about half an
    /// hour on, a little less for an audiobook's percent, held to the end of the book — so how long you read can
    /// be logged without a number typed into the field.
    private func fill(_ log: BMReadingLog, _ text: String) {
        guard draft == nil, let minutes = Int(text.trimmingCharacters(in: .whitespaces)), minutes > 0 else { return }
        let end = log.defaultEnd()
        if end != log.here { draft = log.spell(end) }
    }

    /// The one button that matters: what it says is what saving does — the stretch it logs, the place it
    /// moves to, or the finish — and it stays quiet until the field holds something to save.
    private func submit(_ log: BMReadingLog, _ plan: BMReadingLog.Plan) -> some View {
        Button { save(log, plan) } label: {
            Label(plan.label, systemImage: plan.kind == .finished ? "checkmark.seal.fill" : "checkmark")
                .frame(maxWidth: .infinity)
        }
        .ptButtonStyle(prominent: true)
        .disabled(!plan.usable || saving)
    }

    private func save(_ log: BMReadingLog, _ plan: BMReadingLog.Plan) {
        guard plan.usable, !saving else { return }
        let typed = Int(duration.trimmingCharacters(in: .whitespaces))
        let steps = log.steps(plan, duration: typed)
        guard !steps.isEmpty else { return }
        saving = true
        failure = nil
        Task {
            do {
                var sitting: BMSitting?
                var badges: [BMAchievement] = []
                for step in steps {
                    switch step {
                    case let .session(percentStart: start, percentEnd: end, listenedStart: listenedStart,
                                      listenedEnd: listenedEnd, duration: minutes):
                        let answer = try await bookMaster.logSession(
                            ref: ref, percentStart: start, percentEnd: end,
                            listenedStart: listenedStart, listenedEnd: listenedEnd,
                            duration: minutes, clientId: UUID())
                        sitting = answer.session
                        badges += answer.newAchievements
                    case let .progress(percent: percent, status: status, listenedMinutes: listenedMinutes):
                        badges += try await bookMaster.logProgress(
                            ref: ref, percent: percent, format: format, status: status,
                            listenedMinutes: listenedMinutes)
                    }
                }
                let receipt = log.receipt(plan, session: sitting, badges: badges, title: ref.title)
                onLogged(receipt)
                dismiss()
            } catch {
                self.failure = error.localizedDescription
                saving = false
            }
        }
    }
}
