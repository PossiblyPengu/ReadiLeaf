import SwiftUI

/// The chat: BookMaster's shared room and Quest Log's locked room, both drawn natively — the conversation with
/// the other reader, the box to write in, what a held message offers, and "Seen" as the other reader reads.
/// Quest Log's room asks for its passphrase and opens its words here (`BMQuestLogRoomView`, `BMQuestLogRoom.swift`,
/// `BMQuestLogChat.swift`, `BMQuestLogCrypto.swift`); BookMaster never holds them. The unread dot on the floating
/// button and in the notices clears while this is open, and new messages arrive while it is open without a reload.
struct BMChatScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var room: BMChatRoom = .us
    @State private var view: BMChatView?
    @State private var questLog = BMQuestLogRoomModel()
    @State private var held: [BMChatMessage] = []
    @State private var failure: String?
    @State private var draft = ""
    @State private var sending = false
    @State private var sendError: String?
    @State private var chatError: String?
    @State private var olderComplete: Bool?
    @State private var olderLoading = false
    @State private var olderError: String?
    @State private var confirmDelete: BMChatMessage?
    @State private var removing = false
    @State private var typing = false
    @State private var typingTask: Task<Void, Never>?
    @State private var marked = 0
    @State private var lastTypedAt = Date.distantPast
    @State private var nudge = 0
    @State private var cameFrom = "library"
    private let bookMaster = BookMaster.shared
    private let notifier = Notifier.shared

    private var partnerName: String? {
        guard let name = view?.partner?.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else { return nil }
        return name
    }

    /// The name the header shows: BookMaster's for the shared room; for Quest Log's, BookMaster's or the one
    /// its room was given before.
    private var titleName: String? {
        if room == .questLog { return partnerName ?? questLog.partnerTitle }
        return partnerName
    }

    /// While the shared room is in front: whether the other reader types there. While Quest Log's room is:
    /// whether they type in its own room, by Quest Log's beat.
    private var isTyping: Bool {
        room == .us ? typing : questLog.otherTyping
    }

    /// What the last thing you said wears: "Seen" once the other reader has read up to it, else "Sent".
    private var receipt: BMChatReceipt? {
        guard view?.partner != nil, let me = view?.me.id,
              let last = held.last(where: { $0.userId == me }) else { return nil }
        return BMChatReceipt(messageID: String(last.id), seen: last.id <= (view?.read.theirs ?? 0))
    }

    private var emptyTitle: String {
        partnerName.map { "Say hello to \($0)" } ?? "Chat"
    }

    private var emptyText: String {
        partnerName != nil
            ? "It reaches them wherever they are — BookMaster, Kindred, Quest Log or Vivarium Reader."
            : "You are the only one here so far. This fills in once your partner has a BookMaster account."
    }

    private var pollKey: String {
        "\(room.rawValue)|\(scenePhase == .active)|\(bookMaster.isLinked)"
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })
    }

    var body: some View {
        NavigationStack {
            Group {
                if bookMaster.isLinked {
                    VStack(spacing: 0) {
                        roomPicker
                        if room == .us {
                            usRoom
                        } else {
                            questLogRoom
                        }
                    }
                } else {
                    ScrollView { BMLinkPrompt().padding(16).ptReadableWidth() }
                        .ptPage()
                }
            }
            .ptPage()
            .navigationTitle("Chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Label("Close", systemImage: "xmark")
                    }
                    .accessibilityLabel("Close chat")
                }
                ToolbarItem(placement: .principal) { chatTitle }
                if room == .questLog, questLog.stage != .locked {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { lockQuestLog() } label: {
                            Label("Lock Room", systemImage: "lock")
                        }
                        .accessibilityLabel("Lock Quest Log’s room")
                    }
                }
            }
        }
        .confirmationDialog("Delete this message?", isPresented: deleteBinding, titleVisibility: .visible) {
            Button("Delete for Both of You", role: .destructive) {
                if let message = confirmDelete { delete(message) }
            }
            Button("Cancel", role: .cancel) { confirmDelete = nil }
        } message: {
            Text("It will be removed for both of you. This can’t be undone.")
        }
        .onAppear {
            if bookMaster.place != "chat" { cameFrom = bookMaster.place }
            bookMaster.place = "chat"
            notifier.noteChatOpened()
        }
        .onDisappear {
            typingTask?.cancel()
            bookMaster.place = cameFrom
        }
        // a message arriving while the chat is the one in view is read as it comes: its dot stays away
        .onChange(of: notifier.chatUnread?.id) { _, id in
            if id != nil { notifier.noteChatOpened() }
        }
        // the link went while the chat was open: Quest Log's room locks and forgets its passphrase
        .onChange(of: bookMaster.isLinked) { _, linked in
            if !linked { questLog.lock() }
        }
        .task(id: pollKey) { await poll() }
    }

    // MARK: Header and rooms

    private var chatTitle: some View {
        VStack(spacing: 1) {
            Text(titleName ?? "Chat")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if isTyping {
                Text("is typing…")
                    .font(.caption)
                    .foregroundStyle(Color.ptMuted)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(titleName.map { "Chat with \($0)" } ?? "Chat")
    }

    private var roomPicker: some View {
        Picker("Rooms", selection: $room) {
            ForEach(BMChatRoom.allCases) { room in
                Text(room.title).tag(room)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityLabel("Rooms")
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    // MARK: The shared room

    @ViewBuilder
    private var usRoom: some View {
        if let view {
            VStack(spacing: 0) {
                BMChatThread(rows: BMChat.rows(BMChat.lines(held, mine: view.me.id), calendar: .current),
                             emptyTitle: emptyTitle, emptyText: emptyText,
                             complete: olderComplete ?? view.complete, loadingOlder: olderLoading,
                             olderError: olderError, typing: typing, receipt: receipt, nudge: nudge,
                             onLoadOlder: { Task { await loadOlder() } },
                             onReact: react, onDelete: { line in
                                 if let id = Int(line.id), let message = held.first(where: { $0.id == id }) {
                                     confirmDelete = message
                                 }
                             })
                BMChatComposer(draft: $draft, partnerName: partnerName, sending: sending,
                               error: sendError ?? chatError, onSend: send, onType: typed)
            }
        } else if let failure {
            BMFailure(message: failure) { Task { await load() } }
                .padding(.horizontal, 18)
        } else {
            BMLoading()
        }
    }

    /// Quest Log's locked room, drawn natively in the chat: its passphrase step when this phone holds no key,
    /// and its own messages, reactions, typing and "Seen" once open. The header's lock forgets the passphrase.
    private var questLogRoom: some View {
        BMQuestLogRoomView(model: questLog, knownRole: view?.questLogRole,
                           meName: view?.me.displayName, partnerName: partnerName)
    }

    // MARK: Polling

    /// While the app is active: the shared room loads first (its answer also names the reader's Quest Log role
    /// and the pair), then asks again every five seconds while it is in front. A failed look leaves what is
    /// held as it was.
    private func poll() async {
        guard bookMaster.isLinked, scenePhase == .active else { return }
        if view == nil { await load() } else if room == .us { await refresh() }
        guard room == .us else { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { break }
            await refresh()
        }
    }

    /// Lock Quest Log's room from the header: it stops typing, then forgets the passphrase and role.
    private func lockQuestLog() {
        Task { @MainActor in
            await questLog.stopTyping()
            questLog.lock()
        }
    }

    private func load() async {
        failure = nil
        do {
            let fresh = try await bookMaster.fetchChat(limit: BMChat.pageSize)
            apply(fresh, replacing: true)
        } catch {
            if view == nil { failure = error.localizedDescription }
        }
    }

    private func refresh() async {
        do {
            let fresh = try await bookMaster.fetchChat(limit: BMChat.pageSize)
            apply(fresh, replacing: false)
        } catch {
            if view == nil { failure = error.localizedDescription }
        }
    }

    private func apply(_ fresh: BMChatView, replacing: Bool) {
        let merged = BMChat.replaceNewest(held, page: fresh.messages, pageSize: BMChat.pageSize)
        held = merged
        var next = fresh
        next.messages = merged
        view = next
        failure = nil
        if replacing {
            olderComplete = nil
            olderError = nil
            olderLoading = false
        }
        updateTyping(fresh.typing)
        if let newest = merged.last?.id { reportRead(newest) }
    }

    /// "I have seen everything up to here." Never backwards; a failed report is tried again on the next look.
    private func reportRead(_ newest: Int) {
        guard room == .us, scenePhase == .active, newest > 0,
              newest > (view?.read.mine ?? 0), newest > marked else { return }
        marked = newest
        Task { @MainActor in
            do {
                try await bookMaster.markChatRead(upTo: newest)
                if var current = view {
                    current.read.mine = max(current.read.mine, newest)
                    view = current
                }
            } catch {
                if marked == newest { marked = 0 }
            }
        }
    }

    private func updateTyping(_ milliseconds: Double) {
        typingTask?.cancel()
        typingTask = nil
        guard milliseconds > 0 else {
            typing = false
            return
        }
        typing = true
        let hold = min(max(milliseconds / 1000 + 2, 0.5), 12)
        typingTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000))
            guard !Task.isCancelled else { return }
            typing = false
        }
    }

    // MARK: Acting

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        sendError = nil
        chatError = nil
        draft = ""
        lastTypedAt = .distantPast
        Task { @MainActor in
            defer { sending = false }
            do {
                let message = try await bookMaster.sendChat(text)
                held = BMChat.adding(message, to: held)
                if var current = view {
                    current.read.mine = max(current.read.mine, message.id)
                    current.messages = held
                    view = current
                }
                marked = max(marked, message.id)
                nudge += 1
            } catch {
                sendError = error.localizedDescription
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draft = text }
            }
        }
    }

    /// Words going into the box are said to the other reader every few seconds, not on every key.
    private func typed() {
        guard room == .us, !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let now = Date()
        guard now.timeIntervalSince(lastTypedAt) >= 3 else { return }
        lastTypedAt = now
        Task { @MainActor in try? await bookMaster.chatTyping(true) }
    }

    private func react(_ line: BMChatLine, _ emoji: String, on: Bool) {
        guard let id = Int(line.id), let me = view?.me.id else { return }
        chatError = nil
        let before = held.first { $0.id == id }?.reactions
        applyReactions(id, BMChat.toggled(before, emoji: emoji, user: me, on: on))
        Task { @MainActor in
            do {
                let settled = try await bookMaster.reactToChatMessage(id, emoji: emoji, on: on)
                applyReactions(id, settled)
            } catch {
                applyReactions(id, before)
                chatError = "That reaction did not go through."
            }
        }
    }

    private func applyReactions(_ id: Int, _ reactions: [String: [String]]?) {
        let value = reactions?.isEmpty == true ? nil : reactions
        if let i = held.firstIndex(where: { $0.id == id }) { held[i].reactions = value }
        if var current = view, let j = current.messages.firstIndex(where: { $0.id == id }) {
            current.messages[j].reactions = value
            view = current
        }
    }

    private func delete(_ message: BMChatMessage) {
        confirmDelete = nil
        guard !removing else { return }
        removing = true
        chatError = nil
        Task { @MainActor in
            defer { removing = false }
            do {
                try await bookMaster.removeChatMessage(message.id)
                held.removeAll { $0.id == message.id }
                if var current = view {
                    current.messages.removeAll { $0.id == message.id }
                    view = current
                }
            } catch {
                chatError = "That could not be deleted. Try again in a moment."
            }
        }
    }

    private func loadOlder() async {
        guard let first = held.first, !olderLoading else { return }
        olderLoading = true
        olderError = nil
        defer { olderLoading = false }
        do {
            let page = try await bookMaster.fetchChat(before: first.id, limit: BMChat.pageSize)
            held = BMChat.prependOlder(held, older: page.messages)
            if var current = view {
                current.messages = held
                view = current
            }
            olderComplete = page.complete
        } catch {
            olderError = "Could not load earlier messages."
        }
    }
}

