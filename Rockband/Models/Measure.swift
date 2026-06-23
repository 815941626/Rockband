import Foundation

enum BarlineStyle: String, CaseIterable, Codable, Identifiable {
    case standard
    case double
    case repeatStart
    case repeatEnd
    case final

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: "Standard"
        case .double: "Double"
        case .repeatStart: "Repeat Start"
        case .repeatEnd: "Repeat End"
        case .final: "Final"
        }
    }
}

/// The smallest movable unit in the band chart.
///
/// In this product a measure is not a decorative chord card. It is the atomic
/// Nashville number / rhythm-chart cell that carries both harmonic shorthand
/// and rehearsal actions: repeats, endings, stops, kicks, breaks, holds, cues,
/// and role-specific performance reminders.
struct Measure: Identifiable, Codable, Equatable {
    var id: UUID

    /// Nashville number or chord shorthand shown around the top measure line.
    var notation: String

    /// Optional beat-level shorthand for pushes, holds, anticipations, or hits.
    var beatText: String

    /// Full-band cue such as AG x1, Full, Drop, Stop, Kick, or Vamp.
    var cue: String
    var rehearsalMark: String
    var repeatCount: Int
    var barline: BarlineStyle

    /// True for explicit band break / tacet measures; displayed as BREAK.
    var isBreak: Bool

    /// True when this measure is a fixed chart cell with no musical content yet.
    ///
    /// Empty slots are still real cells in the chart grid. Moving a measure out
    /// of a slot should leave one of these behind instead of compacting the row.
    var isEmptySlot: Bool

    /// Role projections keep drummer/keys/guitar/etc. notes attached to the
    /// same master measure instead of creating copied child charts.
    var roleOverlays: [RoleOverlay]

    init(
        id: UUID = UUID(),
        notation: String,
        beatText: String = "",
        cue: String = "",
        rehearsalMark: String = "",
        repeatCount: Int = 1,
        barline: BarlineStyle = .standard,
        isBreak: Bool = false,
        isEmptySlot: Bool = false,
        roleOverlays: [RoleOverlay] = []
    ) {
        self.id = id
        self.notation = notation.trimmingCharacters(in: .whitespacesAndNewlines)
        self.beatText = beatText.trimmingCharacters(in: .whitespacesAndNewlines)
        self.cue = cue.trimmingCharacters(in: .whitespacesAndNewlines)
        self.rehearsalMark = rehearsalMark.trimmingCharacters(in: .whitespacesAndNewlines)
        self.repeatCount = max(1, repeatCount)
        self.barline = barline
        self.isBreak = isBreak
        self.isEmptySlot = isEmptySlot
        self.roleOverlays = roleOverlays.filter(\.hasContent)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case notation
        case beatText
        case cue
        case rehearsalMark
        case repeatCount
        case barline
        case isBreak
        case isEmptySlot
        case roleOverlays
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        notation = (try container.decodeIfPresent(String.self, forKey: .notation) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        beatText = (try container.decodeIfPresent(String.self, forKey: .beatText) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        cue = (try container.decodeIfPresent(String.self, forKey: .cue) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        rehearsalMark = (try container.decodeIfPresent(String.self, forKey: .rehearsalMark) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        repeatCount = max(1, try container.decodeIfPresent(Int.self, forKey: .repeatCount) ?? 1)
        barline = try container.decodeIfPresent(BarlineStyle.self, forKey: .barline) ?? .standard
        isBreak = try container.decodeIfPresent(Bool.self, forKey: .isBreak) ?? false
        isEmptySlot = try container.decodeIfPresent(Bool.self, forKey: .isEmptySlot) ?? false
        roleOverlays = (try container.decodeIfPresent([RoleOverlay].self, forKey: .roleOverlays) ?? [])
            .filter(\.hasContent)
    }

    var displayNotation: String {
        if isEmptySlot {
            return ""
        }

        if isBreak {
            return "BREAK"
        }
        return notation
    }

    func duplicated() -> Measure {
        var copy = self
        copy.id = UUID()
        copy.roleOverlays = roleOverlays.map { $0.duplicated() }
        return copy
    }

    func overlay(for role: BandRole) -> RoleOverlay? {
        guard role != .fullBand else { return nil }
        return roleOverlays.first { $0.role == role }
    }

    func roleInstruction(for role: BandRole) -> String {
        overlay(for: role)?.instruction ?? ""
    }

    mutating func setRoleInstruction(_ instruction: String, for role: BandRole) {
        guard role != .fullBand else { return }
        let cleanInstruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)

        if let index = roleOverlays.firstIndex(where: { $0.role == role }) {
            roleOverlays[index].instruction = cleanInstruction
            if !roleOverlays[index].hasContent {
                roleOverlays.remove(at: index)
            }
        } else if !cleanInstruction.isEmpty {
            roleOverlays.append(RoleOverlay(role: role, instruction: cleanInstruction))
        }
    }

    func projectedCue(for role: BandRole) -> String {
        guard role != .fullBand, let overlay = overlay(for: role), !overlay.instruction.isEmpty else {
            return cue
        }
        return overlay.instruction
    }

    func isHidden(for role: BandRole) -> Bool {
        overlay(for: role)?.isHidden ?? false
    }

    static func parseMany(from text: String) -> [Measure] {
        let values = text
            .split { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" || $0 == "|" }
            .map { String($0) }

        return values.isEmpty ? [.emptySlot()] : values.map {
            $0 == "_" ? .emptySlot() : Measure(notation: $0)
        }
    }

    static func emptySlot(id: UUID = UUID()) -> Measure {
        Measure(id: id, notation: "", isEmptySlot: true)
    }
}
