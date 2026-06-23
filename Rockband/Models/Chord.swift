//
//  Chord.swift
//  Rockband
//
//  Created by 王子威 on 2026/6/12.
//

import Foundation

struct Chord: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parseMany(from text: String) -> [Chord] {
        text
            .split { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" }
            .map { Chord(name: String($0)) }
    }
}
