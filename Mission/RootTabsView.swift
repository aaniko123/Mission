import SwiftUI

struct RootTabsView: View {
    var body: some View {
        TabView {
            PlanDayView()
                .tabItem { Label("Plan", systemImage: "calendar") }

            ProgressViewScreen()
                .tabItem { Label("Progress", systemImage: "clock") }

            BrainstormView()
                .tabItem { Label("Brainstorm", systemImage: "square.and.pencil") }

            ProjectsView()
                .tabItem { Label("Projects", systemImage: "folder") }

            StreaksView()
                .tabItem { Label("Streaks", systemImage: "flame") }
        }
    }
}