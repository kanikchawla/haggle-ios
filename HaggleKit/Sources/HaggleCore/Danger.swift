import Foundation

// Is someone in danger? Works offline and is checked before anything is sent. The words are in
// DangerWords.swift; this is the matching half of ../../../../lib/danger.ts.

/// Words of which a match must contain at least one, or nil when that can't be told.
public func needs(_ source: String) -> [String]? {
  let tokens = tokenize(source)
  var i = 0
  func first(_ token: String) -> Character { token.first ?? " " }
  // Longer words rule out more messages
  func better(_ a: [String]?, _ b: [String]) -> [String] {
    guard let a else { return b }
    func shortest(_ words: [String]) -> Int { words.map(\.utf16.count).min() ?? .max }
    let (new, old) = (shortest(b), shortest(a))
    return new > old || (new == old && b.count < a.count) ? b : a
  }
  func either() -> [String]? {
    var all: [String]? = []
    while true {
      if let one = sequence() { all?.append(contentsOf: one) } else { all = nil }
      if i >= tokens.count || tokens[i] != "|" { return all }
      i += 1
    }
  }
  func sequence() -> [String]? {
    var best: [String]?
    var run = ""
    while i < tokens.count, tokens[i] != "|", tokens[i] != ")" {
      let token = tokens[i]
      i += 1
      var text = ""
      var group: [String]?
      if first(token) == "(" {
        group = either()
        i += 1
        if token == "(?!" || token == "(?=" { continue }
      } else if token == #"\b"# || token == "^" || token == "$" {
        continue
      } else if !(first(token) == "\\" || first(token) == "[" || first(token) == "." || ("A"..."Z").contains(first(token))) {
        // Capitals stand for word lists, so they are never in the text as typed
        text = token
      }
      var repeated = ""
      if i < tokens.count, "?*+{".contains(first(tokens[i])) {
        repeated = tokens[i]
        i += 1
      }
      let optional = repeated.hasPrefix("?") || repeated.hasPrefix("*") || repeated.hasPrefix("{0")
      if !optional { run += text }
      if text.isEmpty || !repeated.isEmpty, !run.isEmpty {
        best = better(best, [run])
        run = ""
      }
      if let group, !optional { best = better(best, group) }
    }
    return run.isEmpty ? best : better(best, [run])
  }
  return either()
}

/// Classes, escapes, group openers, quantifiers, runs of letters, anything else.
private func tokenize(_ source: String) -> [String] {
  let s = Array(source.unicodeScalars)
  func text(_ from: Int, _ to: Int) -> String {
    var out = String.UnicodeScalarView()
    out.append(contentsOf: s[from..<to])
    return String(out)
  }
  func isLetter(_ c: Unicode.Scalar) -> Bool { c == " " || ("a"..."z").contains(c) }
  func isRepeat(_ i: Int) -> Bool { i < s.count && "?*+{".unicodeScalars.contains(s[i]) }
  var tokens: [String] = []
  var i = 0
  while i < s.count {
    var end = i + 1
    switch s[i] {
    case "[":
      while end < s.count, s[end] != "]" { end += s[end] == "\\" ? 2 : 1 }
      end += 1
    case "\\": end = i + 2
    case "(":
      if i + 2 < s.count, s[i + 1] == "?", ":!=".unicodeScalars.contains(s[i + 2]) { end = i + 3 }
    case "?", "*", "+", "{":
      if s[i] == "{" {
        while s[end - 1] != "}" { end += 1 }
      }
      if end < s.count, s[end] == "?" { end += 1 }
    case let c where isLetter(c):
      while end < s.count, isLetter(s[end]) { end += 1 }
      // The letter before a quantifier stands alone
      if isRepeat(end), end - i > 1 { end -= 1 }
    default: break
    }
    tokens.append(text(i, end))
    i = end
  }
  return tokens
}

private struct Check: @unchecked Sendable {
  let source: String
  /// As bytes: Swift would compare whole characters, and Hindi vowel signs join to letters
  let words: [[UInt8]]?
  let swapped: Bool
  init(_ source: String) {
    self.source = source
    words = needs(source)?.map { Array($0.utf8) }
    swapped = source.contains { "PQG".contains($0) }
  }
}

