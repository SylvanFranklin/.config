// Looks up the text given as arguments in the macOS Dictionary and prints
// the definition as an HTML page for the Hammerspoon popup (define.lua).
// Exits 1 when the dictionary has no entry.
import CoreServices
import Foundation

let word = CommandLine.arguments.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
guard !word.isEmpty,
      let raw = DCSCopyTextDefinition(nil, word as CFString, CFRangeMake(0, (word as NSString).length))?.takeRetainedValue()
else { exit(1) }
let text = raw as String

func esc(_ s: Substring) -> String {
  s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
}

// A sense: its definition, then the examples after the first ": " in italics.
func sense(_ s: Substring) -> String {
  let s = s.trimmingCharacters(in: .whitespaces)
  guard let colon = s.range(of: ": ") else { return esc(Substring(s)) }
  return esc(s[..<colon.lowerBound]) + "<span class=ex>: " + esc(s[colon.upperBound...]) + "</span>"
}

// "word | pron | rest": the head line, then the body.
var head = Substring(text), pron: Substring = "", body: Substring = ""
let bars = text.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
if bars.count == 3 { head = bars[0]; pron = bars[1]; body = bars[2] } else { body = Substring(text); head = Substring(word) }

let pos = "noun|verb|adjective|adverb|pronoun|preposition|conjunction|exclamation|determiner|abbreviation|prefix|suffix|combining form|plural noun|modal verb|auxiliary verb|contraction|symbol"
let pattern = try! NSRegularExpression(pattern:
  "(?:^|(?<=\\. )|(?<=^ ))(\(pos))\\b|(?<= )(\\d{1,2}) (?=[\\[(\\p{L}])| • |(?<= )(ORIGIN|PHRASES|PHRASAL VERBS|DERIVATIVES|USAGE|NOTE)\\b")
let ns = String(body) as NSString
var html = "", last = 0, expected = 1, open = false
func flush(_ end: Int) {
  let chunk = Substring(ns.substring(with: NSRange(location: last, length: end - last)))
  if !chunk.trimmingCharacters(in: .whitespaces).isEmpty { html += sense(chunk) }
}
for m in pattern.matches(in: String(body), range: NSRange(location: 0, length: ns.length)) {
  if m.range(at: 2).location != NSNotFound {
    // Only the next sense number in order starts a sense ("42 marathons" doesn't).
    guard let n = Int(ns.substring(with: m.range(at: 2))), n == expected else { continue }
    flush(m.range.location); expected += 1
    if open { html += "</p>" }
    html += "<p class=sense><b class=n>\(n)</b> "; open = true
  } else if m.range(at: 1).location != NSNotFound {
    flush(m.range.location); expected = 1
    if open { html += "</p>"; open = false }
    html += "<div class=pos>\(ns.substring(with: m.range(at: 1)))</div>"
    if open == false { html += "<p class=sense>"; open = true }
  } else if m.range(at: 3).location != NSNotFound {
    flush(m.range.location)
    if open { html += "</p>" }
    html += "<div class=sec>\(ns.substring(with: m.range(at: 3)).lowercased())</div><p class=sense>"; open = true
  } else {
    flush(m.range.location)
    html += "<br><span class=dot>•</span> "
  }
  last = m.range.location + m.range.length
}
flush(ns.length)
if open { html += "</p>" }

print("""
<!doctype html><html><head><meta charset=utf-8><style>
:root { color-scheme: light dark; --bg: #fbfaf8; --fg: #1d1d1f; --dim: #6e6e73; --accent: #b4532a; --line: #00000014; }
@media (prefers-color-scheme: dark) { :root { --bg: #1e1e20; --fg: #ececec; --dim: #9a9aa0; --accent: #e08a5f; --line: #ffffff1a; } }
html, body { margin: 0; background: transparent; }
.card { background: var(--bg); color: var(--fg); border: 1px solid var(--line); border-radius: 12px;
  padding: 14px 18px 12px; font: 13.5px/1.45 -apple-system, system-ui; max-height: 456px; overflow-y: auto; box-sizing: border-box; }
h1 { font: 600 20px/1.2 "New York", ui-serif, Georgia, serif; margin: 0 0 2px; }
.pron { color: var(--dim); margin-bottom: 6px; }
.pos { color: var(--accent); font-style: italic; margin: 10px 0 2px; }
.sec { color: var(--dim); font-size: 11px; letter-spacing: .06em; text-transform: uppercase; margin: 12px 0 2px; }
p.sense { margin: 3px 0 6px; }
.n { color: var(--dim); margin-right: 3px; }
.ex { color: var(--dim); font-style: italic; }
.dot { color: var(--dim); margin-left: 12px; }
</style></head><body><div class=card id=card>
<h1>\(esc(Substring(head.trimmingCharacters(in: .whitespaces))))</h1>
\(pron.isEmpty ? "" : "<div class=pron>| \(esc(Substring(pron.trimmingCharacters(in: .whitespaces)))) |</div>")
\(html)
</div></body></html>
""")
