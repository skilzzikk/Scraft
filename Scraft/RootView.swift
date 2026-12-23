import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            ScheduleView()
                .tabItem {
                    Image(systemName: "calendar")
                    Text("Расписание")
                }
                .tag(0)

            HomeworkView()
                .tabItem {
                    Image(systemName: "checklist")
                    Text("Домашнее задание")
                }
                .tag(1)

            SettingsView()
                .tabItem {
                    Image(systemName: "gearshape")
                    Text("Настройки")
                }
                .tag(2)
        }
        .tint(.scraftInk)
        .onAppear { applyTabAppearance() }
        .onChange(of: store.appearance) { _ in applyTabAppearance() }
    }

    private func applyTabAppearance() {
        let isDark: Bool
        switch store.appearance {
        case .dark: isDark = true
        case .light: isDark = false
        case .system: isDark = UITraitCollection.current.userInterfaceStyle == .dark
        }
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = isDark ? .black : .white
        appearance.shadowColor = isDark ? UIColor(white: 0.28, alpha: 1) : UIColor(white: 0.85, alpha: 1)
        let normal = isDark ? UIColor(white: 0.7, alpha: 1) : UIColor(white: 0.45, alpha: 1)
        let selected = isDark ? UIColor.white : UIColor.black
        appearance.stackedLayoutAppearance.normal.iconColor = normal
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: normal]
        appearance.stackedLayoutAppearance.selected.iconColor = selected
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: selected]
        appearance.inlineLayoutAppearance = appearance.stackedLayoutAppearance
        appearance.compactInlineLayoutAppearance = appearance.stackedLayoutAppearance
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        UITabBar.appearance().unselectedItemTintColor = normal
        UITabBar.appearance().tintColor = selected
    }
}
