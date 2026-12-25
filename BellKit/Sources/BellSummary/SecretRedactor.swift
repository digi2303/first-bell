import BellCore
import Foundation

public enum SecretRedactor {
    private static let cue = TextPattern(literal: "(verification|security|login|log-in|sign-?in|access|confirmation|one-?time|authentication|2-step|two-factor) (code|pin|password|passcode)|passcode|\\botp\\b|\\bcode is\\b|\\bpin is\\b|\\b(your|use) .{0,30}(code|pin)\\b|(dogrulama|guvenlik|onay|giris|erisim|aktivasyon) (kodu|sifresi)|tek kullanimlik|\\bkodunuz\\b|\\bsifreniz\\b|\\bkod: ")
    private static let token = TextPattern(literal: "\\b[A-Z]{1,3}-\\d{4,8}\\b|\\b\\d{3}[ -]\\d{3}\\b|\\b\\d{4,8}\\b|\\b(?=[A-Z0-9]*\\d)(?=[A-Z0-9]*[A-Z])[A-Z0-9]{5,10}\\b")
    private static let mask = "\u{2022}\u{2022}\u{2022}\u{2022}"

    public static func containsCode(_ text: String) -> Bool {
        cue.isFound(in: FoldedText.fold(text)) && !token.matches(in: text).isEmpty
    }

    public static func redact(_ text: String, context: String = "") -> String {
        guard cue.isFound(in: FoldedText.fold(text)) || cue.isFound(in: FoldedText.fold(context)) else { return text }
        return token.replacing(in: text, with: mask)
    }
}
