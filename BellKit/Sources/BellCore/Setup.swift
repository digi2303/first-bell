import Foundation

public enum SetupStep: String, Codable, CaseIterable, Sendable {
    case welcome
    case mail
    case firstBrief
    case extras

    public var next: SetupStep? { neighbor(1) }
    public var previous: SetupStep? { neighbor(-1) }

    private func neighbor(_ distance: Int) -> SetupStep? {
        guard let index = Self.allCases.firstIndex(of: self), Self.allCases.indices.contains(index + distance) else { return nil }
        return Self.allCases[index + distance]
    }
}

public struct SetupProgress: Codable, Equatable, Sendable {
    public var step = SetupStep.welcome
    public var isFinished = false
    public var isMailConnected = false

    public init() {}
}

public struct SetupFacts: Equatable, Sendable {
    public var isMailRead: Bool
    public var hasBrief: Bool
    public var areNotificationsAllowed: Bool
    public var opensAtLogin: Bool

    public init(isMailRead: Bool, hasBrief: Bool, areNotificationsAllowed: Bool, opensAtLogin: Bool) {
        self.isMailRead = isMailRead
        self.hasBrief = hasBrief
        self.areNotificationsAllowed = areNotificationsAllowed
        self.opensAtLogin = opensAtLogin
    }

    public func isDone(_ step: SetupStep) -> Bool {
        switch step {
        case .welcome: false
        case .mail: isMailRead
        case .firstBrief: hasBrief
        case .extras: areNotificationsAllowed && opensAtLogin
        }
    }
}
