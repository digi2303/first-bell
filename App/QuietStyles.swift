import SwiftUI

struct QuietFoldStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietFold(configuration: configuration)
    }
}

private struct QuietFold: View {
    let configuration: DisclosureGroupStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOpen: Bool { configuration.isExpanded }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { configuration.isExpanded.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .frame(width: 12)
                        .accessibilityHidden(true)
                    configuration.label
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? Text("Expanded") : Text("Collapsed"))
            if isOpen { configuration.content }
        }
    }
}

struct FoldTitle: View {
    let title: Text
    @Binding var isOpen: Bool

    var body: some View {
        Button { isOpen.toggle() } label: {
            title
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct QuietIconStyle: ButtonStyle {
    var size: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        QuietIcon(configuration: configuration, size: size)
    }
}

private struct QuietIcon: View {
    let configuration: ButtonStyleConfiguration
    let size: CGFloat
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.body.weight(.medium))
            .foregroundStyle(isHovered ? .primary : .secondary)
            .frame(width: size, height: size)
            .background(.quaternary.opacity(configuration.isPressed ? 1 : isHovered ? 0.6 : 0), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}

struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MenuRow(configuration: configuration)
    }
}

private struct MenuRow: View {
    let configuration: ButtonStyleConfiguration
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .padding(.horizontal, 10)
            .background(.quaternary.opacity(configuration.isPressed ? 1 : isHovered ? 0.6 : 0), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}
