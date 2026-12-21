import Foundation

/// Reading goals shared with BookMaster: Vivarium Reader's year goal is BookMaster's yearly goal (books, pages or hours)
/// and its month goal is BookMaster's monthly books goal. Pure — the mapping and what a pull does to the phone's
/// goals — so Checks runs it on Linux.
enum ReadingGoals {
    static let monthType = "monthly_books"

    /// The Vivarium Reader year kind a BookMaster yearly goal type is, nil for anything else.
    static func kind(for type: String) -> ReadingYear.Goal.Kind? {
        switch type {
        case "yearly_books": return .books
        case "yearly_pages": return .pages
        case "yearly_hours": return .hours
        default: return nil
        }
    }

    static func type(for kind: ReadingYear.Goal.Kind) -> String { kind.bridgeType }

    /// The yearly goal BookMaster has for `year` — one of books, pages or hours; nil when none.
    static func yearGoal(in goals: [BMGoal], year: Int) -> BMGoal? {
        goals.first { kind(for: $0.type) != nil && ($0.year ?? year) == year }
    }

    /// The month's books goal BookMaster has for `year` and `month`; nil when none.
    static func monthGoal(in goals: [BMGoal], year: Int, month: Int) -> BMGoal? {
        goals.first {
            $0.type == monthType && ($0.year ?? year) == year
                && ($0.month == nil || $0.month == month)
        }
    }

    /// The year goal Vivarium Reader shows and edits, from BookMaster's goal.
    static func goal(from goal: BMGoal) -> ReadingYear.Goal? {
        guard let kind = kind(for: goal.type) else { return nil }
        return ReadingYear.Goal(kind: kind, amount: max(goal.target, 1))
    }

    /// What the phone's year goal should be after reading BookMaster's goals: a goal there becomes the local goal
    /// and is marked shared; no goal there clears one already shared; a local goal BookMaster has not seen yet is
    /// kept and sent up (`migrate`).
    struct YearMirror: Equatable {
        var kind: ReadingYear.Goal.Kind
        var amount: Int
        var shared: Bool
        var migrate: Bool
    }

    static func mirrorYear(
        remote: BMGoal?, localKind: ReadingYear.Goal.Kind, localAmount: Int, shared: Bool, year: Int
    ) -> YearMirror {
        if let remote, yearGoal(in: [remote], year: year) != nil,
           let goal = goal(from: remote) {
            return YearMirror(kind: goal.kind, amount: goal.amount, shared: true, migrate: false)
        }
        if shared {
            return YearMirror(kind: localKind, amount: 0, shared: true, migrate: false)
        }
        if localAmount > 0 {
            return YearMirror(kind: localKind, amount: localAmount, shared: false, migrate: true)
        }
        return YearMirror(kind: localKind, amount: localAmount, shared: shared, migrate: false)
    }

    /// What the phone's month goal should be after reading BookMaster's goals, as `mirrorYear` does for the year.
    struct MonthMirror: Equatable {
        var amount: Int
        var shared: Bool
        var migrate: Bool
    }

    static func mirrorMonth(
        remote: BMGoal?, localAmount: Int, shared: Bool, year: Int, month: Int
    ) -> MonthMirror {
        if let remote, monthGoal(in: [remote], year: year, month: month) != nil {
            return MonthMirror(amount: max(remote.target, 1), shared: true, migrate: false)
        }
        if shared { return MonthMirror(amount: 0, shared: true, migrate: false) }
        if localAmount > 0 { return MonthMirror(amount: localAmount, shared: false, migrate: true) }
        return MonthMirror(amount: localAmount, shared: shared, migrate: false)
    }
}
