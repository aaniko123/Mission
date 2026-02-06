//
//  MissionApp.swift
//  Mission
//
//  Created by Aditya on 1/6/26.
//

import SwiftUI
import SwiftData

@main
struct MissionApp: App {
    var body: some Scene {
        WindowGroup {
            RootTabsView()
        }
        .modelContainer(for: [
            TaskItem.self,
            Project.self,
            TimeBlock.self,
            BrainstormEntry.self,
            Habit.self,
            HabitCompletion.self
        ])
    }
}
