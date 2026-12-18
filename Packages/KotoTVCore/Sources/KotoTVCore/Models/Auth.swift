import Foundation
#if canImport(UIKit)
import UIKit
#endif

public enum UserRole: String, Codable, Sendable, Hashable {
    case admin
    case member

    public var displayName: String {
        switch self {
            case .admin: String(localized: "管理者", bundle: .module)
            case .member: String(localized: "メンバー", bundle: .module)
        }
    }
}

public struct AuthUser: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let username: String
    public let displayName: String
    public let role: UserRole
    public let disabled: Bool
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: String,
        username: String,
        displayName: String,
        role: UserRole,
        disabled: Bool,
        createdAt: Date = .now,
        updatedAt: Date = .now,
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.role = role
        self.disabled = disabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct UserSessionInfo: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let deviceName: String
    public let platform: String
    public let clientName: String
    public let lastUsedAt: Date
    public let expiresAt: Date
    public let createdAt: Date
    public let isCurrent: Bool

    public init(
        id: String,
        deviceName: String,
        platform: String,
        clientName: String,
        lastUsedAt: Date,
        expiresAt: Date,
        createdAt: Date,
        isCurrent: Bool = false,
    ) {
        self.id = id
        self.deviceName = deviceName
        self.platform = platform
        self.clientName = clientName
        self.lastUsedAt = lastUsedAt
        self.expiresAt = expiresAt
        self.createdAt = createdAt
        self.isCurrent = isCurrent
    }
}

public struct AuthStatusResponse: Codable, Sendable, Equatable {
    public let authEnabled: Bool
    public let needsSetup: Bool
    public let quickConnectEnabled: Bool
    public let authenticated: Bool
    public let user: AuthUser?

    public init(
        authEnabled: Bool,
        needsSetup: Bool,
        quickConnectEnabled: Bool,
        authenticated: Bool,
        user: AuthUser?,
    ) {
        self.authEnabled = authEnabled
        self.needsSetup = needsSetup
        self.quickConnectEnabled = quickConnectEnabled
        self.authenticated = authenticated
        self.user = user
    }
}

public struct DeviceIdentity: Codable, Sendable, Equatable {
    public let deviceName: String
    public let platform: String
    public let clientName: String

    public init(deviceName: String, platform: String, clientName: String = "KotoTV Apple") {
        self.deviceName = deviceName
        self.platform = platform
        self.clientName = clientName
    }

    @MainActor
    public static func current() -> DeviceIdentity {
        #if os(tvOS)
        return DeviceIdentity(deviceName: UIDevice.current.name, platform: "tvOS", clientName: "KotoTV Apple TV")
        #elseif os(iOS)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        return DeviceIdentity(
            deviceName: UIDevice.current.name,
            platform: isPad ? "iPadOS" : "iOS",
            clientName: isPad ? "KotoTV iPad" : "KotoTV iPhone",
        )
        #elseif os(macOS)
        let host = Host.current().localizedName ?? "Mac"
        return DeviceIdentity(deviceName: host, platform: "macOS", clientName: "KotoTV Mac")
        #else
        return DeviceIdentity(deviceName: "Apple Device", platform: "Apple", clientName: "KotoTV Apple")
        #endif
    }
}

public struct SetupAdminRequest: Codable, Sendable, Equatable {
    public let username: String
    public let displayName: String
    public let password: String
    public let deviceName: String
    public let platform: String
    public let clientName: String

    public init(username: String, displayName: String, password: String, device: DeviceIdentity) {
        self.username = username
        self.displayName = displayName
        self.password = password
        deviceName = device.deviceName
        platform = device.platform
        clientName = device.clientName
    }
}

public struct LoginRequest: Codable, Sendable, Equatable {
    public let username: String
    public let password: String
    public let deviceName: String
    public let platform: String
    public let clientName: String

    public init(username: String, password: String, device: DeviceIdentity) {
        self.username = username
        self.password = password
        deviceName = device.deviceName
        platform = device.platform
        clientName = device.clientName
    }
}

public struct AuthTokenResponse: Codable, Sendable, Equatable {
    public let token: String
    public let user: AuthUser
    public let session: UserSessionInfo

    public init(token: String, user: AuthUser, session: UserSessionInfo) {
        self.token = token
        self.user = user
        self.session = session
    }
}

public struct SessionListResponse: Codable, Sendable, Equatable {
    public let sessions: [UserSessionInfo]

    public init(sessions: [UserSessionInfo]) {
        self.sessions = sessions
    }
}

public enum QuickConnectState: String, Codable, Sendable, Hashable {
    case pending
    case authorized
    case consumed
    case expired
}

public struct QuickConnectInitiateResponse: Codable, Sendable, Equatable {
    public let secret: String
    public let code: String
    public let expiresAt: Date

    public init(secret: String, code: String, expiresAt: Date) {
        self.secret = secret
        self.code = code
        self.expiresAt = expiresAt
    }

    public var formattedCode: String {
        guard code.count == 6 else { return code }
        let idx = code.index(code.startIndex, offsetBy: 3)
        return "\(code[..<idx]) \(code[idx...])"
    }
}

public struct QuickConnectStatusResponse: Codable, Sendable, Equatable {
    public let status: QuickConnectState
    public let code: String
    public let expiresAt: Date
    public let deviceName: String
    public let platform: String

    public init(
        status: QuickConnectState,
        code: String,
        expiresAt: Date,
        deviceName: String,
        platform: String,
    ) {
        self.status = status
        self.code = code
        self.expiresAt = expiresAt
        self.deviceName = deviceName
        self.platform = platform
    }
}

public struct QuickConnectAuthorizeResponse: Codable, Sendable, Equatable {
    public let authorized: Bool
    public let deviceName: String
    public let platform: String
    public let clientName: String

    public init(authorized: Bool, deviceName: String, platform: String, clientName: String) {
        self.authorized = authorized
        self.deviceName = deviceName
        self.platform = platform
        self.clientName = clientName
    }
}
