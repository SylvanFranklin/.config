import Foundation

@main
enum Search {
    struct Match: Encodable {
        let title: String
        let label: String
        let detail: String
    }

    static func main() async {
        do {
            let settings = WordIndexer.Settings()
            let query = (ProcessInfo.processInfo.environment["RAYMARCH_QUERY"] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let index: WordIndex
            if let saved = try? WordIndex.load(from: WordIndex.storeURL), saved.stamp == settings.stamp {
                index = saved
            } else {
                index = try await WordIndexer.build(settings) { _, _ in }
            }
            let input = Embeddings.query(query, model: settings.model)
            let vector = try await WordIndexer.embed([input], settings, timeout: 30)[0]
            let matches = index.nearest(vector, limit: 30).map { word, score in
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
