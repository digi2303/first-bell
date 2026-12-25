import Foundation

struct MailEventError: Error {
    let code: Int
}

struct MailObject {
    let descriptor: NSAppleEventDescriptor

    static var root: MailObject { MailObject(descriptor: .null()) }

    func property(_ code: String) -> MailObject {
        specifier(want: "prop", form: "prop", data: NSAppleEventDescriptor(typeCode: fourCharCode(code)))
    }

    func element(_ type: String, index: Int) -> MailObject {
        specifier(want: type, form: "indx", data: NSAppleEventDescriptor(int32: Int32(index)))
    }

    func element(_ type: String, identifier: Int32) -> MailObject {
        specifier(want: type, form: "ID  ", data: NSAppleEventDescriptor(int32: identifier))
    }

    func all(_ type: String) -> MailObject {
        var ordinal = fourCharCode("all ")
        let data = NSAppleEventDescriptor(descriptorType: fourCharCode("abso"), bytes: &ordinal, length: 4)!
        return specifier(want: type, form: "indx", data: data)
    }

    func elements(_ type: String, from first: Int, through last: Int) -> MailObject {
        let current = MailObject(descriptor: NSAppleEventDescriptor(descriptorType: fourCharCode("ccnt"), bytes: nil, length: 0)!)
        let bounds = NSAppleEventDescriptor.record()
        bounds.setDescriptor(current.element(type, index: first).descriptor, forKeyword: fourCharCode("star"))
        bounds.setDescriptor(current.element(type, index: last).descriptor, forKeyword: fourCharCode("stop"))
        return specifier(want: type, form: "rang", data: bounds.coerce(toDescriptorType: fourCharCode("rang"))!)
    }

    private func specifier(want: String, form: String, data: NSAppleEventDescriptor) -> MailObject {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: fourCharCode(want)), forKeyword: fourCharCode("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: fourCharCode(form)), forKeyword: fourCharCode("form"))
        record.setDescriptor(data, forKeyword: fourCharCode("seld"))
        record.setDescriptor(descriptor, forKeyword: fourCharCode("from"))
        return MailObject(descriptor: record.coerce(toDescriptorType: fourCharCode("obj "))!)
    }
}

enum MailEvents {
    static func get(_ object: MailObject, asText: Bool = false, timeout: TimeInterval = 15) throws -> NSAppleEventDescriptor {
        let event = makeEvent("getd", object)
        if asText {
            event.setParam(NSAppleEventDescriptor(typeCode: fourCharCode("utxt")), forKeyword: fourCharCode("rtyp"))
        }
        return try send(event, timeout: timeout)
    }

    static func count(_ type: String, of object: MailObject, timeout: TimeInterval = 15) throws -> Int {
        let event = makeEvent("cnte", object)
        event.setParam(NSAppleEventDescriptor(typeCode: fourCharCode(type)), forKeyword: fourCharCode("kocl"))
        return Int(try send(event, timeout: timeout).int32Value)
    }

    private static func makeEvent(_ identifier: String, _ object: MailObject) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: fourCharCode("core"),
            eventID: fourCharCode(identifier),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: "com.apple.mail"),
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(object.descriptor, forKeyword: fourCharCode("----"))
        return event
    }

    private static func send(_ event: NSAppleEventDescriptor, timeout: TimeInterval) throws -> NSAppleEventDescriptor {
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: timeout)
        } catch {
            throw MailEventError(code: (error as NSError).code)
        }
        if let code = reply.paramDescriptor(forKeyword: fourCharCode("errn"))?.int32Value, code != 0 {
            throw MailEventError(code: Int(code))
        }
        return reply.paramDescriptor(forKeyword: fourCharCode("----")) ?? .null()
    }
}

func fourCharCode(_ text: String) -> FourCharCode {
    text.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
}
