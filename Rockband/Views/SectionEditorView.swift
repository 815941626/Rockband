import SwiftUI

struct SectionEditorView: View {
    let onSave: (SongSection) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: SongSection

    init(section: SongSection, onSave: @escaping (SongSection) -> Void) {
        self.onSave = onSave
        _draft = State(initialValue: section)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("段落组") {
                    TextField("段落名，例如 Intro / Verse / Chorus", text: $draft.name)
                    TextField("排练标记，例如 A / B / B4", text: $draft.rehearsalMark)
                    TextField("乐队提示，例如 AG x1 / Full band / Drop", text: $draft.notes, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section("快速重写小节组") {
                    TextField("用空格输入整组小节，例如 6m 4 1 5", text: chordLineBinding, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .lineLimit(2...6)

                    Text("\(draft.measures.count) 小节")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("编辑段落")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        normalize()
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var chordLineBinding: Binding<String> {
        Binding(
            get: { draft.chordLine },
            set: { draft.chordLine = $0 }
        )
    }

    private func normalize() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.rehearsalMark = draft.rehearsalMark.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if draft.measures.isEmpty {
            draft.measures = Measure.parseMany(from: "1")
        }
    }
}

#Preview {
    SectionEditorView(section: Song.mirrorDemo.sections[0]) { _ in }
}
