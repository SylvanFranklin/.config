import Foundation

/// One meaning from a dictionary or thesaurus entry.
public struct Sense: Equatable {
    public let partOfSpeech: String?
    public let text: String
    /// The sentences a dictionary gives after a definition to show the word in use.
    public let examples: [String]
    public init(partOfSpeech: String?, text: String, examples: [String] = []) {
        self.partOfSpeech = partOfSpeech
        self.text = text
        self.examples = examples
    }
}

/// Turns the plain text macOS dictionaries return into short, one-line senses.
public enum DictionaryText {
    static let partsOfSpeech = ["noun", "verb", "adjective", "adverb", "pronoun", "preposition", "conjunction",
                                "exclamation", "determiner", "abbreviation", "prefix", "suffix", "interjection",
                                "article", "numeral"]
    static let sections = ["PHRASES", "PHRASAL VERBS", "DERIVATIVES", "ORIGIN", "USAGE"]

    /// Definitions: the gloss of each numbered sense and sub-sense, with its examples apart.
    public static func definitions(_ text: String) -> [Sense] {
        blocks(body(text)).flatMap { pos, block in
            numbered(block).flatMap { sense in
                sense.components(separatedBy: " • ").compactMap { part -> Sense? in
                    let pieces = part.split(separator: ":", maxSplits: 1)
                    let gloss = clean(String(pieces.first ?? ""))
                    return gloss.isEmpty ? nil : Sense(partOfSpeech: pos, text: gloss, examples: pieces.count > 1 ? examples(String(pieces[1])) : [])
                }
            }
        }
    }

    /// The examples after a gloss: "Melissa came in looking happy | [with clause] : we're happy." is two.
    static func examples(_ text: String) -> [String] {
        text.components(separatedBy: " | ").compactMap { part -> String? in
            var t = clean(part)
            while t.hasPrefix(":") { t = clean(String(t.dropFirst())) }
            return t.isEmpty ? nil : t
        }
    }

    static let labels = ["noun": "n.", "verb": "v.", "adjective": "adj.", "adverb": "adv.", "pronoun": "pron.",
                         "preposition": "prep.", "conjunction": "conj.", "exclamation": "excl.", "determiner": "det.",
                         "abbreviation": "abbr.", "prefix": "pref.", "suffix": "suff.", "interjection": "interj.",
                         "article": "art.", "numeral": "num."]

    /// A part of speech as a dictionary shortens it: "adjective" is "adj.".
    public static func label(_ partOfSpeech: String?) -> String? {
        partOfSpeech.map { labels[$0] ?? $0 }
    }

    /// An entry as lines: each part of speech one time, then its senses under it, numbered when there
    /// are two or more.
    public static func outline(_ senses: [Sense]) -> String {
        var lines: [String] = []
        var start = 0
        while start < senses.count {
            var end = start
            while end < senses.count, senses[end].partOfSpeech == senses[start].partOfSpeech { end += 1 }
            if !lines.isEmpty { lines.append("") }
            if let pos = senses[start].partOfSpeech { lines.append(pos) }
            for (n, sense) in senses[start..<end].enumerated() {
                lines.append(end - start > 1 ? "\(n + 1)  \(sense.text)" : sense.text)
            }
            start = end
        }
        return lines.joined(separator: "\n")
    }


    public static func origin(_ text: String) -> String? {
        guard let r = text.range(of: " ORIGIN ") else { return nil }
        var rest = String(text[r.upperBound...])
        for s in sections where s != "ORIGIN" {
            if let e = rest.range(of: " \(s) ") { rest = String(rest[..<e.lowerBound]) }
        }
        let o = clean(rest)
        return o.isEmpty ? nil : o
    }

    /// The entry without trailing sections like PHRASES and ORIGIN.
    static func body(_ text: String) -> String {
        var t = text.replacingOccurrences(of: "\n", with: " ")
        for s in sections { if let r = t.range(of: " \(s) ") { t = String(t[..<r.lowerBound]) } }
        return t
    }

    /// Splits at parts of speech that start a block: at the very start of the entry's
    /// definitions, after the pronunciation ("| noun") or after a sentence ("… . verb").
    static func blocks(_ text: String) -> [(String?, String)] {
        let words = text.components(separatedBy: " ")
        var out: [(String?, [String])] = []
        for (i, w) in words.enumerated() {
            let prev = i > 0 ? words[i - 1] : ""
            let startsBlock = partsOfSpeech.contains(w)
                && (i <= 2 || prev == "|" || prev.hasSuffix(".") || prev.hasSuffix(")"))
            if startsBlock { out.append((w, [])) }
            else if !out.isEmpty { out[out.count - 1].1.append(w) }
        }
        if out.isEmpty { return [(nil, text)] }
        return out.map { ($0.0, $0.1.joined(separator: " ")) }
    }

    /// Splits a block at sense numbers ("1 …", "2 …"); drops inflection notes before the first.
    static func numbered(_ block: String) -> [String] {
        let words = block.components(separatedBy: " ")
        var senses: [[String]] = []
        var expect = 1
        for w in words {
            if w == String(expect) { senses.append([]); expect += 1; continue }
            if senses.isEmpty { senses.append([]) }
            senses[senses.count - 1].append(w)
        }
        var parts = senses.map { $0.joined(separator: " ") }
        // Text before "1" is the word's forms, e.g. "(happier | ˈhapēər |)"; skip it when numbered senses follow.
        if expect > 1, let first = parts.first, block.components(separatedBy: " ").first != "1" { _ = first; parts.removeFirst() }
        return parts
    }

    /// Trims spaces and a trailing period, and drops leading labels like "[attributive]".
    static func clean(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        while t.hasPrefix("["), let close = t.firstIndex(of: "]") {
            t = String(t[t.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        }
        while t.hasSuffix(".") || t.hasSuffix(";") { t.removeLast() }
        return t.trimmingCharacters(in: .whitespaces)
    }
}
