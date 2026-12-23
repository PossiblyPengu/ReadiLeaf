import SwiftUI

/// Quest Log's locked room, drawn natively inside the chat. It asks for Quest Log's passphrase when this phone
/// holds no key (the same passphrase Quest Log's page takes), asks which reader this is when BookMaster could not
/// say, and then draws the room as Quest Log's page does: its messages opened on this phone, with reactions,
/// typing and "Seen". The chat header's lock forgets the passphrase; BookMaster never holds the room's words.
struct BMQuestLogRoomView: View {
    @Environment(\.scenePhase) private var scenePhase
    let model: BMQuestLogRoomModel
    let knownRole: String?
    let meName: String?
    let partnerName: String?

    @State private var passphrase = ""
    @State private var draft = ""
    @State private var sendError: String?
    @State private var confirmDelete: String?
    private let bookMaster = BookMaster.shared

    private var taskKey: String {
        "\(scenePhase == .active)|\(model.isOpen)|\(bookMaster.isLinked)|\(knownRole ?? "")|\(meName ?? "")|\(partnerName ?? "")"
    }

    private var emptyTitle: String {
        model.partnerTitle.map { "Say hello to \($0)" } ?? "Quest Log"
    }

    private let emptyText = "Only the two of you can read this room: it is locked end to end, on your own devices."

    private var deleteBinding: Binding<Bool> {
        Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })
    }

    var body: some View {
        Group {
            switch model.stage {
            case .locked: gate
            case .role: roleStep
            case .open: room
            }
        }
        .ptPage()
        .task(id: taskKey) { await run() }
        .onChange(of: model.isOpen) { _, open in
            if !open {
                passphrase = ""
                draft = ""
                sendError = nil
                confirmDelete = nil
            }
        }
        .onDisappear {
            Task { @MainActor in await model.stopTyping() }
        }
    }

    // MARK: The passphrase step

    private var gate: some View {
        ScrollView {
            VStack(spacing: 18) {
                PTIconTile(systemImage: "lock.fill", size: 56)
                VStack(spacing: 8) {
                    Text("Quest Log’s Room Is Locked")
                        .font(.ptDisplay(.title2))
                        .multilineTextAlignment(.center)
                    Text("Enter the passphrase that opens Quest Log’s room. It stays on this phone until you lock the room or sign out, and the room’s words are opened here — BookMaster never sees them.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ptMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 10) {
                    SecureField("Quest Log passphrase", text: $passphrase)
                        .font(.body)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { unlock() }
                        .disabled(model.working)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.ptCard)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.ptHairline, lineWidth: 0.6)
                        }
                        .accessibilityLabel("Quest Log passphrase")
                    if let gateError = model.gateError {
                        Text(gateError)
                            .font(.footnote)
                            .foregroundStyle(Color.ptDanger)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel("Error: \(gateError)")
                    }
                    Button {
                        unlock()
                    } label: {
                        Text(model.working ? "Unlocking…" : "Unlock Room")
                            .frame(maxWidth: .infinity)
                    }
                    .ptButtonStyle(prominent: true)
                    .disabled(model.working || passphrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Unlock Quest Log’s room")
                    if model.openingRemembered {
                        HStack(spacing: 6) {
                            ProgressView()
                            Text("Opening your room…")
                                .font(.footnote)
                                .foregroundStyle(Color.ptMuted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 28)
            .ptReadableWidth(440)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: The role step

    private var roleStep: some View {
        ScrollView {
            VStack(spacing: 18) {
                PTIconTile(systemImage: "person.2.fill", size: 56)
                VStack(spacing: 8) {
                    Text("Which Reader Are You?")
                        .font(.ptDisplay(.title2))
                        .multilineTextAlignment(.center)
                    Text("This phone doesn’t yet know which reader you are in Quest Log’s room. Pick the role you use on Quest Log; it is remembered with the passphrase on this phone.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ptMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                VStack(spacing: 10) {
                    ForEach(BMQuestRole.allCases) { role in
                        Button {
                            model.choose(role)
                        } label: {
                            HStack(spacing: 12) {
                                PTIconTile(systemImage: symbol(role), size: 34)
                                Text(role.title)
                                    .font(.ptSerif(.headline))
                                    .foregroundStyle(Color.primary)
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.ptMuted)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .ptCard(cornerRadius: 20, trim: false)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(role.title)
                        .accessibilityHint("Opens Quest Log’s room as this reader")
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 28)
            .ptReadableWidth(440)
        }
    }

    private func symbol(_ role: BMQuestRole) -> String {
        switch role {
        case .giver: return "gift.fill"
        case .adventurer: return "figure.hiking"
        }
    }

    // MARK: The room

    private var room: some View {
        VStack(spacing: 0) {
            BMChatThread(rows: model.rows(),
                         emptyTitle: emptyTitle, emptyText: emptyText,
                         complete: true, loadingOlder: false, olderError: nil,
                         typing: model.otherTyping, receipt: model.receipt, nudge: model.sent,
                         onLoadOlder: {}, onReact: react,
                         onDelete: { line in confirmDelete = line.id })
            BMChatComposer(draft: $draft, partnerName: model.partnerTitle,
                           placeholder: "Write something private…",
                           sending: model.sending, error: sendError ?? model.actionError,
                           onSend: send, onType: typed)
        }
        .confirmationDialog("Delete this message?", isPresented: deleteBinding, titleVisibility: .visible) {
            Button("Delete for Both of You", role: .destructive) {
                guard let id = confirmDelete else { return }
                confirmDelete = nil
                Task { await model.delete(id) }
            }
            Button("Cancel", role: .cancel) { confirmDelete = nil }
        } message: {
            Text("It will be removed for both of you. This can’t be undone.")
        }
    }

    // MARK: Acting

    private func run() async {
        guard bookMaster.isLinked, scenePhase == .active else { return }
        await model.start(knownRole: knownRole, meName: meName, partnerName: partnerName)
        guard model.isOpen else { return }
        await model.refresh()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { break }
            await model.refresh()
        }
    }

    private func unlock() {
        let phrase = passphrase
        guard !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !model.working else { return }
        Task { @MainActor in
            await model.unlock(phrase)
            if model.stage != .locked { passphrase = "" }
        }
    }

    private func typed() {
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        model.noteTyping()
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !model.sending else { return }
        sendError = nil
        draft = ""
        Task { @MainActor in
            do {
                try await model.send(text)
            } catch let error as BMQuestLogClientError {
                sendError = error.errorDescription
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draft = text }
            } catch {
                sendError = "That message could not be sent. Try again in a moment."
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draft = text }
            }
        }
    }

    private func react(_ line: BMChatLine, _ emoji: String, on: Bool) {
        Task { @MainActor in await model.react(line.id, emoji, on: on) }
    }
}
