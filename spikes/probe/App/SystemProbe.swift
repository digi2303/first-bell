import Foundation
import FoundationModels

enum SystemProbe {
    static func run() -> [String: Any] {
        var report: [String: Any] = [
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "architecture": architecture,
            "bundleVersion": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        ]
        if #available(macOS 26.0, *) {
            let model = SystemLanguageModel.default
            report["availability"] = String(describing: model.availability)
            report["contextSize"] = model.contextSize
            report["supportsTurkish"] = model.supportsLocale(Locale(identifier: "tr_TR"))
            report["supportsEnglish"] = model.supportsLocale(Locale(identifier: "en_US"))
            report["languages"] = model.supportedLanguages.map(\.maximalIdentifier).sorted()
        } else {
            report["availability"] = "framework missing on this system"
        }
        return report
    }

    static var architecture: String {
        #if arch(arm64)
        "arm64"
        #else
        "x86_64"
        #endif
    }
}
