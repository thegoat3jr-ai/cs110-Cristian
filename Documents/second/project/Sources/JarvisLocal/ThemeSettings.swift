import SwiftUI

enum JarvisThemeCatalog {
    static let accentNames = ["Cyan", "Blue", "Purple", "Green", "Orange", "Pink"]
    static let backgroundNames = ["Aurora", "Midnight", "Sunset", "Plain", "Picture"]

    static func color(for name: String) -> Color {
        switch name {
        case "Blue": return .blue
        case "Purple": return .purple
        case "Green": return .green
        case "Orange": return .orange
        case "Pink": return .pink
        default: return .cyan
        }
    }
}