// MARK: - The thread

/// The conversation, oldest first, with the newest at the foot. It stays with the newest as messages arrive unless
/// the reader has scrolled up to read, when it leaves them where they are and offers a way back down.
struct BMChatThread: View {
    let rows: [BMChatRow]
    let emptyTitle: String
    let emptyText: String
    let complete: Bool
    let loadingOlder: Bool
    let olderError: String?
    let typing: Bool
    let receipt: BMChatReceipt?
    let nudge: Int
    let onLoadOlder: () -> Void
    let onReact: (BMChatLine, String, Bool) -> Void
    let onDelete: (BMChatLine) -> Void

    @State private var atBottom = true
    @State private var missed = 0
    @State private var bottomY: CGFloat = 0
    @State private var viewport: CGFloat = 0

    private let bottomID = "bmchat-bottom"
    private let scrollSpace = "bmchat-scroll"

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        older
                        if rows.isEmpty {
                            if !typing {
                                BMChatEmpty(title: emptyTitle, systemImage: "bubble.left.and.bubble.right",
                                            description: emptyText)
                            }
                        } else {
                            ForEach(rows, id: \.id) { row in
                                messageRow(row)
                            }
                        }
                        if typing { BMChatTypingRow() }
                        Color.clear
                            .frame(height: 1)
                            .id(bottomID)
                            .background(GeometryReader { geo in
                                Color.clear.preference(key: BMChatBottomKey.self,
                                                       value: geo.frame(in: .named(scrollSpace)).maxY)
                            })
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 18)
                }
                .coordinateSpace(name: scrollSpace)
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .background(GeometryReader { geo in
                    Color.clear.preference(key: BMChatViewportKey.self, value: geo.size.height)
                })
                .onPreferenceChange(BMChatBottomKey.self) { y in
                    bottomY = y
                    checkBottom()
                }
                .onPreferenceChange(BMChatViewportKey.self) { h in
                    viewport = h
                    checkBottom()
                }
                .onChange(of: rows.last?.id) { old, new in
                    newestChanged(from: old, to: new, proxy: proxy)
                }
                .onChange(of: rows.first?.id) { old, new in
                    oldestChanged(from: old, to: new, proxy: proxy)
                }
                .onChange(of: nudge) { _, _ in jump(proxy: proxy, animated: true) }
                .onChange(of: typing) { _, on in
                    if on, atBottom { jump(proxy: proxy, animated: true) }
                }

                if !atBottom {
                    jumpButton(proxy: proxy)
                        .padding(.trailing, 14)
                        .padding(.bottom, 12)
                }
            }
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private var older: some View {
        if !complete, !rows.isEmpty {
            VStack(spacing: 6) {
                if let olderError {
                    Text(olderError)
                        .font(.footnote)
                        .foregroundStyle(Color.ptDanger)
                    Button(action: onLoadOlder) {
                        Text("Try Again").font(.footnote.weight(.semibold))
                    }
                    .ptButtonStyle()
                } else {
                    Button(action: onLoadOlder) {
                        if loadingOlder {
                            ProgressView()
                        } else {
                            Text("Earlier messages").font(.footnote.weight(.semibold))
                        }
                    }
                    .disabled(loadingOlder)
                    .ptButtonStyle()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
    }

    private func messageRow(_ row: BMChatRow) -> some View {
        let line = row.line
        let shownReceipt = receipt?.messageID == line.id ? receipt : nil
        return VStack(spacing: 5) {
            if row.stamp { BMChatStamp(date: line.date) }
            HStack(alignment: .bottom, spacing: 0) {
                if line.mine { Spacer(minLength: 44) }
                VStack(alignment: line.mine ? .trailing : .leading, spacing: 4) {
                    BMChatBubble(line: line, onReact: onReact, onDelete: onDelete)
                    if !line.reactions.isEmpty {
                        BMChatReactions(reactions: line.reactions, line: line, onReact: onReact)
                    }
                    if let shownReceipt { BMChatReceiptRow(receipt: shownReceipt) }
                }
                if !line.mine { Spacer(minLength: 44) }
            }
        }
        .id(line.id)
    }

    private func jumpButton(proxy: ScrollViewProxy) -> some View {
        Button {
            jump(proxy: proxy, animated: true)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.down")
                    .font(.footnote.weight(.semibold))
                if missed > 0 {
                    Text("\(missed)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .ptGlassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(missed > 0 ? "\(missed) new — jump to the newest" : "Jump to the newest")
    }

    // MARK: Staying at the foot

    private func checkBottom() {
        guard viewport > 0 else { return }
        let near = bottomY <= viewport + 80
        if near {
            if !atBottom { atBottom = true }
            if missed > 0 { missed = 0 }
        } else if atBottom {
            atBottom = false
        }
    }

    private func newestChanged(from old: String?, to new: String?, proxy: ScrollViewProxy) {
        guard let new, new != old else { return }
        if atBottom {
            jump(proxy: proxy, animated: true)
        } else {
            let start = old.flatMap { id in rows.firstIndex(where: { $0.id == id }) } ?? -1
            let incoming = rows.dropFirst(start + 1).filter { !$0.line.mine }.count
            if incoming > 0 { missed += incoming }
        }
    }

    private func oldestChanged(from old: String?, to new: String?, proxy: ScrollViewProxy) {
        guard let old, old != new, rows.contains(where: { $0.id == old }) else { return }
        // Earlier messages came in above: keep what was being read where it was.
        proxy.scrollTo(old, anchor: .top)
    }

    private func jump(proxy: ScrollViewProxy, animated: Bool) {
        atBottom = true
        missed = 0
        if animated {
            ptWithAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo(bottomID, anchor: .bottom)
            }
        } else {
            proxy.scrollTo(bottomID, anchor: .bottom)
        }
    }
}

/// Where the thread's foot sits, in the scroll view's own space, and how tall the scroll view is.
private struct BMChatBottomKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct BMChatViewportKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// MARK: - A message

private struct BMChatStamp: View {
    let date: Date

    var body: some View {
        let now = Date()
        let day = BMChat.dayLabel(date, now: now)
        let time = BMChat.clock(date)
        (Text(day).fontWeight(.semibold) + Text(" \(time)"))
            .font(.caption)
            .foregroundStyle(Color.ptMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .accessibilityLabel("\(day), \(time)")
    }
}

private struct BMChatBubble: View {
    let line: BMChatLine
    let onReact: (BMChatLine, String, Bool) -> Void
    let onDelete: (BMChatLine) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Text(line.failed ? "This one can’t be opened here" : line.text)
            .font(.body)
            .foregroundStyle(line.mine ? Color.ptOnAccent : (line.failed ? Color.ptMuted : Color.primary))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                if line.mine {
                    shape.fill(LinearGradient.ptGem)
                } else {
                    shape.fill(Color.ptCard)
                        .overlay(shape.strokeBorder(Color.ptHairline, lineWidth: 0.6))
                }
            }
            .accessibilityLabel("\(line.mine ? "You" : (line.name.isEmpty ? "Them" : line.name)): \(line.failed ? "a message that cannot be opened here" : line.text)")
            .contextMenu {
                if !line.failed {
                    ForEach(BMChat.reactionEmoji, id: \.self) { emoji in
                        let on = line.reactions.first { $0.emoji == emoji }?.mine ?? false
                        Button { onReact(line, emoji, !on) } label: {
                            Text(on ? "\(emoji)  ✓" : emoji)
                        }
                        .accessibilityLabel(on ? "Remove \(emoji)" : "React with \(emoji)")
                    }
                    if line.canDelete {
                        Divider()
                        Button(role: .destructive) { onDelete(line) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
    }
}

private struct BMChatReactions: View {
    let reactions: [BMReaction]
    let line: BMChatLine
    let onReact: (BMChatLine, String, Bool) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(reactions) { reaction in
                Button {
                    onReact(line, reaction.emoji, !reaction.mine)
                } label: {
                    HStack(spacing: 2) {
                        Text(reaction.emoji).font(.footnote)
                        if reaction.count > 1 {
                            Text("\(reaction.count)")
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                    .foregroundStyle(reaction.mine ? Color.ptOnAccent : Color.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background {
                        if reaction.mine {
                            Capsule().fill(LinearGradient.ptGem)
                        } else {
                            Capsule().fill(Color.ptCard)
                                .overlay(Capsule().strokeBorder(Color.ptHairline, lineWidth: 0.6))
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(reaction.emoji) \(reaction.count)\(reaction.mine ? ", yours — tap to take back" : "")")
            }
        }
    }
}

private struct BMChatReceiptRow: View {
    let receipt: BMChatReceipt

    var body: some View {
        Text(receipt.seen ? "Seen" : "Sent")
            .font(.caption.weight(receipt.seen ? .semibold : .regular))
            .foregroundStyle(receipt.seen ? Color.ptAccent : Color.ptMuted)
            .padding(.horizontal, 4)
            .accessibilityLabel(receipt.seen ? "Seen" : "Sent")
    }
}

private struct BMChatTypingRow: View {
    var body: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(Color.ptMuted.opacity(i == 1 ? 0.55 : (i == 0 ? 0.35 : 0.75)))
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.ptCard))
            .overlay(Capsule().strokeBorder(Color.ptHairline, lineWidth: 0.6))
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Typing")
    }
}

private struct BMChatEmpty: View {
    let title: String
    let systemImage: String
    let description: String

    var body: some View {
        PTEmpty(title, systemImage: systemImage, description: Text(description))
            .frame(minHeight: 280)
    }
}

// MARK: - The box you write in

struct BMChatComposer: View {
    @Binding var draft: String
    let partnerName: String?
    /// The box's own words when the room has them (Quest Log's "Write something private…").
    var placeholder: String? = nil
    let sending: Bool
    let error: String?
    let onSend: () -> Void
    let onType: () -> Void

    private var blank: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var shownPlaceholder: String { placeholder ?? partnerName.map { "Message \($0)" } ?? "Message" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Color.ptDanger)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Error: \(error)")
                    .padding(.horizontal, 4)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(shownPlaceholder, text: $draft, axis: .vertical)
                    .font(.body)
                    .lineLimit(1...5)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.send)
                    .onSubmit { onSend() }
                    .disabled(sending)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.ptCard)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.ptHairline, lineWidth: 0.6)
                    }
                    .accessibilityLabel("Message")
                Button(action: onSend) {
                    Image(systemName: sending ? "ellipsis" : "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(PTGemButtonStyle())
                .disabled(blank || sending)
                .accessibilityLabel("Send message")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background {
            Color.ptPage
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.ptHairline).frame(height: 0.6)
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .onChange(of: draft) { _, text in
            if text.utf16.count > 2000 {
                draft = BMChat.capped(text)
            } else if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                onType()
            }
        }
    }
}
