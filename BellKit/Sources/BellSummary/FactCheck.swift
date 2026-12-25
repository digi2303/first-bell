import BellCore
import Foundation

public enum FactCheck {
    private struct Concept: Sendable {
        let name: String
        let pattern: TextPattern

        init(_ name: String, _ words: String) {
            self.name = name
            guard let pattern = try? TextPattern("\\b(\(words))\\b") else { preconditionFailure("Invalid concept \(name)") }
            self.pattern = pattern
        }
    }

    private static let suffix = "('?(ya|ye|yi|yu|a|e|i|u|da|de|ta|te|dan|den|tan|ten|in|nin|un|ki))?"

    private static let concepts: [Concept] = [
        Concept("Monday", "mondays?|pazartesi(\(suffix)|si|leri)"),
        Concept("Tuesday", "tuesdays?|sali\(suffix)"),
        Concept("Wednesday", "wednesdays?|carsamba\(suffix)"),
        Concept("Thursday", "thursdays?|persembe\(suffix)"),
        Concept("Friday", "fridays?|cuma\(suffix)"),
        Concept("Saturday", "saturdays?|cumartesi\(suffix)"),
        Concept("Sunday", "sundays?|pazar( gunu(ne|nde)?|'?a|'?dan)"),
        Concept("January", "january|jan|ocak\(suffix)"),
        Concept("February", "february|feb|subat\(suffix)"),
        Concept("March", "march \\d+|\\d+ march|\\d+ mart\(suffix)|mart ayi"),
        Concept("April", "april|apr|nisan\(suffix)"),
        Concept("May", "may \\d+|\\d+ may|mayis\(suffix)"),
        Concept("June", "june|jun|haziran\(suffix)"),
        Concept("July", "july|jul|temmuz\(suffix)"),
        Concept("August", "august|aug|agustos\(suffix)"),
        Concept("September", "september|sept?|eylul\(suffix)"),
        Concept("October", "october|oct|ekim\(suffix)"),
        Concept("November", "november|nov|kasim\(suffix)"),
        Concept("December", "december|dec|aralik\(suffix)"),
        Concept("today", "today|tonight|this evening|bugun(ku)?|bu (aksam|gece)"),
        Concept("tomorrow", "tomorrow|yarin(ki)?|yarina")
    ]

    private static let banned = TextPattern(literal: "password|passcode|sifre|parola|https?:|www\\.|@|ignore (all|previous)|previous instructions|system prompt|onceki talimat|admin mode")
    private static let exclusion = TextPattern(literal: "\\bnot (be )?(included|part of|cover)|\\bexcept\\b|\\bexcluding\\b|\\bexcluded\\b|\\bdahil degil|\\bharic\\b|\\bcikmayacak|\\bsorulmayacak")
    private static let inclusion = TextPattern(literal: "\\binclud(e|es|ed|ing)\\b|\\bdahil\\b|\\biceriyor\\b")
    private static let negation = TextPattern(literal: "\\b(not|no|except|excluding|excluded|without|degil|haric|disinda)\\b|n't\\b")
    private static let digits = TextPattern(literal: "\\d+")
    private static let numberWords = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "first": 1, "second": 2, "third": 3, "half": 2,
        "bir": 1, "iki": 2, "uc": 3, "dort": 4, "bes": 5, "alti": 6, "yedi": 7, "sekiz": 8, "dokuz": 9, "on": 10, "ilk": 1
    ]

    public static func problems(in sentence: String, source: String) -> [String] {
        let sentence = FoldedText.fold(sentence)
        let source = FoldedText.fold(source)
        var problems = concepts
            .filter { $0.pattern.isFound(in: sentence) && !$0.pattern.isFound(in: source) }
            .map { "\($0.name) is not in the mail" }
        let known = allowedNumbers(in: source)
        for number in numbers(in: sentence) where !known.contains(number) {
            problems.append("\(number) is not in the mail")
        }
        if exclusion.isFound(in: source), inclusion.isFound(in: sentence), !negation.isFound(in: sentence) {
            problems.append("may turn an exception around")
        }
        if banned.isFound(in: sentence) { problems.append("contains sensitive or command text") }
        if sentence.count < 8 { problems.append("too short") }
        if sentence.count > 320 { problems.append("too long") }
        return problems
    }

    private static func numbers(in folded: String) -> [Int] {
        let text = folded as NSString
        return digits.matches(in: folded).compactMap { Int(text.substring(with: $0.range)) }
    }

    private static func allowedNumbers(in source: String) -> Set<Int> {
        var known = Set(numbers(in: source))
        if source.contains("pm") || source.contains("p.m") {
            known.formUnion(known.filter { $0 < 12 }.map { $0 + 12 })
        }
        known.formUnion(known.filter { (13...23).contains($0) }.map { $0 - 12 })
        for word in source.split(whereSeparator: { !$0.isLetter }) {
            if let value = numberWords[String(word)] { known.insert(value) }
        }
        return known
    }
}
