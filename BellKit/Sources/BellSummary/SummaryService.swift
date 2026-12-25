import Foundation

public struct SummaryService: Sendable {
    private let model: (any SummaryEngine & ImportanceJudge)?
    private let availability: @Sendable (String) -> SummaryMode
    private let plain = PlainEngine()

    public init() {
        if #available(macOS 26.0, *) {
            model = ModelEngine()
            availability = { ModelEngine.mode(languageCode: $0) }
        } else {
            model = nil
            availability = { _ in .systemTooOld }
        }
    }

    public init(model: (any SummaryEngine & ImportanceJudge)?, availability: @escaping @Sendable (String) -> SummaryMode) {
        self.model = model
        self.availability = availability
    }

    public static let plainOnly = SummaryService(model: nil) { _ in .macNotSupported }

    public func mode(languageCode: String, usesModel: Bool) -> SummaryMode {
        usesModel ? availability(languageCode) : .disabledByUser
    }

    public func summarize(_ request: SummaryRequest, usesModel: Bool) async -> MailSummary {
        if InstructionGuard.isFound(in: request.subject + "\n" + request.body) {
            return MailSummary(sentence: SecretRedactor.redact(request.subject, context: request.body), deadline: .notAsked, isFromModel: false)
        }
        var summary: MailSummary?
        if let model, mode(languageCode: request.languageCode, usesModel: usesModel) == .model {
            summary = try? await model.summarize(request)
        }
        if summary == nil { summary = try? await plain.summarize(request) }
        var result = summary ?? MailSummary(sentence: request.subject, deadline: .notAsked, isFromModel: false)
        result.sentence = SecretRedactor.redact(result.sentence, context: request.subject + "\n" + request.body)
        return result
    }

    public func isImportant(_ request: SummaryRequest, usesModel: Bool) async -> Bool? {
        guard let model, mode(languageCode: request.languageCode, usesModel: usesModel) == .model,
              !InstructionGuard.isFound(in: request.subject + "\n" + request.body) else { return nil }
        return try? await model.isImportant(request)
    }
}
