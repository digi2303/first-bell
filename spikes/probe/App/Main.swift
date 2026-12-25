import AppKit
import Foundation

@main
struct Probe {
    static func main() async {
        let arguments = CommandLine.arguments
        guard arguments.count >= 3 else {
            print("usage: BellProbe <system|mail|cloud|summary|widget|kit-inbox|kit-headers|kit-en|kit-tr> <output file>")
            exit(2)
        }
        let report: [String: Any]
        switch arguments[1] {
        case "system": report = SystemProbe.run()
        case "mail": report = await MailProbe.run()
        case "cloud": report = CloudProbe.run()
        case "summary": report = await SummaryProbe.run()
        case "widget": report = WidgetProbe.run()
        case "kit-headers": report = await KitProbe.groupHeaders()
        case "kit-inbox": report = await KitProbe.inboxWithReadStatus()
        case "kit-en": report = await KitProbe.invented(language: "en")
        case "kit-tr": report = await KitProbe.invented(language: "tr")
        default: report = ["error": "unknown mode"]
        }
        let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try? data?.write(to: URL(fileURLWithPath: arguments[2]))
        exit(0)
    }
}

func elapsed(_ start: ContinuousClock.Instant) -> Double {
    let duration = ContinuousClock.now - start
    let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    return (seconds * 1000).rounded() / 1000
}
