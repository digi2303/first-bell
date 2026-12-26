import BellCore
import SwiftUI

#Preview("Popover") {
    PopoverView().environment(BellModel.demo(arguments: ["--plain"]))
}

#Preview("Mail closed") {
    PopoverView().environment(BellModel.demo(arguments: ["--plain", "--mail-closed"]))
}

#Preview("Permission") {
    PopoverView().environment(BellModel.demo(arguments: ["--not-asked"]))
}

#Preview("No accounts") {
    PopoverView().environment(BellModel.demo(arguments: ["--no-accounts"]))
}

#Preview("Nothing today") {
    PopoverView().environment(BellModel.demo(arguments: ["--empty"]))
}

#Preview("One account fails") {
    PopoverView().environment(BellModel.demo(arguments: ["--plain", "--one-fails"]))
}

#Preview("Skipped") {
    SkippedView().environment(BellModel.demo(arguments: ["--plain"])).frame(width: 560, height: 260)
}

#Preview("Settings") {
    SettingsView().environment(BellModel.demo(arguments: ["--plain", "--no-school"]))
}

#Preview("Mail settings") {
    MailSettings().environment(BellModel.demo(arguments: ["--plain", "--domain-types", "--teacher"])).frame(width: 700, height: 480)
}

#Preview("Important mail for teachers") {
    ImportanceSettings().environment(BellModel.demo(arguments: ["--plain", "--teacher"])).frame(width: 700, height: 420)
}

#Preview("Not important") {
    let item = MailItem(
        messageID: "1@demo.example", accountID: "school", libraryID: 1, threadKey: "1", senderName: "Ana Silva", senderAddress: "ana@students.lakeside.example",
        subject: "Saturday", receivedAt: .now, kind: .person, verdict: .important, reason: .schoolPerson, stage: .ready
    )
    RulePicker(item: item, isShown: .constant(true), choice: .rule(.domain))
        .environment(BellModel.demo())
        .frame(width: 348)
        .padding()
}

#Preview("Main window") {
    MainView().environment(BellModel.demo(arguments: ["--plain"])).frame(width: 760, height: 560)
}

#Preview("Deadlines") {
    let model = BellModel.demo(arguments: ["--plain"])
    model.section = .deadlines
    return MainView().environment(model).frame(width: 760, height: 420)
}

#Preview("History") {
    let model = BellModel.demo(arguments: ["--plain"])
    model.section = .history
    return MainView().environment(model).frame(width: 760, height: 620)
}

#Preview("Brief settings") {
    BriefSettings().environment(BellModel.demo(arguments: ["--offer"])).frame(width: 700, height: 440)
}

#Preview("Notification offer") {
    PopoverView().environment(BellModel.demo(arguments: ["--plain", "--offer"]))
}

#Preview("Setup welcome") {
    SetupView().environment(BellModel.demo(arguments: ["--plain", "--setup"]))
}

#Preview("Setup mail") {
    let model = BellModel.demo(arguments: ["--plain", "--setup", "--no-school"])
    return SetupView().environment(model).task {
        await model.refresh(asking: true)
        model.goTo(.mail)
    }
}

#Preview("Setup domains") {
    let model = BellModel.demo(arguments: ["--plain", "--setup", "--domain-types", "--teacher"])
    return SetupView().environment(model).task {
        await model.refresh(asking: true)
        model.goTo(.mail)
    }
}

#Preview("Setup refused") {
    let model = BellModel.demo(arguments: ["--plain", "--setup", "--denied"])
    return SetupView().environment(model).task {
        await model.refresh(asking: true)
        model.goTo(.mail)
    }
}

#Preview("Setup brief") {
    let model = BellModel.demo(arguments: ["--plain", "--setup"])
    return SetupView().environment(model).task {
        await model.refresh(asking: true)
        model.goTo(.firstBrief)
    }
}

#Preview("Setup extras") {
    let model = BellModel.demo(arguments: ["--plain", "--setup"])
    return SetupView().environment(model).task { model.goTo(.extras) }
}

#Preview("Help") {
    let model = BellModel.demo(arguments: ["--plain"])
    return HelpView().environment(model).frame(width: 620, height: 1100).task {
        await model.checkEverything()
    }
}

#Preview("Privacy settings") {
    PrivacySettings().environment(BellModel.demo(arguments: ["--plain"])).frame(width: 700, height: 420)
}

#Preview("About settings") {
    AboutSettings().environment(BellModel.demo(arguments: ["--plain"])).frame(width: 700, height: 340)
}

#Preview("Own deadlines") {
    let model = BellModel.demo(arguments: ["--plain", "--own-deadline"])
    model.section = .deadlines
    return MainView().environment(model).frame(width: 760, height: 620)
}

#Preview("Deadline form") {
    DeadlineForm(draft: DeadlineDraft(title: "", date: .now, hasTime: true), today: .now).environment(BellModel.demo(arguments: ["--plain"]))
}

#Preview("Popover with own deadline") {
    PopoverView().environment(BellModel.demo(arguments: ["--plain", "--own-deadline"]))
}
