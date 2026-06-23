//
//  Section.swift
//  Rockband
//
//  Created by 王子威 on 2026/6/12.
//

import Foundation

/// A rehearsal section such as Intro, Verse, Chorus, Bridge, Tag, or Ending.
///
/// Sections are arrangement blocks. They give the band navigation context:
/// where to start, what repeats, where endings or stops happen, and how groups
/// of measure cells should move together during editing.
struct SongSection: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var rehearsalMark: String
    var notes: String
    var measures: [Measure]

    init(
        id: UUID = UUID(),
        name: String,
        rehearsalMark: String = "",
        notes: String = "",
        measures: [Measure] = []
    ) {
        self.id = id
        self.name = name
        self.rehearsalMark = rehearsalMark
        self.notes = notes
        self.measures = measures
    }

    var chordLine: String {
        get { measures.map { $0.isEmptySlot ? "_" : $0.notation }.joined(separator: " ") }
        set {
            measures = Measure.parseMany(from: newValue)
        }
    }

    var measureCount: Int {
        measures.count
    }

    func duplicated() -> SongSection {
        var copy = self
        copy.id = UUID()
        copy.name = "\(name) Copy"
        copy.measures = measures.map { $0.duplicated() }
        return copy
    }
}
