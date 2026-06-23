import Foundation

enum ScoreOperationKind: String, Codable, CaseIterable {
    case metadataUpdate
    case sectionAdd
    case sectionUpdate
    case sectionDuplicate
    case sectionMove
    case measureAdd
    case measureUpdate
    case measureDuplicate
    case measureMove
    case measureDelete
    case measureGroupCopy
    case measureGroupPaste
    case measureGroupDuplicate
    case roleOverlayUpdate
}

struct ScoreOperation: Identifiable, Codable, Equatable {
    var id: UUID
    var actorID: UUID
    var baseRevision: Int
    var resultingRevision: Int
    var kind: ScoreOperationKind
    var summary: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        actorID: UUID = Song.localActorID,
        baseRevision: Int,
        resultingRevision: Int,
        kind: ScoreOperationKind,
        summary: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.actorID = actorID
        self.baseRevision = baseRevision
        self.resultingRevision = resultingRevision
        self.kind = kind
        self.summary = summary
        self.createdAt = createdAt
    }
}
