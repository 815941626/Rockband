import Foundation

/// The canonical master chart for one song.
///
/// Rockband is modeled around Nashville number / band rehearsal charts: the song
/// stores the global performance context first (key, tempo, meter, groove), then
/// arrangement sections and measure units. It is not a staff-notation engraving
/// model; noteheads and classical notation can be added later as projections.
struct Song: Identifiable, Codable, Equatable {
    static let localActorID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var id: UUID
    var title: String
    var key: String
    var tempo: Int
    var timeSignature: String
    var groove: String
    var notes: String
    var sections: [SongSection]
    var availableRoles: [BandRole]
    var defaultRole: BandRole
    var revision: Int
    var operationLog: [ScoreOperation]

    init(
        id: UUID = UUID(),
        title: String,
        key: String = "D",
        tempo: Int = 82,
        timeSignature: String = "4/4",
        groove: String = "Ballad",
        notes: String = "",
        sections: [SongSection] = [],
        availableRoles: [BandRole] = BandRole.defaultChartRoles,
        defaultRole: BandRole = .fullBand,
        revision: Int = 0,
        operationLog: [ScoreOperation] = []
    ) {
        self.id = id
        self.title = title
        self.key = key
        self.tempo = tempo
        self.timeSignature = timeSignature
        self.groove = groove
        self.notes = notes
        self.sections = sections
        self.availableRoles = availableRoles.isEmpty ? BandRole.defaultChartRoles : availableRoles
        self.defaultRole = defaultRole
        self.revision = max(0, revision)
        self.operationLog = operationLog
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case key
        case tempo
        case timeSignature
        case groove
        case notes
        case sections
        case availableRoles
        case defaultRole
        case revision
        case operationLog
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        key = try container.decodeIfPresent(String.self, forKey: .key) ?? "D"
        tempo = try container.decodeIfPresent(Int.self, forKey: .tempo) ?? 82
        timeSignature = try container.decodeIfPresent(String.self, forKey: .timeSignature) ?? "4/4"
        groove = try container.decodeIfPresent(String.self, forKey: .groove) ?? "Band Chart"
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        sections = try container.decodeIfPresent([SongSection].self, forKey: .sections) ?? []

        let decodedRoles = try container.decodeIfPresent([BandRole].self, forKey: .availableRoles) ?? BandRole.defaultChartRoles
        availableRoles = decodedRoles.isEmpty ? BandRole.defaultChartRoles : decodedRoles
        defaultRole = try container.decodeIfPresent(BandRole.self, forKey: .defaultRole) ?? .fullBand
        revision = max(0, try container.decodeIfPresent(Int.self, forKey: .revision) ?? 0)
        operationLog = try container.decodeIfPresent([ScoreOperation].self, forKey: .operationLog) ?? []
    }

    mutating func recordOperation(kind: ScoreOperationKind, summary: String) {
        let baseRevision = revision
        revision += 1
        operationLog.append(
            ScoreOperation(
                baseRevision: baseRevision,
                resultingRevision: revision,
                kind: kind,
                summary: summary
            )
        )

        if operationLog.count > 200 {
            operationLog.removeFirst(operationLog.count - 200)
        }
    }

    static let empty = Song(
        title: "",
        key: "D",
        tempo: 82,
        timeSignature: "4/4",
        groove: "Band Chart",
        notes: "",
        sections: [
            SongSection(name: "Intro", rehearsalMark: "A", measures: Measure.parseMany(from: "6m 4 1 5"))
        ]
    )

    static let mirrorDemo = Song(
        title: "mirror",
        key: "D",
        tempo: 82,
        timeSignature: "4/4",
        groove: "Band Ballad",
        notes: "排练用 Nashville Number 数字谱草稿。每个小节是独立单元，可复制、移动、编辑。",
        sections: [
            SongSection(
                name: "Intro",
                rehearsalMark: "A",
                notes: "AG x1, Full band x2",
                measures: [
                    Measure(
                        notation: "6m",
                        rehearsalMark: "A",
                        roleOverlays: [
                            RoleOverlay(role: .drums, instruction: "Brush groove"),
                            RoleOverlay(role: .keys, instruction: "Warm pad"),
                            RoleOverlay(role: .guitar, instruction: "Clean arpeggio")
                        ]
                    ),
                    Measure(notation: "4"),
                    Measure(notation: "1"),
                    Measure(
                        notation: "5",
                        cue: "AG x1",
                        roleOverlays: [
                            RoleOverlay(role: .drums, instruction: "Light fill"),
                            RoleOverlay(role: .bass, instruction: "Hold into verse")
                        ]
                    )
                ]
            ),
            SongSection(
                name: "Verse",
                rehearsalMark: "B",
                notes: "Keep the pocket, no busy fills.",
                measures: Measure.parseMany(from: "6m 4 1 5 6m 4 1 5")
            ),
            SongSection(
                name: "Chorus",
                rehearsalMark: "C",
                notes: "Open dynamics.",
                measures: [
                    Measure(notation: "6m"),
                    Measure(notation: "4"),
                    Measure(notation: "1"),
                    Measure(
                        notation: "5",
                        repeatCount: 2,
                        barline: .repeatEnd,
                        roleOverlays: [
                            RoleOverlay(role: .drums, instruction: "Fill x2 into bridge"),
                            RoleOverlay(role: .keys, instruction: "Lift octave"),
                            RoleOverlay(role: .guitar, instruction: "Open voicing")
                        ]
                    )
                ]
            ),
            SongSection(
                name: "Bridge",
                rehearsalMark: "B4",
                notes: "Band tacet into hit.",
                measures: [
                    Measure(notation: "4"),
                    Measure(notation: "1"),
                    Measure(
                        notation: "5",
                        cue: "break",
                        isBreak: true,
                        roleOverlays: [
                            RoleOverlay(role: .drums, instruction: "Stop, count hit"),
                            RoleOverlay(role: .bass, instruction: "Tacet"),
                            RoleOverlay(role: .keys, instruction: "Cut pad")
                        ]
                    ),
                    Measure(notation: "6m", barline: .final)
                ]
            )
        ],
        availableRoles: BandRole.defaultChartRoles,
        defaultRole: .fullBand
    )
}
