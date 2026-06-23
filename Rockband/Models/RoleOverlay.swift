import Foundation

struct RoleOverlay: Identifiable, Codable, Equatable {
    var id: UUID
    var role: BandRole
    var instruction: String
    var emphasis: Int
    var isHidden: Bool
    var localNotes: String

    init(
        id: UUID = UUID(),
        role: BandRole,
        instruction: String = "",
        emphasis: Int = 0,
        isHidden: Bool = false,
        localNotes: String = ""
    ) {
        self.id = id
        self.role = role
        self.instruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        self.emphasis = min(max(emphasis, 0), 3)
        self.isHidden = isHidden
        self.localNotes = localNotes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasContent: Bool {
        isHidden ||
        emphasis > 0 ||
        !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !localNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func duplicated() -> RoleOverlay {
        var copy = self
        copy.id = UUID()
        return copy
    }
}