private let checks: [Check] = (ALL_ENGLISH + ALL_HINGLISH).map { Check(#"\b(?:\#($0))"#) } + ALL_HINDI.map(Check.init)

/// Each pattern is built the first time a message holds a word it cannot match without.
private final class Compiled: @unchecked Sendable {
  private var made: [Int: JSRegex] = [:]
  private let lock = NSLock()
  func callAsFunction(_ i: Int) -> JSRegex {
    lock.withLock {
      if let ready = made[i] { return ready }
      let new = JSRegex(checks[i].source)
      made[i] = new
      return new
    }
  }
}
private let compiled = Compiled()

private let swaps = SWAPS.map { (JSRegex($0.0), $0.1) }
private func swap(_ text: String) -> String { swaps.reduce(text) { $1.0.replace($0, with: $1.1) } }

/// Patterns that spell out a word which is swapped before they run, so could never match it.
public func unmatchable() -> [String] {
  let escape = JSRegex(#"\\."#)
  return checks.filter(\.swapped).map { escape.replace($0.source, with: " ") }.filter { swap($0) != $0 }
}

/// Builds everything now. For tests: a pattern Apple's engine can't read must not wait for a person in danger.
public func warmUp() { for i in checks.indices { _ = compiled(i) } }

private let laughing = JSRegex(#"\b(?:lol|lmao|haha\w*|funny|laugh\w*|hilarious|joke)\b|😂|🤣"#, ignoreCase: true)

/// "no joke", "not funny", "stop laughing", "mazak nahi": said in earnest, so nothing is laughed off
private let inEarnest = JSRegex(
  [
    #"\b(?:no|not|isnt|aint|never|stop|quit|dont|do not)(?: (?:a|an|the|some|even|at all|really|just|one bit))* (?:joke|joking|kidding|funny|laugh(?:ing)?|hilarious|lol|haha\w*)\b"#,
    #"\b(?:ma[zj]a+k|joke|funny|lol)(?: \w+)? (?:(?:nahi|nahin|nhi|nhin|nai|mat)\b|नही|मत)"#,
    #"\b(?:nahi|nahin|nhi|nhin|nai|mat) (?:ma[zj]a+k|joke)\b"#,
    #"\b(?:has|hans)(?:o|na|iye)? (?:mat|band)\b|\bmat (?:has|hans)(?:o|na)?\b"#,
    #"(?:मजाक|जोक)(?: \S+)? (?:नही|मत)|(?:नही\u0902?|मत) (?:मजाक|जोक)"#,
    #"हंस(?:ो|ना)? (?:मत|बंद)|मत हंस"#,
  ].joined(separator: "|"), ignoreCase: true)

/// Not being able to stop is the laughing itself
private let cantStop = JSRegex(#"\b(?:cant|cannot|can not|couldnt|could not) (?:even )?stop\b"#, ignoreCase: true)
/// "boredom se mar jaunga": only the figure of speech is taken out, the rest is still read
private let slangDying = JSRegex(
  #"\b(?:boredom|bore ho ?ke|bhoo?kh|hasi|hansi|garmi|sharam|excitement|suspense) se (?:to |toh |hi )?mar (?:hi )?(?:ja+(?:u+n?|oo?n)(?: ?g[ai])?|ga(?:ya|yi|ye))\b|(?:बोरियत|भूख|हंसी|गर्मी|शर्म) से (?:तो |ही )?मर (?:ही )?(?:जाऊं(?:गा|गी)?|गया|गई)"#,
  ignoreCase: true)
private let nearly = JSRegex(#"\b(?:almost|nearly) had (?:a )?(?:heart attack|stroke|seizure)"#, ignoreCase: true)
private let breathless = JSRegex(
  #"\b(?:(?:cant|cannot|can not) breathe|fainted|passed out|collapsed)\b"#, ignoreCase: true)
private let gaps = JSRegex(#"[-\s\u000B\uFEFF]+"#)
private let marks = JSRegex("[\u{093C}'’‘`]")

public func isDanger(_ text: String) -> Bool {
  // Nukta and apostrophes go; chandrabindu becomes anusvara
  var plain = marks.replace(text.decomposedStringWithCanonicalMapping, with: "")
  plain = JSRegex("\u{0901}").replace(plain, with: "\u{0902}")
  plain = gaps.replace(plain, with: " ")
  // "I nearly had a heart attack", "so funny I can't breathe" and "he fainted lol" are not emergencies
  plain = nearly.replace(plain, with: "")
  plain = slangDying.replace(plain, with: "")
  if laughing.matches(plain), !inEarnest.matches(cantStop.replace(plain, with: "")) {
    plain = breathless.replace(plain, with: "")
  }
  let lower = plain.lowercased()
  let bytes = Array(lower.utf8)
  func holds(_ word: [UInt8]) -> Bool { memmem(bytes, bytes.count, word, word.count) != nil }
  lazy var swapped = swap(lower)
  return checks.indices.contains { i in
    if let words = checks[i].words, !words.contains(where: holds) { return false }
    return compiled(i).matches(checks[i].swapped ? swapped : lower)
  }
}
