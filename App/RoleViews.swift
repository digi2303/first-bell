import BellCore
import SwiftUI

extension SchoolRole {
    var title: LocalizedStringResource {
        switch self {
        case .student: "Student"
        case .teacher: "Teacher"
        }
    }

    var suggestion: LocalizedStringResource {
        switch self {
        case .student: "Your address looks like a student address."
        case .teacher: "Your address looks like a teacher address."
        }
    }

    var switchTitle: LocalizedStringResource {
        switch self {
        case .student: "Switch to Student Mode"
        case .teacher: "Switch to Teacher Mode"
        }
    }
}

extension DomainAudience {
    var title: LocalizedStringResource {
        switch self {
        case .everyone: "Everyone"
        case .teachers: "Teachers"
        case .students: "Students"
        }
    }
}

struct RolePicker: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Picker("Mode", selection: Binding(get: { model.preferences.role }, set: { model.setRole($0) })) {
            ForEach(SchoolRole.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .accessibilityIdentifier("role")
    }
}

struct RoleSuggestion: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        if let role = model.suggestedRole {
            HStack {
                Text(role.suggestion)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { model.setRole(role) } label: { Text(role.switchTitle) }
            }
        }
    }
}

struct SchoolDomainLine: View {
    let domain: String
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack {
            Picker(selection: Binding(get: { model.preferences.audience(of: domain) }, set: { model.setAudience($0, of: domain) })) {
                ForEach(DomainAudience.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: {
                Text(domain)
            }
            RemoveButton(text: domain) { model.changePreferences { [domain] in $0.removeSchoolDomain(domain) } }
        }
    }
}

struct RemoveButton: View {
    let text: String
    let remove: () -> Void

    var body: some View {
        Button("Remove", systemImage: "minus.circle", action: remove)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("Remove \(text)"))
    }
}
