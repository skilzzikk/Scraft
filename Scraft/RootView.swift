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
        }
        .tint(.black)
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor.white
            appearance.shadowColor = UIColor(white: 0.85, alpha: 1)
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
            UITabBar.appearance().unselectedItemTintColor = UIColor(white: 0.45, alpha: 1)
        }
    }
}
