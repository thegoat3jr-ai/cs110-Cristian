import Foundation

enum JarvisScreenState: Equatable {
    case none
    case ready
    case permissionNeeded
    case capturing

    var label: String {
        switch self {
        case .none: return "No screenshot yet"
        case .ready: return "Screenshot ready"
        case .permissionNeeded: return "Permission needed"
        case .capturing: return "Capturing…"
        }
    }
}

enum JarvisModelState: Equatable {
    case offline
    case loading
    case ready

    var label: String {
        switch self {
        case .offline: return "Offline"
        case .loading: return "Loading…"
        case .ready: return "Ready"
        }
    }
}

enum JarvisPermissionState: Equatable {
    case granted
    case denied
    case revoked

    static func resolve(granted: Bool, previouslyGranted: Bool) -> JarvisPermissionState {
        if granted { return .granted }
        return previouslyGranted ? .revoked : .denied
    }
}

enum JarvisVoiceState: Equatable {
    case off
    case ready
    case listening

    var label: String {
        switch self {
        case .off: return "Off"
        case .ready: return "Ready"
        case .listening: return "Listening"
        }
    }
}
