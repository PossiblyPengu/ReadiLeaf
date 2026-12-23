import SwiftUI

/// BookMaster's TBR Randomizer, on Find a Book while nothing is typed: a "What Should I Read?" card that spins
/// through the books on the Want to Read shelf for a moment and lands on one, its cover and title opening its
/// page. "Pick Another" never lands on the book just shown when there is another to choose, an empty Want to
/// Read shelf says to add books there first, and the pick changes nothing in BookMaster.
struct BMTBRRandomizer: View {
    @State private var picked: BMShelfRow?
    @State private var spinning = false
    @State private var stepTask: Task<Void, Never>?
    private let bookMaster = BookMaster.shared

    var body: some View {
        let pile = BMTBR.pile(bookMaster.shelfRows)
        BMSection(title: "TBR Randomizer", folio: pile.isEmpty ? nil : "\(pile.count) unread") {
            if pile.isEmpty {
                Text("Add books to your Want to Read list first")
                    .font(.caption)
                    .foregroundStyle(Color.ptMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
            } else {
                if let picked {
                    NavigationLink(value: BMDestination.book(.pin(picked.userBookId))) {
                        pickRow(picked)
                    }
                    .buttonStyle(PressableStyle())
                    .opacity(spinning ? 0.6 : 1)
                    .blur(radius: spinning ? 1 : 0)
                }
                Button { spin(pile) } label: {
                    Label {
                        Text(picked == nil ? "What Should I Read?" : "Pick Another")
                    } icon: {
                        Image(systemName: "shuffle")
                            .symbolEffect(.pulse, isActive: spinning)
                    }
                    .frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: true)
                .disabled(spinning)
                .opacity(spinning ? 0.6 : 1)
                .padding(.top, picked == nil ? 2 : 8)
            }
        }
        .onDisappear { stop() }
    }

    /// The book the spin landed on: its jacket, what it is and how long it runs, opening its page.
    private func pickRow(_ row: BMShelfRow) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                BMCover(urls: row.coverURLs, title: row.title, author: row.author, width: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title)
                        .font(.ptSerif(.headline))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let author = row.author, !author.isEmpty {
                        Text(author).font(.caption).foregroundStyle(Color.ptMuted).lineLimit(1)
                    }
                    if let pages = row.totalPages {
                        Text("\(BMNumber.grouped(pages)) pages")
                            .font(.ptFolio(.caption2))
                            .foregroundStyle(Color.ptMuted)
                    }
                    if let genres = row.genres, !genres.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(Array(genres.prefix(2)), id: \.self) { genre in
                                Text(genre).font(.caption2).ptChip(false)
                            }
                        }
                        .padding(.top, 1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ptMuted.opacity(0.7))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            BMRule()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(row.title)
    }

    /// Spins the pile for a moment — ten steps a tenth of a second apart — and lands on one: the last step
    /// leaves out the book already showing whenever there is another to choose. The book is announced once, as
    /// the spin settles, not on every flicker.
    private func spin(_ pile: [BMShelfRow]) {
        guard !pile.isEmpty, !spinning else { return }
        spinning = true
        let previous = picked?.userBookId
        stepTask?.cancel()
        stepTask = Task { @MainActor in
            defer { spinning = false }
            var generator = SystemRandomNumberGenerator()
            for step in 1...BMTBR.steps {
                try? await Task.sleep(nanoseconds: UInt64(BMTBR.stepMilliseconds) * 1_000_000)
                guard !Task.isCancelled else { return }
                let final = step == BMTBR.steps
                guard let next = BMTBR.pick(pile, previous: previous, final: final, using: &generator) else { return }
                picked = next
                if final {
                    let by = next.author.map { " by \($0)" } ?? ""
                    AccessibilityNotification.Announcement("Picked \(next.title)\(by)").post()
                }
            }
        }
    }

    private func stop() {
        stepTask?.cancel()
        stepTask = nil
        spinning = false
    }
}
