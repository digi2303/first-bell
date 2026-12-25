import BellCore
import SwiftUI

struct SkippedView: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        if model.skipped.isEmpty {
            ContentUnavailableView("No skipped mail", systemImage: "tray", description: Text("Mail that First Bell leaves out ends up here, along with the reason."))
        } else {
            List(model.skipped) { SkippedRow(item: $0) }
                .listStyle(.inset)
        }
    }
}

private struct SkippedRow: View {
    let item: MailItem
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.displaySender)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    Text(item.receivedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(item.subject)
                    .lineLimit(2)
                Text(item.reason.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("This is important") { model.choose(.important, for: item) }
        }
        .padding(.vertical, 4)
        .contextMenu {
            if model.canOpen(item.messageID) {
                Button("Open in Mail") { model.open(item.messageID) }
            }
            TeacherButton(address: item.senderAddress)
        }
    }
}
