import CoreServices
import Foundation

struct ConfigError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

enum WordIndexer {
    struct Settings: Sendable {
        var url = "http://127.0.0.1:8000/v1"
        var model = "embeddinggemma-2-bf16"
        var apiKey = ""
        var dimensions = 256
        var words = "/usr/share/dict/words"
        var definitions = ""

        var stamp: WordIndex.Stamp {
            WordIndex.Stamp(model: model, dimensions: dimensions, source: words + "\u{1}" + definitions)
        }
    }

    /// The texts in one request, and the requests under way at one time. The server (oMLX) puts the
    /// texts it holds through the model in batches of its own, on the GPU, so the aim is that it always
    /// holds more than one batch: then the model, not the wait for the next request, sets the speed.
    /// More of either does not make it faster.
    static let batch = 256, requests = 4

    /// The words of the list that the dictionary has an entry of their own for, each with the text to embed.
    static func documents(_ s: Settings) throws -> (words: [String], texts: [String]) {
        guard let list = try? String(contentsOfFile: s.words, encoding: .utf8) else {
            throw ConfigError("can't read the word list \(s.words)")
        }
        // Not the system default: that is every active dictionary, and a thesaurus entry has no definitions.
        let dictionary = Dictionary.find(named: s.definitions.isEmpty ? "New Oxford American Dictionary" : s.definitions)
        var words: [String] = [], texts: [String] = []
        // "Polish" and "polish" can get one entry; it is listed one time.
        var seen = Set<Int>()
        list.enumerateLines { line, stop in
            if Task.isCancelled { stop = true; return }
            autoreleasepool {
                let word = line.trimmingCharacters(in: .whitespaces)
                guard !word.isEmpty, let entry = Dictionary.text(word, in: dictionary), WordDocuments.isEntry(entry, of: word),
                      let text = WordDocuments.document(word: word, senses: DictionaryText.definitions(entry), model: s.model),
                      seen.insert(entry.hashValue).inserted else { return }
                words.append(word)
                texts.append(text)
            }
        }
        try Task.checkCancellation()
        guard !words.isEmpty else { throw ConfigError("the dictionary has no word of \(s.words)") }
        return (words, texts)
    }

    /// Makes the index and writes it to `url`. `progress` gets the words done and their number, 0 of 0
    /// while the dictionary is read, from any thread.
    static func build(_ s: Settings, to url: URL = WordIndex.storeURL,
                      progress: @escaping @Sendable (_ done: Int, _ total: Int) -> Void) async throws -> WordIndex {
        progress(0, 0)
        let (words, texts) = try await Task.detached(priority: .userInitiated) { try documents(s) }.value
        progress(0, words.count)
        // Texts of one length go in one request: the model pads a batch to its longest text.
        let order = texts.indices.sorted { texts[$0].utf8.count < texts[$1].utf8.count }
        let batches = stride(from: 0, to: order.count, by: batch).map { Array(order[$0..<min($0 + batch, order.count)]) }
        var width = 0, flat: [Float] = [], done = 0
        try await withThrowingTaskGroup(of: (Int, [[Float]]).self) { group in
            var next = 0
            while next < min(requests, batches.count) {
                let i = next, input = batches[i].map { texts[$0] }
                group.addTask { (i, try await embed(input, s, timeout: 300)) }
                next += 1
            }
            while let (i, vectors) = try await group.next() {
                if width == 0 {
                    width = vectors.first?.count ?? 0
                    flat = [Float](repeating: 0, count: words.count * width)
                }
                for (slot, vector) in zip(batches[i], vectors) {
                    guard vector.count == width else { throw ConfigError("the embeddings server sent vectors of two lengths") }
                    flat.replaceSubrange(slot * width..<(slot + 1) * width, with: vector)
                }
                done += vectors.count
                progress(done, words.count)
                if next < batches.count {
                    let j = next, input = batches[j].map { texts[$0] }
                    group.addTask { (j, try await embed(input, s, timeout: 300)) }
                    next += 1
                }
            }
        }
        try WordIndex(stamp: s.stamp, words: words, width: width, vectors: flat).save(to: url)
        // The mapped file in place of the copy in memory.
        return try WordIndex.load(from: url)
    }

    /// The vectors of these texts from the server, each of length 1.
    static func embed(_ texts: [String], _ s: Settings, timeout: TimeInterval) async throws -> [[Float]] {
        guard var request = Embeddings.request(base: s.url, model: s.model, input: texts, apiKey: s.apiKey,
                                               dimensions: s.dimensions, base64: true) else {
            throw ConfigError("'url' must be an http address")
        }
        request.timeoutInterval = timeout
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ConfigError("the embeddings server answered \(http.statusCode): " + String(decoding: data.prefix(200), as: UTF8.self))
        }
        return try Embeddings.vectors(from: data, count: texts.count, dimensions: s.dimensions)
    }
}
