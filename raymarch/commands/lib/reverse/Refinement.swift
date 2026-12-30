import Foundation

struct Refinement {
    let meaning: String
    let filter: String

    init(_ text: String) {
        let parts = text.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        meaning = String(parts.first ?? "").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
        filter = parts.count > 1 ? Self.fold(String(parts[1])) : ""
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .filter { !$0.isWhitespace }
    }

    // Keep semantic rank as the tie breaker and reward prefixes and contiguous letters.
    func results(_ candidates: [Candidate], limit: Int = 30) -> [Candidate] {
        if filter.isEmpty { return Array(candidates.prefix(limit)) }
        let query = Array(filter)
        return candidates.enumerated().compactMap { rank, candidate -> (Int, Int, Candidate)? in
            var cursor = 0, score = 0, run = 0
            for (i, letter) in Self.fold(candidate.word).enumerated() {
                if letter == query[cursor] {
                    score += run + (i == 0 ? 8 : 0)
                    cursor += 1
                    if cursor == query.count { return (score, rank, candidate) }
                    run += 1
                } else {
                    run = 0
                }
            }
            return nil
        }.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 > $1.0 }.prefix(limit).map { $0.2 }
    }
}

struct Candidate: Codable {
    let word: String
    let score: Float
}
