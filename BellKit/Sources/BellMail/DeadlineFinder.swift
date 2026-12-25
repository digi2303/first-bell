import BellCore
import Foundation

public struct DateMention: Equatable, Sendable {
    public enum Strength: Int, Comparable, Sendable {
        case replaced
        case wish
        case aside
        case neutral
        case event
        case firm

        public static func < (left: Strength, right: Strength) -> Bool { left.rawValue < right.rawValue }
    }

    public var text: String
    public var moment: DueMoment?
    public var strength: Strength
    public var eventText: String
    public var isRelative: Bool

    var hasTime: Bool { moment?.hasTime == true || eventText.contains("\u{2026}") }
}

public struct DeadlineFinder: Sendable {
    private let calendar: Calendar
    private let library: PatternLibrary

    public init(calendar: Calendar, library: PatternLibrary = .bundled) {
        self.calendar = calendar
        self.library = library
    }

    private struct Found {
        var range: NSRange
        var moment: DueMoment?
        var isExplicit = false
        var end: Int { range.location + range.length }
    }

    private static let months = [
        "january": 1, "february": 2, "march": 3, "april": 4, "may": 5, "june": 6, "july": 7, "august": 8, "september": 9, "october": 10, "november": 11, "december": 12,
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "sept": 9, "oct": 10, "nov": 11, "dec": 12,
        "ocak": 1, "subat": 2, "mart": 3, "nisan": 4, "mayis": 5, "haziran": 6, "temmuz": 7, "agustos": 8, "eylul": 9, "ekim": 10, "kasim": 11, "aralik": 12
    ]
    private static let weekdays = [
        "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
        "pazar": 1, "pazartesi": 2, "sali": 3, "carsamba": 4, "persembe": 5, "cuma": 6, "cumartesi": 7
    ]
    private static let counts = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "ten": 10,
        "bir": 1, "iki": 2, "uc": 3, "dort": 4, "bes": 5, "alti": 6, "yedi": 7, "on": 10
    ]

    private static let monthNames = "january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec|ocak|subat|mart|nisan|mayis|haziran|temmuz|agustos|eylul|ekim|kasim|aralik"
    private static let turkishDays = "pazartesi|sali|carsamba|persembe|cumartesi|cuma"
    private static let daySuffix = "(?:'?(?:ya|ye|yi|a|e|i|dan|den|nin|si|ki)|(?= gunu))?"

    private static func pattern(_ source: String) -> TextPattern {
        guard let pattern = try? TextPattern(source) else { preconditionFailure("Invalid date pattern") }
        return pattern
    }

    private static let isoDate = pattern("\\b(\\d{4})-(\\d{2})-(\\d{2})\\b")
    private static let numericDate = pattern("(?<![\\d.])(\\d{1,2})([./-])(\\d{1,2})\\2(\\d{4}|\\d{2})(?![\\d.]\\d)")
    private static let shortTurkishDate = pattern("(?<![\\d.])(\\d{1,2})\\.(\\d{1,2})(?='(?:ye|ya|e|a|te|ta|de|da) )")
    private static let shortSlashDate = pattern("(?<![\\d/])(\\d{1,2})/(\\d{1,2})(?![\\d/])")
    private static let dayMonth = pattern("\\b(\\d{1,2})(?:st|nd|rd|th)?(?: of)? (\(monthNames))\\b\\.?(?:,? (\\d{4})\\b)?")
    private static let monthDay = pattern("\\b(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec)\\.? (\\d{1,2})(?:st|nd|rd|th)?\\b(?!:)(?:,? (\\d{4})\\b)?")
    private static let relativeDay = pattern("\\b(day after tomorrow|tomorrow|today|tonight|this evening|obur gun|yarin|bugun|bu aksam|bu gece)(?:ki)?\\b")
    private static let countedDays = pattern("\\b(?:in|within) (\\d{1,2}|one|two|three|four|five|six|seven|ten) (days?|weeks?)\\b|\\b(\\d{1,2}|bir|iki|uc|dort|bes|alti|yedi|on) (gun|hafta) (?:icinde|sonra)\\b")
    private static let englishWeekday = pattern("\\b(?:(this|next|coming|last|past) )?(sunday|monday|tuesday|wednesday|thursday|friday|saturday)\\b")
    private static let turkishWeekday = pattern("\\b(?:(bu|haftaya|gelecek hafta|gelecek|onumuzdeki|gecen hafta|gecen) )?(?:(\(turkishDays))\(daySuffix)|(pazar)(?= gun|'?a kadar))\\b")
    private static let vague = pattern("\\b(next week|end of (?:the |this |next )?(?:week|month|term|semester)|haftaya|gelecek hafta|hafta sonuna|ay sonuna|donem sonuna|next month|gelecek ay)\\b")
    private static let clockTime = pattern("(?<![\\d:.])([01]?\\d|2[0-3]):([0-5]\\d)(?!\\d)(?: ?(am|pm|a\\.m|p\\.m)\\b)?")
    private static let halfDayTime = pattern("(?<![\\d:.])(1[0-2]|0?[1-9]) ?(am|pm|a\\.m|p\\.m)\\b")
    private static let noon = pattern("\\bnoon\\b")
    private static let turkishTime = pattern("\\bsaat (?:en gec )?([01]?\\d|2[0-3])(?:[.:]([0-5]\\d))?(?!\\d)")
    private static let sentenceEnd = pattern("[!?\\n]|\\.(?= |$|\\n)")

    private static let firmBefore = pattern("(\\bby|\\buntil|\\btill|\\bdue(?: date)?(?: is)?(?: on| by)?:?|\\bdeadline(?: is| for)?[^.]{0,25}|\\bno later than|\\bbefore|\\b(?:moved|extended|postponed|changed) to|\\bson (?:teslim|gun|tarih|basvuru)[^.]{0,20}|\\ben gec|\\bteslim(?: tarihi)?[^.]{0,12}):? ?(?:the |this |saat )?(?:\\d{1,2}(?:[:.]\\d{2})? ?(?:am|pm)? ?(?:on |tomorrow )?)?$")
    private static let submitBefore = pattern("\\b(submit|(?:hand|turn)(?: (?:it|them|this|(?:your|the) \\w+))? in|send|return|upload|finish|complete|bring|due)\\b[^.]{0,60}\\b(on|by|to)? ?$")
    private static let firmAfter = pattern("^[^.!?\\n]{0,30}?\\b(kadar|once|teslim|son gun|son tarih|yukle\\w*|gonder\\w*|getir\\w*|is the deadline|at the latest)\\b")
    private static let movedFrom = pattern("\\bfrom ?(?:the )?$")
    private static let insteadBefore = pattern("(\\binstead of|\\brather than|\\boriginally(?: due)?(?: on)?) ?(?:the )?$")
    private static let ablative = pattern("^'?(dan|den|tan|ten)\\b(?! (?:once|itibaren|sonra))")
    private static let insteadAfter = pattern("^[^.!?\\n]{0,12}\\byerine\\b")
    private static let wish = pattern("\\b(if possible|if you can|ideally|mumkunse|olursa|yapabilirsen\\w*)\\b")
    private static let unrelatedAfter = pattern("^[^.!?\\n]{0,40}\\b(ogle arasinda|gelebilir|musait|odamda|office hours|at lunch|i am free|available)\\b")
    private static let unrelatedBefore = pattern("\\b(i am free|available|office hours|see me|musait\\w*|away|izinli\\w*|closed (?:until|till)|closed since)\\b[^.!?\\n]{0,40}$")
    private static let closedOnDay = pattern("\\b(closed|kapali)\\b[^.!?\\n]{0,40}$")
    private static let closedUntilDay = pattern("^[^.!?\\n]{0,12}\\bkadar (?:kapali|acik|yokum|izinli)")
    private static let rangeEnd = pattern("^(?: ?[\u{2013}-] ?| to | until | till | and | ile |'?[a-z]{2,3} )(?:saat )?(?:\\d{1,2}[:.]\\d{2}(?: ?(?:am|pm)\\b)?|\\d{1,2} ?(?:am|pm)\\b)(?:'?(?:e|a|ye|ya) kadar| arasi(?:nda)?)?")
    private static let partOfToday = pattern("tonight|this evening|bu aksam|bu gece")
    private static let alreadyPast = pattern("^(last|past|gecen)")

    public func mentions(in text: String, sentAt: Date) -> [DateMention] {
        let source = FoldedText(text)
        let folded = source.folded as NSString
        let sent = DueMoment(day: sentAt, calendar: calendar)
        let found = merged(dates(in: source.folded, sent: sent, sentAt: sentAt), in: folded)
        guard !found.isEmpty else { return [] }

        let times = self.times(in: source.folded)
        let sentenceEnds = Self.sentenceEnd.matches(in: source.folded).map(\.range.location)
        let aboutExam = library.mentionsExam(text)
        var usedTimes = Set<Int>()
        var mentions: [DateMention] = []
        var previousWasReplaced = false

        for (index, date) in found.enumerated() {
            let start = sentenceEnds.last { $0 < date.range.location }.map { $0 + 1 } ?? 0
            let end = sentenceEnds.first { $0 >= date.end } ?? folded.length
            let nextStart = index + 1 < found.count ? min(end, found[index + 1].range.location) : end
            let previousEnd = index > 0 ? max(start, found[index - 1].end) : start
            var range = date.range
            var moment = date.moment

            if let time = times.first(where: { !usedTimes.contains($0.range.location) && $0.range.location >= date.end && $0.range.location - date.end <= 28 && $0.range.location < nextStart })
                ?? times.last(where: { !usedTimes.contains($0.range.location) && $0.range.location >= previousEnd && NSMaxRange($0.range) <= date.range.location && date.range.location - NSMaxRange($0.range) <= 8 }) {
                usedTimes.insert(time.range.location)
                moment = moment?.at(hour: time.hour, minute: time.minute)
                range = NSUnionRange(range, time.range)
            }

            let before = folded.substring(with: NSRange(location: start, length: max(0, range.location - start)))
            let after = folded.substring(with: NSRange(location: NSMaxRange(range), length: max(0, end - NSMaxRange(range))))
            let untilNext = folded.substring(with: NSRange(location: NSMaxRange(range), length: max(0, nextStart - NSMaxRange(range))))
            let hasNextInSentence = index + 1 < found.count && found[index + 1].range.location < end

            let strength: DateMention.Strength
            if hasNextInSentence && (Self.movedFrom.isFound(in: before) || Self.ablative.isFound(in: after)) || Self.insteadAfter.isFound(in: untilNext) || Self.insteadBefore.isFound(in: before) {
                strength = .replaced
            } else if previousWasReplaced && previousEnd > start {
                strength = .firm
            } else if Self.wish.isFound(in: String(before.suffix(30))) || Self.wish.isFound(in: String(untilNext.prefix(30))) {
                strength = .wish
            } else if Self.unrelatedAfter.isFound(in: untilNext) || Self.unrelatedBefore.isFound(in: before) || Self.closedUntilDay.isFound(in: untilNext) {
                strength = .aside
            } else if Self.closedOnDay.isFound(in: before) {
                strength = .neutral
            } else if Self.firmBefore.isFound(in: before) || Self.submitBefore.isFound(in: before) || Self.firmAfter.isFound(in: untilNext) {
                strength = .firm
            } else {
                strength = aboutExam ? .event : .neutral
            }
            previousWasReplaced = strength == .replaced
            mentions.append(DateMention(
                text: tidy(source.original(range)), moment: moment, strength: strength,
                eventText: eventText(range, moment: moment, source: source, folded: folded, times: times, end: nextStart), isRelative: !date.isExplicit
            ))
        }
        return mentions.filter { mention in
            guard let moment = mention.moment else { return true }
            return moment.startOfDay(in: calendar) >= sent.startOfDay(in: calendar)
        }
    }

    public func options(from mentions: [DateMention]) -> [DateMention] {
        let usable = mentions.filter { $0.strength > .wish }
        let firm = usable.filter { $0.strength == .firm }
        var seen = Set<String>()
        return (firm.isEmpty ? usable : firm).filter { seen.insert($0.text).inserted }
    }

    public func bestWithoutModel(_ mentions: [DateMention]) -> DateMention? {
        let candidates = options(from: mentions).filter { $0.strength >= .event }
        return candidates.filter { $0.moment != nil }.min { latest($0) < latest($1) } ?? candidates.first
    }

    public func event(in mentions: [DateMention], besides deadline: DateMention?, sentAt: Date) -> DateMention? {
        let sent = DueMoment(day: sentAt, calendar: calendar)
        let candidates = mentions.filter { mention in
            guard mention.strength == .neutral || mention.strength == .event, mention != deadline else { return false }
            guard let moment = mention.moment else { return deadline == nil }
            if deadline != nil && !mention.hasTime { return false }
            return mention.hasTime || moment.startOfDay(in: calendar) != sent.startOfDay(in: calendar) || Self.partOfToday.isFound(in: FoldedText.fold(mention.text))
        }
        return candidates.first(where: \.hasTime) ?? candidates.first
    }

    private func eventText(_ range: NSRange, moment: DueMoment?, source: FoldedText, folded: NSString, times: [Time], end: Int) -> String {
        let after = folded.substring(with: NSRange(location: NSMaxRange(range), length: max(0, end - NSMaxRange(range))))
        if moment?.hasTime == true {
            guard let rest = Self.rangeEnd.matches(in: after).first else { return tidy(source.original(range)) }
            return tidy(source.original(NSRange(location: range.location, length: range.length + rest.range.length)))
        }
        guard let time = times.first(where: { $0.range.location >= NSMaxRange(range) && $0.range.location < end && $0.range.location - NSMaxRange(range) <= 60 }) else {
            return tidy(source.original(range))
        }
        return tidy(source.original(range)) + " \u{2026} " + tidy(source.original(time.range))
    }

    private func latest(_ mention: DateMention) -> Date {
        mention.moment?.latest(in: calendar) ?? .distantFuture
    }

    private func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:'\u{2019}"))
    }

    private func merged(_ dates: [Found], in folded: NSString) -> [Found] {
        var result: [Found] = []
        for date in dates.sorted(by: { ($0.range.location, -$0.range.length) < ($1.range.location, -$1.range.length) }) {
            guard let last = result.last else { result.append(date); continue }
            if date.range.location < last.end {
                if date.range.length > last.range.length { result[result.count - 1] = date }
                continue
            }
            let gap = folded.substring(with: NSRange(location: last.end, length: date.range.location - last.end))
            let isAdjacent = gap.count <= 7 && gap.allSatisfy { " ,(gunu)".contains($0) }
            if isAdjacent && date.isExplicit != last.isExplicit {
                result[result.count - 1] = Found(range: NSUnionRange(last.range, date.range), moment: date.isExplicit ? date.moment : last.moment, isExplicit: true)
            } else {
                result.append(date)
            }
        }
        return result
    }

    private func dates(in folded: String, sent: DueMoment, sentAt: Date) -> [Found] {
        let text = folded as NSString
        func part(_ match: NSTextCheckingResult, _ index: Int) -> String? {
            let range = match.range(at: index)
            return range.location == NSNotFound ? nil : text.substring(with: range)
        }
        func number(_ match: NSTextCheckingResult, _ index: Int) -> Int? { part(match, index).flatMap { Int($0) } }
        var found: [Found] = []
        func add(_ match: NSTextCheckingResult, _ moment: DueMoment?, isExplicit: Bool) {
            if let moment, !moment.isValid { return }
            found.append(Found(range: match.range, moment: moment, isExplicit: isExplicit))
        }

        for match in Self.isoDate.matches(in: folded) {
            guard let year = number(match, 1), let month = number(match, 2), let day = number(match, 3) else { continue }
            add(match, DueMoment(year: year, month: month, day: day), isExplicit: true)
        }
        for match in Self.numericDate.matches(in: folded) {
            guard let first = number(match, 1), let second = number(match, 3), let year = number(match, 4) else { continue }
            let fullYear = year < 100 ? 2000 + year : year
            if part(match, 2) == "/" && first <= 12 && second <= 12 && first != second && !looksTurkish(folded) {
                add(match, nil, isExplicit: true)
            } else if second > 12 {
                add(match, DueMoment(year: fullYear, month: first, day: second), isExplicit: true)
            } else {
                add(match, DueMoment(year: fullYear, month: second, day: first), isExplicit: true)
            }
        }
        for match in Self.shortTurkishDate.matches(in: folded) {
            guard let day = number(match, 1), let month = number(match, 2), (1...12).contains(month) else { continue }
            add(match, nearest(month: month, day: day, to: sentAt), isExplicit: true)
        }
        for match in Self.shortSlashDate.matches(in: folded) {
            guard let first = number(match, 1), let second = number(match, 2), (1...31).contains(first), (1...31).contains(second) else { continue }
            if first > 12, second <= 12 {
                add(match, nearest(month: second, day: first, to: sentAt), isExplicit: true)
            } else if second > 12, first <= 12 {
                add(match, nearest(month: first, day: second, to: sentAt), isExplicit: true)
            }
        }
        for match in Self.dayMonth.matches(in: folded) {
            guard let day = number(match, 1), let month = part(match, 2).flatMap({ Self.months[$0] }) else { continue }
            let moment = number(match, 3).map { DueMoment(year: $0, month: month, day: day) } ?? nearest(month: month, day: day, to: sentAt)
            add(match, moment, isExplicit: true)
        }
        for match in Self.monthDay.matches(in: folded) {
            guard let month = part(match, 1).flatMap({ Self.months[$0] }), let day = number(match, 2) else { continue }
            let moment = number(match, 3).map { DueMoment(year: $0, month: month, day: day) } ?? nearest(month: month, day: day, to: sentAt)
            add(match, moment, isExplicit: true)
        }
        for match in Self.relativeDay.matches(in: folded) {
            let offset = switch part(match, 1) ?? "" {
            case "day after tomorrow", "obur gun": 2
            case "tomorrow", "yarin": 1
            default: 0
            }
            add(match, moment(sentAt, adding: offset), isExplicit: false)
        }
        for match in Self.countedDays.matches(in: folded) {
            guard let word = part(match, 1) ?? part(match, 3), let count = Int(word) ?? Self.counts[word] else { continue }
            let unit = part(match, 2) ?? part(match, 4) ?? ""
            add(match, moment(sentAt, adding: unit.hasPrefix("week") || unit == "hafta" ? count * 7 : count), isExplicit: false)
        }
        for match in Self.englishWeekday.matches(in: folded) + Self.turkishWeekday.matches(in: folded) {
            guard let name = part(match, 2) ?? (match.numberOfRanges > 3 ? part(match, 3) : nil), let weekday = Self.weekdays[name] else { continue }
            let prefix = part(match, 1) ?? ""
            if Self.alreadyPast.isFound(in: prefix) { continue }
            add(match, weekdayMoment(weekday, prefix: prefix, sentAt: sentAt), isExplicit: false)
        }
        for match in Self.vague.matches(in: folded) { add(match, nil, isExplicit: false) }
        return found
    }

    private struct Time {
        let range: NSRange
        let hour: Int
        let minute: Int
    }

    private func times(in folded: String) -> [Time] {
        let text = folded as NSString
        func part(_ match: NSTextCheckingResult, _ index: Int) -> String? {
            let range = match.range(at: index)
            return range.location == NSNotFound ? nil : text.substring(with: range)
        }
        func hour(_ value: Int, _ half: String?) -> Int {
            guard let half else { return value }
            return half.hasPrefix("p") ? (value == 12 ? 12 : value + (value < 12 ? 12 : 0)) : (value == 12 ? 0 : value)
        }
        var times = Self.clockTime.matches(in: folded).compactMap { match -> Time? in
            guard let value = part(match, 1).flatMap({ Int($0) }), let minute = part(match, 2).flatMap({ Int($0) }) else { return nil }
            return Time(range: match.range, hour: hour(value, part(match, 3)), minute: minute)
        }
        times += Self.noon.matches(in: folded).map { Time(range: $0.range, hour: 12, minute: 0) }
        times += Self.halfDayTime.matches(in: folded).compactMap { match in
            part(match, 1).flatMap { Int($0) }.map { Time(range: match.range, hour: hour($0, part(match, 2)), minute: 0) }
        }
        for match in Self.turkishTime.matches(in: folded) where !times.contains(where: { NSIntersectionRange($0.range, match.range).length > 0 }) {
            guard let value = part(match, 1).flatMap({ Int($0) }) else { continue }
            times.append(Time(range: match.range, hour: value, minute: part(match, 2).flatMap { Int($0) } ?? 0))
        }
        return times.sorted { $0.range.location < $1.range.location }
    }

    private func moment(_ date: Date, adding days: Int) -> DueMoment {
        DueMoment(day: calendar.date(byAdding: .day, value: days, to: date) ?? date, calendar: calendar)
    }

    private func weekdayMoment(_ weekday: Int, prefix: String, sentAt: Date) -> DueMoment? {
        let today = calendar.component(.weekday, from: sentAt)
        let ahead = (weekday - today + 7) % 7
        switch prefix {
        case "next", "gelecek":
            return nil
        case "haftaya", "gelecek hafta":
            let sinceMonday = (today + 5) % 7
            return moment(sentAt, adding: 7 - sinceMonday + (weekday + 5) % 7)
        case "this", "bu":
            return moment(sentAt, adding: ahead)
        default:
            return ahead == 0 ? nil : moment(sentAt, adding: ahead)
        }
    }

    private func nearest(month: Int, day: Int, to sentAt: Date) -> DueMoment? {
        let year = calendar.component(.year, from: sentAt)
        return [year - 1, year, year + 1]
            .map { DueMoment(year: $0, month: month, day: day) }
            .filter(\.isValid)
            .min { abs($0.startOfDay(in: calendar).timeIntervalSince(sentAt)) < abs($1.startOfDay(in: calendar).timeIntervalSince(sentAt)) }
    }

    private func looksTurkish(_ folded: String) -> Bool {
        [" ve ", " icin", " bir ", " kadar", " ile ", "teslim", "odev"].contains { folded.contains($0) }
    }
}
