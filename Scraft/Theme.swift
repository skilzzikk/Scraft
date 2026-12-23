import SwiftUI
import UIKit

extension Color {
    static let scraftBackground = Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor.black : UIColor.white })
    static let scraftSurface = Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor(white: 0.12, alpha: 1) : UIColor(white: 0.96, alpha: 1) })
    static let scraftInk = Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor.white : UIColor.black })
    static let scraftMuted = Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor(white: 0.7, alpha: 1) : UIColor(white: 0.35, alpha: 1) })
    static let scraftLine = Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor(white: 0.28, alpha: 1) : UIColor(white: 0.85, alpha: 1) })
    static let scraftCardAlt = Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor(white: 0.18, alpha: 1) : UIColor(white: 0.94, alpha: 1) })
}

enum AppAppearance: String, CaseIterable, Identifiable, Codable {
    case system = "Системная"
    case light = "Светлая"
    case dark = "Тёмная"
    var id: String { rawValue }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct ScraftCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.scraftSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.scraftLine, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct ScraftSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundColor(.scraftInk)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .regular, design: .default))
                    .foregroundColor(.scraftMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScraftPrimaryButton: View {
    let title: String
    let systemImage: String?
    let action: () -> Void
    init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).fontWeight(.semibold)
            }
            .foregroundColor(Color.scraftBackground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.scraftInk)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

struct ScraftGhostButton: View {
    let title: String
    let systemImage: String?
    let action: () -> Void
    init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).fontWeight(.medium)
            }
            .foregroundColor(.scraftInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.scraftBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 12).stroke(Color.scraftInk, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
