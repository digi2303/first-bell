import AppKit

struct MailObject {
    let descriptor: NSAppleEventDescriptor

    static var root: MailObject { MailObject(descriptor: .null()) }

    func property(_ code: String) -> MailObject {
        specifier(want: "prop", form: "prop", data: NSAppleEventDescriptor(typeCode: MailEvents.code(code)))
    }

    func element(_ type: String, index: Int) -> MailObject {
        specifier(want: type, form: "indx", data: NSAppleEventDescriptor(int32: Int32(index)))
    }

    func element(_ type: String, name: String) -> MailObject {
        specifier(want: type, form: "name", data: NSAppleEventDescriptor(string: name))
    }

    func element(_ type: String, identifier: Int) -> MailObject {
        specifier(want: type, form: "ID  ", data: NSAppleEventDescriptor(int32: Int32(truncatingIfNeeded: identifier)))
    }

    func all(_ type: String) -> MailObject {
        var ordinal = MailEvents.code("all ")
        let data = NSAppleEventDescriptor(descriptorType: MailEvents.code("abso"), bytes: &ordinal, length: 4) ?? .null()
        return specifier(want: type, form: "indx", data: data)
    }

    func elements(_ type: String, _ positions: ClosedRange<Int>) -> MailObject {
        let current = MailObject(descriptor: NSAppleEventDescriptor(descriptorType: MailEvents.code("ccnt"), bytes: nil, length: 0) ?? .null())
        let bounds = NSAppleEventDescriptor.record()
        bounds.setDescriptor(current.element(type, index: positions.lowerBound).descriptor, forKeyword: MailEvents.code("star"))
        bounds.setDescriptor(current.element(type, index: positions.upperBound).descriptor, forKeyword: MailEvents.code("stop"))
        return specifier(want: type, form: "rang", data: bounds.coerce(toDescriptorType: MailEvents.code("rang")) ?? bounds)
    }

    private func specifier(want: String, form: String, data: NSAppleEventDescriptor) -> MailObject {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: MailEvents.code(want)), forKeyword: MailEvents.code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: MailEvents.code(form)), forKeyword: MailEvents.code("form"))
        record.setDescriptor(data, forKeyword: MailEvents.code("seld"))
        record.setDescriptor(descriptor, forKeyword: MailEvents.code("from"))
        return MailObject(descriptor: record.coerce(toDescriptorType: MailEvents.code("obj ")) ?? record)
    }
}

enum MailEvents {
    static let mailIdentifier = "com.apple.mail"

    static func get(_ object: MailObject, asText: Bool = false, timeout: TimeInterval = 15) throws -> NSAppleEventDescriptor {
        let event = makeEvent("getd", object)
        if asText { event.setParam(NSAppleEventDescriptor(typeCode: code("utxt")), forKeyword: code("rtyp")) }
        return try send(event, timeout: timeout)
    }

    static func list(_ object: MailObject, timeout: TimeInterval = 15) throws -> [NSAppleEventDescriptor] {
        let reply = try get(object, timeout: timeout)
        guard reply.descriptorType == code("list") else { return [reply] }
        return stride(from: 1, through: reply.numberOfItems, by: 1).compactMap { reply.atIndex($0) }
    }

    static func count(_ type: String, of object: MailObject, timeout: TimeInterval = 15) throws -> Int {
        let event = makeEvent("cnte", object)
        event.setParam(NSAppleEventDescriptor(typeCode: code(type)), forKeyword: code("kocl"))
        return Int(try send(event, timeout: timeout).int32Value)
    }

    static func code(_ text: String) -> FourCharCode {
        text.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }

    private static func makeEvent(_ identifier: String, _ object: MailObject) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code(identifier),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: mailIdentifier),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(object.descriptor, forKeyword: code("----"))
        return event
    }

    static var isMailRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: mailIdentifier).isEmpty
    }

    private static func send(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        guard isMailRunning else { throw failure(Int(procNotFound)) }
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: timeout)
        } catch {
            throw failure((error as NSError).code)
        }
        if let number = reply.paramDescriptor(forKeyword: code("errn"))?.int32Value, number != 0 { throw failure(Int(number)) }
        return reply.paramDescriptor(forKeyword: code("----")) ?? .null()
    }

    private static func failure(_ number: Int) -> MailProviderError {
        switch number {
        case -1712: .timedOut
        case -1728, -1719: .notFound
        default: .mailError(number)
        }
    }
}
