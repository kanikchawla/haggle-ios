import Foundation

/// A pattern written for the Android app's JavaScript. There \b, \w and \d know ASCII only, which
/// matters next to Hindi; Apple's engine takes them as Unicode, so they are spelled out.
final class JSRegex: @unchecked Sendable {
  private let regex: NSRegularExpression

  init(_ source: String, ignoreCase: Bool = false) {
    let word = "[A-Za-z0-9_]"
    let edge = "(?:(?<=\(word))(?!\(word))|(?<!\(word))(?=\(word)))"
    let plain = source.replacingOccurrences(of: #"\b"#, with: edge)
      .replacingOccurrences(of: #"\w"#, with: word)
      .replacingOccurrences(of: #"\d"#, with: "[0-9]")
    // Every pattern is in this package and compiled by its tests
    // swiftlint:disable:next force_try
    regex = try! NSRegularExpression(pattern: plain, options: ignoreCase ? .caseInsensitive : [])
  }

  func matches(_ text: String) -> Bool {
    regex.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
  }

  /// The groups of the first match, the whole of it first. Nil for a group that took no part.
  func first(_ text: String) -> [String?]? {
    let all = text as NSString
    guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: all.length)) else { return nil }
    return (0..<match.numberOfRanges).map {
      match.range(at: $0).location == NSNotFound ? nil : all.substring(with: match.range(at: $0))
    }
  }

  func replace(_ text: String, with plain: String) -> String {
    regex.stringByReplacingMatches(
      in: text, range: NSRange(location: 0, length: text.utf16.count),
      withTemplate: NSRegularExpression.escapedTemplate(for: plain))
  }
}
