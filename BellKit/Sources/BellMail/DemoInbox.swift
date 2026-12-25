import BellCore
import Foundation

public enum DemoInbox {
    public static let schoolDomain = "lakeside.example"
    public static let studentDomain = "students.lakeside.example"

    public static func state(now: Date, isTurkish: Bool) -> ScriptedMailProvider.State {
        var state = ScriptedMailProvider.State()
        let own = "deniz@students.lakeside.example"
        state.accounts = [
            MailAccount(id: "school", name: "Lakeside", addresses: [own]),
            MailAccount(id: "home", name: "iCloud", addresses: ["deniz@home.example"])
        ]
        func mail(_ id: Int, _ hours: Double, _ sender: String, _ subject: String, _ body: String, to: String = own, headers: String = "") -> ScriptedMail {
            ScriptedMail(id: id, sender: sender, subject: subject, receivedAt: now.addingTimeInterval(-hours * 3600), headers: "To: \(to)\n\(headers)", body: body)
        }
        let classroom = "Google Classroom <no-reply@classroom.google.com>"
        let bulk = "List-Unsubscribe: <https://example.org/u>"
        let home = "deniz@home.example"
        state.mail = isTurkish ? [
            "school": [
                mail(8, 1, "Selin Aksoy <selin.aksoy@lakeside.example>", "Deney raporu", "Merhaba arkadaşlar,\n\nDeney raporunu yarın 23:59'a kadar yüklemenizi istiyorum. Veri tablosunu da ekleyin.\n\nSelin Aksoy\nBiyoloji Öğretmeni"),
                mail(7, 2, classroom, "Yeni ödev: \"Ticaret yolları haritası\"", "Murat Yıldız yeni bir ödev yayınladı.\nHaritayı çizin ve üç limanı işaretleyin. 2 gün içinde teslim edin."),
                mail(6, 3, classroom, "Ödeviniz teslim edildi: \"Nehirler\"", "Çalışmanız zamanında teslim edildi."),
                mail(5, 5, classroom, "Elif Demirtaş özel yorum yaptı: \"Şiir\"", "Elif Demirtaş özel yorum ekledi:\nSon kıtayı yeniden yazarsan çok daha güçlü olur."),
                mail(4, 8, "Kerem Aydın <kerem@students.lakeside.example>", "Cumartesi maçı", "Selam Deniz,\nCumartesi günü maça geliyor musun? Bir kişi eksiğiz.")
            ],
            "home": [
                mail(13, 2, "Örnek Posta <no-reply@accounts.example>", "Yeni oturum açıldı", "Hesabınıza yeni bir cihazdan giriş yapıldı.", to: home),
                mail(12, 4, "Kitap Dünyası <kampanya@kitap.example>", "Sınav kitaplarında %50 indirim", "Hemen al.", to: home, headers: bulk),
                mail(11, 6, "Kargo <destek@kargo.example>", "Gönderiniz yolda", "Gönderiniz bugün dağıtıma çıktı.", to: home)
            ]
        ] : [
            "school": [
                mail(8, 1, "Laura Bennett <l.bennett@lakeside.example>", "Lab report", "Hi everyone,\n\nPlease upload your lab report by tomorrow, 11:59 pm. Include the data table.\n\nMs. Bennett\nBiology"),
                mail(7, 2, classroom, "New assignment: \"Map of trade routes\"", "Tom Hale posted a new assignment.\nDraw the map and mark three harbors. Hand it in within 2 days."),
                mail(6, 3, classroom, "You turned in \"Essay on rivers\"", "Your work was turned in on time."),
                mail(5, 5, classroom, "Mina Park commented on \"Poetry\"", "Mina Park commented on your work:\nThe last verse would be much stronger with a second draft."),
                mail(4, 8, "Ana Silva <ana@students.lakeside.example>", "Saturday's match", "Hi Deniz,\nAre you coming to the match on Saturday? We are one player short.")
            ],
            "home": [
                mail(13, 2, "Example Mail <no-reply@accounts.example>", "New sign-in on your account", "Your account was opened on a new device.", to: home),
                mail(12, 4, "Book World <hello@books.example>", "Exam season sale: 30% off", "Shop now.", to: home, headers: bulk),
                mail(11, 6, "Parcel Service <support@parcel.example>", "Your parcel is on its way", "Your parcel left the depot this morning.", to: home)
            ]
        ]
        return state
    }
}
