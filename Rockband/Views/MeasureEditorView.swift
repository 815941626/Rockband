import SwiftUI

struct MeasureEditorView: View {
    let onSave: (Measure) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Measure

    init(measure: Measure, onSave: @escaping (Measure) -> Void) {
        self.onSave = onSave
        _draft = State(initialValue: measure)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("小节内容") {
                    TextField("Nashville number，例如 6m / 4 / 1 / 5", text: $draft.notation)
                        .textInputAutocapitalization(.never)

                    TextField("拍内动作，例如 push / hold / kick / 1 . . 5", text: $draft.beatText)
                        .textInputAutocapitalization(.never)

                    TextField("排练提示，例如 AG x1 / Full / Stop / Kick / Vamp", text: $draft.cue)

                    TextField("小节内排练标记", text: $draft.rehearsalMark)
                }

                Section("专业标记") {
                    Stepper("重复次数 x\(draft.repeatCount)", value: $draft.repeatCount, in: 1...16)

                    Picker("小节线", selection: $draft.barline) {
                        ForEach(BarlineStyle.allCases) { style in
                            Text(style.label).tag(style)
                        }
                    }

                    Toggle("Break / Tacet", isOn: $draft.isBreak)
                }

                SwiftUI.Section {
                    ForEach(BandRole.editablePartRoles) { role in
                        TextField(role.label, text: roleInstructionBinding(for: role), axis: .vertical)
                            .textInputAutocapitalization(.never)
                            .lineLimit(1...3)
                    }
                } header: {
                    Text("角色分谱提示")
                } footer: {
                    Text("这些提示不会复制出另一份谱；它们挂在同一个小节上，切换身份时作为对应分谱显示。")
                }
            }
            .navigationTitle("编辑小节")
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
                }
            }
        }
    }

    private func normalize() {
        draft.notation = draft.notation.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.beatText = draft.beatText.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.cue = draft.cue.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.rehearsalMark = draft.rehearsalMark.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.repeatCount = max(1, draft.repeatCount)
        draft.roleOverlays = draft.roleOverlays.filter(\.hasContent)
    }

    private func roleInstructionBinding(for role: BandRole) -> Binding<String> {
        Binding(
            get: { draft.roleInstruction(for: role) },
            set: { draft.setRoleInstruction($0, for: role) }
        )
    }
}

#Preview {
    MeasureEditorView(measure: Measure(notation: "6m", cue: "AG x1")) { _ in }
}
