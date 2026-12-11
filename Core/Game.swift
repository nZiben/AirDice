import Foundation

enum GameMode: String, CaseIterable, Identifiable {
    case classic = "Classic", duel = "Duel", rpg = "RPG", decision = "D-Side"

    var id: Self { self }

    var title: String {
        switch self {
        case .classic: "Classic Dice"
        case .rpg: "RPG Dice"
        case .duel: "Duel"
        case .decision: "D-Side"
        }
    }
}

enum Die: Int, CaseIterable, Codable, Identifiable {
    case d4 = 4, d6 = 6, d8 = 8, d10 = 10, d12 = 12, d20 = 20, d100 = 100

    var id: Self { self }
    var label: String { "D\(rawValue)" }
}

struct DieResult: Equatable {
    let die: Die
    let value: Int
}

enum Dice {
    static func roll<R: RandomNumberGenerator>(_ dice: [Die], using random: inout R) -> [DieResult] {
        dice.map { die in
            DieResult(die: die, value: Int.random(in: 1...die.rawValue, using: &random))
        }
    }

    static func choose<R: RandomNumberGenerator>(_ options: [String], using random: inout R) -> String? {
        options.randomElement(using: &random)
    }
}

struct Duel {
    enum Outcome: Equatable {
        case firstRoll(Int)
        case tie(Int)
        case roundWinner(Int)
        case gameWinner(Int)
    }

    private(set) var wins = [0, 0]
    private(set) var turn = 0
    private(set) var totals: [Int?] = [nil, nil]
    private(set) var winner: Int?

    mutating func record(_ total: Int) -> Outcome? {
        guard winner == nil else { return nil }
        if turn == 0 {
            totals = [total, nil]
            turn = 1
            return .firstRoll(total)
        }

        totals[1] = total
        turn = 0
        guard let first = totals[0], first != total else { return .tie(total) }

        let roundWinner = first > total ? 0 : 1
        wins[roundWinner] += 1
        if wins[roundWinner] == 3 {
            winner = roundWinner
            return .gameWinner(roundWinner)
        }
        return .roundWinner(roundWinner)
    }
}
