import SwiftUI
import SwiftData

struct ProjectsView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\Project.createdAt, order: .reverse)])
    private var projects: [Project]

    @State private var newProjectName: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    TextField("New project name", text: $newProjectName)
                        .textFieldStyle(.roundedBorder)

                    Button("Add") {
                        let p = Project(name: newProjectName)
                        modelContext.insert(p)
                        newProjectName = ""
                    }
                    .disabled(newProjectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding()

                List {
                    ForEach(projects, id: \.id) { p in
                        NavigationLink {
                            ProjectDetailView(project: p)
                        } label: {
                            ProjectRow(project: p)
                        }
                    }
                    .onDelete { indexSet in
                        for idx in indexSet {
                            modelContext.delete(projects[idx])
                        }
                    }
                }
            }
            .navigationTitle("Projects")
        }
    }
}

struct ProjectRow: View {
    let project: Project
    var body: some View {
        let total = project.tasks.count
        let done = project.tasks.filter { $0.isComplete }.count
        VStack(alignment: .leading, spacing: 4) {
            Text(project.name).font(.headline)
            Text("Progress: \(done)/\(total)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct ProjectDetailView: View {
    @Environment(\.modelContext) private var modelContext

    let project: Project

    @State private var newTaskTitle: String = ""
    @State private var estimate: Int = 30

    var body: some View {
        VStack {
            HStack {
                TextField("New task", text: $newTaskTitle)
                    .textFieldStyle(.roundedBorder)
                Button("Add") {
                    let t = TaskItem(title: newTaskTitle, estimateMinutes: estimate, project: project)
                    modelContext.insert(t)
                    project.tasks.append(t)
                    newTaskTitle = ""
                }
                .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding()

            List {
                Section("Tasks") {
                    ForEach(project.tasks, id: \.id) { t in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(t.title)
                                Text("\(t.estimateMinutes) min")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                t.isComplete.toggle()
                            } label: {
                                Image(systemName: t.isComplete ? "checkmark.circle.fill" : "circle")
                            }
                        }
                    }
                    .onDelete { indexSet in
                        for idx in indexSet {
                            let t = project.tasks[idx]
                            project.tasks.remove(at: idx)
                            modelContext.delete(t)
                        }
                    }
                }
            }
        }
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}