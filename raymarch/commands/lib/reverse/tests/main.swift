import Foundation

let query = Refinement("  FEAR  of   spaces / ClPh ")
assert(query.meaning == "fear of spaces")
let choices = ["agoraphobia", "claustrophobia", "café", "coffee", "cafeteria"].map { Candidate(word: $0, score: 1) }
assert(query.results(choices).map(\.word) == ["claustrophobia"])
assert(Refinement("name / cafe").results(choices).map(\.word) == ["café", "cafeteria"])
assert(Refinement("name /").results(choices, limit: 1)[0].word == "agoraphobia")
assert(Refinement("name / xyz").results(choices).isEmpty)
assert(Refinement("/ letters").meaning.isEmpty)
