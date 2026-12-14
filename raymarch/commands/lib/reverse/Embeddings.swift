import Foundation

/// Semantic search over short texts with an embedding model behind an OpenAI-compatible server
/// (POST <url>/embeddings): the texts to embed, the request and its reply, the kept vectors and the ranking.
public enum Embeddings {
    /// EmbeddingGemma wants a task written before each text; other models get the plain text.
    static func isGemma(_ model: String) -> Bool { model.lowercased().contains("embeddinggemma") }

    /// The text embedded for what the user typed.
    public static func query(_ text: String, model: String) -> String {
        isGemma(model) ? "task: search result | query: " + text : text
    }

    /// POST <base>/embeddings for these texts; nil when `base` is no http(s) address. `dimensions` above 0
    /// asks for vectors cut to that length (Matryoshka models), and `base64` for vectors as base64 floats,
    /// which a server writes and this reads much faster than JSON numbers when there are many.
    public static func request(base: String, model: String, input: [String], apiKey: String,
                               dimensions: Int = 0, base64: Bool = false) -> URLRequest? {
        var base = base.trimmingCharacters(in: .whitespaces)
        while base.hasSuffix("/") { base.removeLast() }
        var json: [String: Any] = ["model": model, "input": input]
        if dimensions > 0 { json["dimensions"] = dimensions }
        if base64 { json["encoding_format"] = "base64" }
        guard let url = URL(string: base + "/embeddings"), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let body = try? JSONSerialization.data(withJSONObject: json) else { return nil }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.httpBody = body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty { r.setValue("Bearer " + apiKey, forHTTPHeaderField: "Authorization") }
        return r
    }

    private struct Reply: Decodable {
        struct Item: Decodable {
            let index: Int?
            let embedding: [Float]

            enum Keys: String, CodingKey { case index, embedding }

            /// The vector is a list of numbers, or base64 of 32-bit little-endian floats.
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: Keys.self)
                index = try c.decodeIfPresent(Int.self, forKey: .index)
                if let text = try? c.decode(String.self, forKey: .embedding) {
                    guard let data = Data(base64Encoded: text), data.count % 4 == 0 else {
                        throw DecodingError.dataCorruptedError(forKey: .embedding, in: c, debugDescription: "not base64 floats")
                    }
                    embedding = Embeddings.floats(data)
                } else {
                    embedding = try c.decode([Float].self, forKey: .embedding)
                }
            }
        }
        let data: [Item]
    }

    /// 32-bit little-endian floats as numbers.
    static func floats(_ data: Data) -> [Float] {
        data.withUnsafeBytes { raw in
            (0..<data.count / 4).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))) }
        }
    }

    /// The vectors of a reply, in the order of the request's texts, each of length 1. Throws when the
    /// reply is not `count` vectors of one size. With `dimensions` above 0 each vector is cut to that many
    /// numbers, for a server that does not cut them itself, and a shorter one is an error.
    public static func vectors(from reply: Data, count: Int, dimensions: Int = 0) throws -> [[Float]] {
        guard let items = try? JSONDecoder().decode(Reply.self, from: reply).data else {
            throw ConfigError("the embeddings server sent no vectors: " + String(decoding: reply.prefix(200), as: UTF8.self))
        }
        let sorted = items.enumerated().sorted { ($0.element.index ?? $0.offset) < ($1.element.index ?? $1.offset) }.map(\.element.embedding)
        guard sorted.count == count, let size = sorted.first?.count, size > 0, sorted.allSatisfy({ $0.count == size }) else {
            throw ConfigError("the embeddings server sent \(sorted.count) vectors for \(count) texts")
        }
        guard dimensions > 0, size != dimensions else { return sorted.map(normalized) }
        guard size > dimensions else {
            throw ConfigError("the embeddings server sent vectors of \(size) numbers; \(dimensions) were asked for")
        }
        return sorted.map { normalized(Array($0.prefix(dimensions))) }
    }

    static func normalized(_ v: [Float]) -> [Float] {
        let length = v.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot()
        return length > 0 ? v.map { $0 / length } : v
    }
}
