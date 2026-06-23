import SwiftUI

struct SongEditorView: View {
    let title: String
    let onSave: (Song) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Song

    init(title: String, song: Song, onSave: @escaping (Song) -> Void) {
        self.title = title
        self.onSave = onSave
        _draft = State(initialValue: song)
    }

    var body: some View {
        NavigationStack {
            Form {
                SwiftUI.Section("歌曲信息") {
                    TextField("歌名", text: $draft.title)
                    TextField("Key", text: $draft.key)
                        .textInputAutocapitalization(.characters)
                    Stepper("Tempo: \(draft.tempo) BPM", value: $draft.tempo, in: 40...240)
                    TextField("Time Signature", text: $draft.timeSignature)
                        .textInputAutocapitalization(.never)
                    TextField("Groove / Style", text: $draft.groove)
                    TextField("备注", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...6)
                }

                SwiftUI.Section {
                    Picker("默认视图", selection: $draft.defaultRole) {
                        ForEach(draft.availableRoles) { role in
                            Text(role.label).tag(role)
                        }
                    }

                    ForEach(BandRole.editablePartRoles) { role in
                        Toggle(role.label, isOn: roleEnabledBinding(for: role))
                    }
                } header: {
                    Text("分谱身份")
                } footer: {
                    Text("总谱始终存在。这里控制这首歌后续可以投影出的角色分谱。")
                }

                SwiftUI.Section("段落") {
                    ForEach($draft.sections) { $section in
                        SectionEditorRow(section: $section)
                    }
                    .onDelete { offsets in
                        draft.sections.remove(atOffsets: offsets)
                    }

                    Button {
                        draft.sections.append(SongSection(name: "New Section", measures: Measure.parseMany(from: "6m 4 1 5")))
                    } label: {
                        Label("添加段落", systemImage: "plus")
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        normalizeDraft()
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func normalizeDraft() {
        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.key = draft.key.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.timeSignature = draft.timeSignature.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.groove = draft.groove.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        normalizeRoles()

        if draft.sections.isEmpty {
            draft.sections.append(SongSection(name: "Intro", measures: Measure.parseMany(from: "6m 4 1 5")))
        }
    }

    private func roleEnabledBinding(for role: BandRole) -> Binding<Bool> {
        Binding(
            get: { draft.availableRoles.contains(role) },
            set: { isEnabled in
                if isEnabled {
                    if !draft.availableRoles.contains(role) {
                        draft.availableRoles.append(role)
                    }
                } else {
                    draft.availableRoles.removeAll { $0 == role }
                    if draft.defaultRole == role {
                        draft.defaultRole = .fullBand
                    }
                }
                normalizeRoles()
            }
        )
    }

    private func normalizeRoles() {
        if !draft.availableRoles.contains(.fullBand) {
            draft.availableRoles.insert(.fullBand, at: 0)
        }

        draft.availableRoles = BandRole.allCases.filter { draft.availableRoles.contains($0) }

        if !draft.availableRoles.contains(draft.defaultRole) {
            draft.defaultRole = .fullBand
        }
    }
}

private struct SectionEditorRow: View {
    @Binding var section: SongSection

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("段落名", text: $section.name)
            TextField("排练标记，例如 A / B / C", text: $section.rehearsalMark)

            TextField("数字和弦，用空格分隔，例如 6m 4 1 5", text: chordLineBinding, axis: .vertical)
                .textInputAutocapitalization(.never)
                .lineLimit(2...5)

            Text("\(section.measures.count) 个小节")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private var chordLineBinding: Binding<String> {
        Binding(
            get: { section.chordLine },
            set: { section.chordLine = $0 }
        )
    }
}

#Preview {
    SongEditorView(title: "编辑歌曲", song: .mirrorDemo) { _ in }
}
