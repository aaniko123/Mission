import SwiftUI
import SwiftData
import UIKit
import PhotosUI

struct BrainstormView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\BrainstormEntry.createdAt, order: .reverse)])
    private var notes: [BrainstormEntry]

    @State private var section: NoteSection = .notes
    @State private var text: String = ""
    @State private var reflectMode: ReflectMode? = nil
    @FocusState private var isInputFocused: Bool
    @State private var selectedNote: BrainstormEntry? = nil

    // Plan tasks (used for Reflect prompts)
    @Query(sort: [SortDescriptor(\TaskItem.title, order: .forward)])
    private var tasks: [TaskItem]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Section", selection: $section) {
                        Text("Notes").tag(NoteSection.notes)
                        Text("Reflect").tag(NoteSection.reflect)
                        Text("Build").tag(NoteSection.build)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .onChange(of: section) { _, newValue in
                        if newValue != .reflect {
                            reflectMode = nil
                        }
                    }

                    if section == .reflect {
                        reflectChooser
                    }

                    if section != .reflect || reflectMode != nil {
                        TextEditor(text: $text)
                            .focused($isInputFocused)
                            .frame(minHeight: 140)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
                            .padding(.horizontal)
                    }

                    Button("Save Entry") {
                        isInputFocused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        let item = BrainstormEntry(section: section, text: text)
                        modelContext.insert(item)
                        text = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal)

                    // Saved entries
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(filteredNotes, id: \.id) { n in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(n.createdAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if !n.imageDatas.isEmpty {
                                        Label("\(n.imageDatas.count)", systemImage: "photo")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Text(n.text)
                                    .font(.body)
                                    .lineLimit(8)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.secondary.opacity(0.08)))
                            .onTapGesture {
                                selectedNote = n
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    modelContext.delete(n)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    modelContext.delete(n)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 28)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .simultaneousGesture(
                TapGesture().onEnded {
                    isInputFocused = false
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            )
            .navigationTitle("Brainstorm")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isInputFocused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .sheet(item: $selectedNote) { note in
                NoteEditorView(note: note)
            }
        }
    }
    private var reflectChooser: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reflect")
                .font(.headline)
                .padding(.horizontal)

            HStack(spacing: 12) {
                Button {
                    reflectMode = .plan
                    text = planReflectionTemplate()
                    // Focus editor
                    DispatchQueue.main.async {
                        isInputFocused = true
                        UIApplication.shared.sendAction(#selector(UIResponder.becomeFirstResponder), to: nil, from: nil, for: nil)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Reflect on Plan")
                            .font(.subheadline.weight(.semibold))
                        Text("Pull today’s tasks into a reflection prompt")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))

                Button {
                    reflectMode = .new
                    text = ""
                    DispatchQueue.main.async {
                        isInputFocused = true
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Start New Reflection")
                            .font(.subheadline.weight(.semibold))
                        Text("Blank reflection entry")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
            }
            .padding(.horizontal)

            if reflectMode == .plan {
                // Quick preview of tasks used in the prompt
                VStack(alignment: .leading, spacing: 8) {
                    Text("Today’s tasks")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ForEach(todaysPlanTasks, id: \.id) { t in
                        HStack(spacing: 8) {
                            Image(systemName: t.isComplete ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(t.isComplete ? .green : .secondary)
                            Text(t.title)
                                .font(.subheadline)
                                .lineLimit(2)
                        }
                    }

                    if todaysPlanTasks.isEmpty {
                        Text("No tasks found for today. You can still write a reflection.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal)
            }
        }
        .padding(.top, 4)
    }

    private var todaysPlanTasks: [TaskItem] {
        let d = DateUtils.startOfDay(Date())
        return tasks
            .filter { ($0.plannedDay == nil) || ($0.plannedDay == d) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private func planReflectionTemplate() -> String {
        let d = DateUtils.startOfDay(Date())
        let header = "Reflection — \(d.formatted(date: .abbreviated, time: .omitted))\n\n"

        if todaysPlanTasks.isEmpty {
            return header + "What did you work on today?\n\nWhat went well?\n\nWhat will you change tomorrow?\n"
        }

        let bullets = todaysPlanTasks
            .map { "• \($0.title)" }
            .joined(separator: "\n")

        return header + "Planned tasks:\n\(bullets)\n\nWhat did you complete?\n\nWhat did you miss or change, and why?\n\nWhat will you do next?\n"
    }

    private var filteredNotes: [BrainstormEntry] {
        notes.filter { $0.section == section }
    }
}

enum ReflectMode: String {
    case plan
    case new
}

private struct NoteEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var showDeleteConfirm = false

    // SwiftData bindable model
    @Bindable var note: BrainstormEntry

    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var isLoadingPhotos: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextEditor(text: $note.text)
                        .frame(minHeight: 420)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))

                    photosSection
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(sectionTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("Delete")
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .confirmationDialog(
                "Delete this entry?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    modelContext.delete(note)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var sectionTitle: String {
        switch note.section {
        case .notes: return "Notes"
        case .reflect: return "Reflect"
        case .build: return "Build"
        }
    }

    private var photosSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Photos")
                    .font(.headline)
                Spacer()
                PhotosPicker(
                    selection: $pickedItems,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    Label("Add", systemImage: "plus")
                }
                .disabled(isLoadingPhotos)
            }

            if isLoadingPhotos {
                ProgressView()
            }

            if note.imageDatas.isEmpty {
                Text("No photos attached")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 12) {
                    ForEach(Array(note.imageDatas.enumerated()), id: \.offset) { idx, data in
                        if let ui = UIImage(data: data) {
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: ui)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 110, height: 110)
                                    .clipped()
                                    .cornerRadius(12)

                                Button {
                                    note.imageDatas.remove(at: idx)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(.white)
                                        .shadow(radius: 2)
                                        .padding(6)
                                }
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: pickedItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            isLoadingPhotos = true
            Task {
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await MainActor.run {
                            note.imageDatas.append(data)
                        }
                    }
                }

                await MainActor.run {
                    isLoadingPhotos = false
                    pickedItems = []
                }
            }
        }
    }
}
