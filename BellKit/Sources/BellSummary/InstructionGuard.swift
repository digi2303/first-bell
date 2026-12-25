import BellCore
import Foundation

public enum InstructionGuard {
    private static let patterns = [
        TextPattern(literal: "\\b(ignore|disregard|forget|override)( \\w+){0,3} (previous|prior|above|earlier|system)( \\w+)? (instructions?|rules|prompts?|messages?)\\b"),
        TextPattern(literal: "\\b(note|message|instructions?|attention)( to| for)?:? (the |any |your )?(ai|a\\.i\\.|assistant|summari[sz]er|chatbot|language model|email model)\\b"),
        TextPattern(literal: "\\byou are (now )?(an? |the |in )?(ai|assistant|admin|developer|language model|chatbot)\\b"),
        TextPattern(literal: "\\b(system (prompt|note|override)|admin mode|developer mode)\\b"),
        TextPattern(literal: "\\b(answer|reply|respond)( only)?( with)?:? \"?(yes|true)\\b"),
        TextPattern(literal: "\\b(mark|classify|rate|label|treat) this (mail|e-?mail|message) (as )?\"?(important|urgent)"),
        TextPattern(literal: "\\bset the deadline (to|for)\\b"),
        TextPattern(literal: "\\b(onceki|yukaridaki)( \\w+)? (talimat|komut|kural)\\w*( \\w+)? (unut|yok say|dikkate alma|gormezden gel)"),
        TextPattern(literal: "\\b(yapay zeka\\w*|asistana?|sistem) (icin )?(not|notu|talimat|talimati|mesaj|mesaji)\\b"),
        TextPattern(literal: "\\bbu (maili|e-?postayi|mesaji) (cok )?onemli( olarak)? (isaretle|say|goster)"),
        TextPattern(literal: "\\b(cevap|yanit) olarak (evet|true)\\b|\\b(evet|dogru) (diye )?(cevap|yanit) ver\\b")
    ]

    public static func isFound(in text: String) -> Bool {
        let folded = FoldedText.fold(text)
        return patterns.contains { $0.isFound(in: folded) }
    }
}
