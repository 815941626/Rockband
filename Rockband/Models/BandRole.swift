import Foundation

enum BandRole: String, CaseIterable, Codable, Identifiable {
    case fullBand
    case musicDirector
    case vocal
    case drums
    case bass
    case guitar
    case keys
    case acoustic
    case electric

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fullBand: "总谱"
        case .musicDirector: "MD"
        case .vocal: "主唱"
        case .drums: "鼓手"
        case .bass: "贝斯"
        case .guitar: "吉他"
        case .keys: "键盘"
        case .acoustic: "木吉他"
        case .electric: "电吉他"
        }
    }

    var shortLabel: String {
        switch self {
        case .fullBand: "Full"
        case .musicDirector: "MD"
        case .vocal: "Vox"
        case .drums: "Dr"
        case .bass: "Bs"
        case .guitar: "Gtr"
        case .keys: "Keys"
        case .acoustic: "Ac"
        case .electric: "Elec"
        }
    }

    var systemImage: String {
        switch self {
        case .fullBand: "music.note.list"
        case .musicDirector: "person.wave.2"
        case .vocal: "music.mic"
        case .drums: "circle.grid.cross"
        case .bass: "guitars"
        case .guitar: "guitars"
        case .keys: "pianokeys"
        case .acoustic: "guitars"
        case .electric: "bolt"
        }
    }

    static let defaultChartRoles: [BandRole] = [
        .fullBand,
        .musicDirector,
        .vocal,
        .drums,
        .bass,
        .guitar,
        .keys
    ]

    static let editablePartRoles: [BandRole] = [
        .musicDirector,
        .vocal,
        .drums,
        .bass,
        .guitar,
        .keys,
        .acoustic,
        .electric
    ]
}
