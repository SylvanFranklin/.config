import Foundation
import CryptoKit

@main
enum Search {
    struct Match: Encodable {
        let title: String
        let label: String
        let detail: String
    }

    // The launcher invokes this helper anew on every edit. Keep just one
    // ranked shortlist locally, keyed by the meaning and index revision.
    struct Shortlist: Codable {
        let key: Data
        let candidates: [Candidate]
    }

    static func shortlist(_ meaning: String, _ settings: WordIndexer.Settings) async throws -> [Candidate] {
        let url = WordIndex.storeURL
        let cache = url.deletingLastPathComponent().appendingPathComponent("reverse-shortlist.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let key = Data(SHA256.hash(data: try encoder.encode(settings.stamp) + Data(meaning.utf8)))
        if let modified = try? cache.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           modified.timeIntervalSinceNow > -120,
           let indexed = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           indexed <= modified, let data = try? Data(contentsOf: cache),
           let saved = try? JSONDecoder().decode(Shortlist.self, from: data), saved.key == key {
            return saved.candidates
        }
        let index: WordIndex
        if let saved = try? WordIndex.load(from: url), saved.stamp == settings.stamp {
            index = saved
        } else {
            index = try await WordIndexer.build(settings) { _, _ in }
        }
        let input = Embeddings.query(meaning, model: settings.model)
        let vector = try await WordIndexer.embed([input], settings, timeout: 30)[0]
        guard vector.count == index.width else { throw ConfigError("embedding dimensions do not match the word index") }
        let candidates = index.nearest(vector, limit: 256).map { Candidate(word: $0.word, score: $0.score) }
        try? encoder.encode(Shortlist(key: key, candidates: candidates)).write(to: cache, options: .atomic)
        return candidates
    }

    static func main() async {
        do {
            let query = Refinement(ProcessInfo.processInfo.environment["RAYMARCH_QUERY"] ?? "")
            guard query.meaning.count >= 3 else {
                FileHandle.standardOutput.write(Data("[]".utf8))
                return
            }
            let candidates = try await shortlist(query.meaning, WordIndexer.Settings())
            let matches = query.results(candidates).map { candidate in
                let word = candidate.word, score = candidate.score
                let entry = Dictionary.text(word, in: nil) ?? ""
                let senses = DictionaryText.definitions(entry)
                var detail = DictionaryText.outline(senses)
                if let origin = DictionaryText.origin(entry) { detail += "\n\nOrigin\n" + origin }
                detail += "\n\nMatch  \(Int((max(0, min(1, score)) * 100).rounded()))%"
                return Match(title: word, label: DictionaryText.label(senses.first?.partOfSpeech) ?? "", detail: detail)
            }
            FileHandle.standardOutput.write(try JSONEncoder().encode(matches))
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(1)
        }
    }
}
