import Foundation

/// Reading goals shared with BookMaster: Vivarium Reader's year goal is BookMaster's yearly goal (books, pages or hours),
/// and its month goal is BookMaster's monthly books goal. A pull mirrors BookMaster's goals (`ReadingGoals`), and an
/// edit here goes up through the bridge's `goal` route so both apps keep one set.
extension BookMaster {
    /// Mirror BookMaster's goals into the phone's goal prefs for `now`'s year and month. BookMaster's year goal (if any)
    /// becomes Vivarium Reader's, and its monthly books goal becomes Vivarium Reader's month goal; a goal there with none clears one
    /// already shared; a local goal BookMaster has not seen yet is sent up when there is none there.
    func applyGoals(_ goals: [BMGoal], now: Date = Date(), calendar: Calendar = .current) {
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)

        let localKind = ReadingYear.Goal.Kind(rawValue: AppPrefs.annualGoalKind) ?? .books
        let yearMirror = ReadingGoals.mirrorYear(
            remote: ReadingGoals.yearGoal(in: goals, year: year), localKind: localKind,
            localAmount: AppPrefs.annualGoalAmount, shared: AppPrefs.annualGoalShared, year: year)
        if yearMirror.kind.rawValue != AppPrefs.annualGoalKind
            || yearMirror.amount != AppPrefs.annualGoalAmount
            || yearMirror.shared != AppPrefs.annualGoalShared {
            AppPrefs.annualGoalKind = yearMirror.kind.rawValue
            AppPrefs.annualGoalAmount = yearMirror.amount
            AppPrefs.annualGoalShared = yearMirror.shared
        }
        if yearMirror.migrate {
            _ = setYearGoal(kind: yearMirror.kind, amount: yearMirror.amount, now: now, calendar: calendar)
        }

        let monthMirror = ReadingGoals.mirrorMonth(
            remote: ReadingGoals.monthGoal(in: goals, year: year, month: month),
            localAmount: AppPrefs.monthlyGoalBooks, shared: AppPrefs.monthlyGoalShared,
            year: year, month: month)
        if monthMirror.amount != AppPrefs.monthlyGoalBooks
            || monthMirror.shared != AppPrefs.monthlyGoalShared {
            AppPrefs.monthlyGoalBooks = monthMirror.amount
            AppPrefs.monthlyGoalShared = monthMirror.shared
        }
        if monthMirror.migrate {
            _ = setMonthGoal(monthMirror.amount, now: now, calendar: calendar)
        }
    }

    /// BookMaster's goals as they are now (`overview`), mirrored into the phone's goal prefs. Called with every shelf
    /// pull and whenever BookMaster's overview is opened, so a goal made or cleared on the web reaches here.
    func pullGoals() async {
        guard let user else { return }
        #if DEBUG
        if isFake { return }
        #endif
        guard let overview = try? await read("overview", as: BMOverview.self),
              self.user?.username == user.username else { return }
        applyGoals(overview.goals)
    }

    /// The reader chose their year's goal here — from Settings or the Reading tab's card. Saved here at once and, linked,
    /// sent to BookMaster (`goal`) as the one yearly goal for this year; an amount of 0 clears it there. A kind changed
    /// clears the year's old kind there too, so BookMaster keeps one yearly goal.
    @discardableResult
    func setYearGoal(
        kind: ReadingYear.Goal.Kind, amount: Int, now: Date = Date(), calendar: Calendar = .current
    ) -> Task<Void, Never>? {
        let amount = max(amount, 0)
        let oldKind = ReadingYear.Goal.Kind(rawValue: AppPrefs.annualGoalKind) ?? .books
        let oldAmount = AppPrefs.annualGoalAmount
        AppPrefs.annualGoalKind = kind.rawValue
        AppPrefs.annualGoalAmount = amount
        AppPrefs.annualGoalShared = false
        guard isLinked else { return nil }
        let year = calendar.component(.year, from: now)
        let oldType = ReadingGoals.type(for: oldKind)
        let newType = ReadingGoals.type(for: kind)
        return Task { [weak self] in
            guard let self else { return }
            do {
                if oldKind != kind, oldAmount > 0 {
                    try await self.clearGoal(type: oldType, year: year)
                }
                if amount > 0 {
                    _ = try await self.addGoal(type: newType, target: amount, year: year)
                } else if oldKind == kind, oldAmount > 0 {
                    try await self.clearGoal(type: newType, year: year)
                }
                guard self.user != nil else { return }
                AppPrefs.annualGoalShared = true
            } catch {
                self.notice = error.localizedDescription
            }
        }
    }

    /// The reader chose this month's books goal here: saved at once and, linked, sent to BookMaster as its monthly
    /// books goal for this month; 0 clears it there.
    @discardableResult
    func setMonthGoal(
        _ amount: Int, now: Date = Date(), calendar: Calendar = .current
    ) -> Task<Void, Never>? {
        let amount = max(amount, 0)
        let old = AppPrefs.monthlyGoalBooks
        AppPrefs.monthlyGoalBooks = amount
        AppPrefs.monthlyGoalShared = false
        guard isLinked else { return nil }
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)
        return Task { [weak self] in
            guard let self else { return }
            do {
                if amount > 0 {
                    _ = try await self.addGoal(type: ReadingGoals.monthType, target: amount,
                                               year: year, month: month)
                } else if old > 0 {
                    try await self.clearGoal(type: ReadingGoals.monthType, year: year, month: month)
                }
                guard self.user != nil else { return }
                AppPrefs.monthlyGoalShared = true
            } catch {
                self.notice = error.localizedDescription
            }
        }
    }

    /// A goal taken back on the BookMaster tab's Progress page: if it was this year's year goal or this month's books
    /// goal, the phone's goal is cleared with it so the Reading tab and Year in Books follow at once.
    func noteGoalRemoved(_ goal: BMGoal, now: Date = Date(), calendar: Calendar = .current) {
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)
        if ReadingGoals.yearGoal(in: [goal], year: year)?.id == goal.id {
            AppPrefs.annualGoalAmount = 0
            AppPrefs.annualGoalShared = true
        }
        if ReadingGoals.monthGoal(in: [goal], year: year, month: month)?.id == goal.id {
            AppPrefs.monthlyGoalBooks = 0
            AppPrefs.monthlyGoalShared = true
        }
    }

    /// The goal of this kind and period taken back on BookMaster (`goal` with remove), for a goal cleared here.
    func clearGoal(type: String, year: Int, month: Int? = nil) async throws {
        var fields: [String: Any] = ["type": type, "year": year, "remove": true]
        if let month { fields["month"] = month }
        _ = try await write("goal", fields)
    }
}
