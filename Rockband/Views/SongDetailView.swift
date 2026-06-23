import SwiftUI
import UniformTypeIdentifiers

private enum ChartGrid {
    static let measuresPerRow = 6
}

struct SongDetailView: View {
    @ObservedObject var store: SongStore
    @State private var song: Song
    @State private var isEditingSong = false
    @State private var isEditingChart = false
    @State private var selectedMeasureIDs = Set<UUID>()
    @State private var pickedUpMeasureIDs = Set<UUID>()
    @State private var measureClipboard: [Measure] = []
    @State private var editingMeasureContext: MeasureEditContext?
    @State private var editingSectionContext: SectionEditContext?
    @State private var selectedRole: BandRole
    @State private var undoStack: [Song] = []
    @State private var redoStack: [Song] = []
    @State private var pendingOverflowMove: PendingOverflowMeasureMove?
    @State private var isShowingOverflowMoveDialog = false

    private static let historyLimit = 80

    init(song: Song, store: SongStore, startsInChartEditMode: Bool = false) {
        self.store = store
        _song = State(initialValue: song)
        _isEditingChart = State(initialValue: startsInChartEditMode)
        _selectedRole = State(initialValue: song.defaultRole)
    }

    var body: some View {
        ScrollView {
            if isEditingChart {
                editorContent
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
            } else {
                PerformanceChartPageView(song: song, selectedRole: selectedRole)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 20)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(song.title.isEmpty ? "未命名歌曲" : song.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                HStack(spacing: 8) {
                    Button {
                        undoLastEdit()
                    } label: {
                        Label("撤回", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(undoStack.isEmpty)
                    .keyboardShortcut("z", modifiers: .command)

                    Button {
                        redoLastEdit()
                    } label: {
                        Label("重做", systemImage: "arrow.uturn.forward")
                    }
                    .disabled(redoStack.isEmpty)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                }
            }

            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 8) {
                    roleMenu

                    Button("歌曲信息") {
                        isEditingSong = true
                    }

                    Button(isEditingChart ? "完成" : "编辑谱面") {
                        withAnimation(.snappy) {
                            isEditingChart.toggle()
                            if !isEditingChart {
                                selectedMeasureIDs.removeAll()
                                pickedUpMeasureIDs.removeAll()
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $isEditingSong) {
            SongEditorView(title: "编辑歌曲", song: song) { updatedSong in
                let previousSong = song
                var savedSong = updatedSong
                savedSong.recordOperation(kind: .metadataUpdate, summary: "Update song metadata")
                commitSongChange(from: previousSong, to: savedSong)
                selectedMeasureIDs.removeAll()
                pickedUpMeasureIDs.removeAll()
            }
        }
        .sheet(item: $editingMeasureContext) { context in
            MeasureEditorView(measure: context.measure) { updatedMeasure in
                updateMeasure(updatedMeasure, in: context.sectionID)
            }
        }
        .sheet(item: $editingSectionContext) { context in
            SectionEditorView(section: context.section) { updatedSection in
                updateSection(updatedSection)
            }
        }
        .confirmationDialog(
            "这一组会跨行",
            isPresented: $isShowingOverflowMoveDialog,
            titleVisibility: .visible
        ) {
            Button("整组另起一行") {
                commitPendingOverflowMove(placement: .nextRow)
            }

            Button("顺延跨行") {
                commitPendingOverflowMove(placement: .flowFromTarget)
            }

            Button("取消", role: .cancel) {
                pendingOverflowMove = nil
            }
        } message: {
            if let pendingOverflowMove {
                Text("目标行只剩 \(pendingOverflowMove.remainingSlots) 格，当前选择 \(pendingOverflowMove.measureCount) 小节。乐队排练谱通常让完整句组另起一行，避免读谱时断句；需要保持当前位置时可选择顺延。")
            }
        }
    }

    private var roleMenu: some View {
        Menu {
            Picker("身份", selection: $selectedRole) {
                ForEach(song.availableRoles) { role in
                    Label(role.label, systemImage: role.systemImage)
                        .tag(role)
                }
            }
        } label: {
            Label(selectedRole.label, systemImage: selectedRole.systemImage)
        }
    }

    private var editorContent: some View {
        VStack(alignment: .center, spacing: 12) {
            selectionBar

            PerformanceChartPageView(
                song: song,
                selectedRole: selectedRole,
                editConfiguration: chartEditConfiguration
            )

            editorFooter
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(song.title.isEmpty ? "未命名歌曲" : song.title)
                    .font(.system(size: 34, weight: .bold, design: .default))

                Spacer()

                if isEditingChart {
                    Text("编辑模式")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.blue.opacity(0.1), in: Capsule())
                }
            }

            HStack(spacing: 8) {
                ChartInfoPill(title: "Key", value: song.key)
                ChartInfoPill(title: "Tempo", value: "\(song.tempo)")
                ChartInfoPill(title: "Meter", value: song.timeSignature)
                ChartInfoPill(title: "Style", value: song.groove)
            }

            if !song.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(song.notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var selectionBar: some View {
        if isEditingChart {
            HStack(spacing: 10) {
                Text(selectionSummary)
                    .font(.headline)

                Spacer()

                if pickedUpMeasureIDs.isEmpty {
                    Button {
                        pickUpSelectedMeasures()
                    } label: {
                        Label("拿起移动", systemImage: "hand.raised")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(selectedMeasureIDs.isEmpty)

                    Button {
                        copySelectedMeasuresToClipboard()
                    } label: {
                        Label("复制组", systemImage: "square.on.square")
                    }
                    .buttonStyle(.bordered)
                    .disabled(selectedMeasureIDs.isEmpty)

                    Button {
                        duplicateSelectedMeasures()
                    } label: {
                        Label("原位复制", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .disabled(selectedMeasureIDs.isEmpty)

                    Button {
                        pasteClipboardAfterSelection()
                    } label: {
                        Label("粘贴到后", systemImage: "arrow.down.doc")
                    }
                    .buttonStyle(.bordered)
                    .disabled(selectedMeasureIDs.isEmpty || measureClipboard.isEmpty)

                    Button(role: .destructive) {
                        deleteSelectedMeasures()
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .disabled(selectedMeasureIDs.isEmpty)

                    Button("清除") {
                        selectedMeasureIDs.removeAll()
                    }
                    .disabled(selectedMeasureIDs.isEmpty)
                } else {
                    Button {
                        pickedUpMeasureIDs.removeAll()
                    } label: {
                        Label("取消移动", systemImage: "xmark.circle")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .font(.subheadline)
            .padding(12)
            .frame(maxWidth: 1080)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var selectionSummary: String {
        if !pickedUpMeasureIDs.isEmpty {
            return "已拿起 \(pickedUpMeasureIDs.count) 小节：点目标格插入/拼接"
        }

        guard !selectedMeasureIDs.isEmpty else {
            return "纸谱编辑：点小节选择，双击编辑，长按打开结构操作"
        }

        let ordered = selectedMeasureLocations()
        guard let first = ordered.first else {
            return "已选择 \(selectedMeasureIDs.count) 小节"
        }

        if ordered.count == 1 {
            return "\(first.sectionName) / M\(first.measureIndex + 1)"
        }

        let sameSection = ordered.allSatisfy { $0.sectionID == first.sectionID }
        if sameSection, let last = ordered.last {
            return "\(first.sectionName) / M\(first.measureIndex + 1)-M\(last.measureIndex + 1)（\(ordered.count) 小节）"
        }

        return "跨段选择 \(ordered.count) 小节"
    }

    private var editorFooter: some View {
        HStack(spacing: 12) {
            Button {
                addSection()
            } label: {
                Label("添加段落", systemImage: "plus.rectangle.on.rectangle")
            }
            .buttonStyle(.bordered)

            if let lastSection = song.sections.last {
                Button {
                    addMeasure(to: lastSection.id)
                } label: {
                    Label("末尾加小节", systemImage: "plus.square")
                }
                .buttonStyle(.bordered)

                Button {
                    pasteClipboard(to: lastSection.id)
                } label: {
                    Label("粘贴到末尾", systemImage: "arrow.down.doc")
                }
                .buttonStyle(.bordered)
                .disabled(measureClipboard.isEmpty)
            }

            Spacer()
        }
        .font(.subheadline)
        .frame(maxWidth: 1080)
    }

    private var chartEditConfiguration: ChartEditConfiguration {
        ChartEditConfiguration(
            selectedMeasureIDs: selectedMeasureIDs,
            pickedUpMeasureIDs: pickedUpMeasureIDs,
            measureOrder: song.sections.flatMap(\.measures),
            hasClipboard: !measureClipboard.isEmpty,
            onSelectMeasure: { selectMeasure($0) },
            onEditMeasure: { measure, sectionID in
                editingMeasureContext = MeasureEditContext(sectionID: sectionID, measure: measure)
            },
            onDuplicateMeasure: { measure, sectionID in
                duplicateMeasure(measure, in: sectionID)
            },
            onDeleteMeasure: { measure, sectionID in
                deleteMeasure(measure, in: sectionID)
            },
            onMoveMeasure: { measure, sectionID, direction in
                moveMeasure(measure, in: sectionID, direction: direction)
            },
            onInsertAfterMeasure: { measure, sectionID in
                insertMeasure(after: measure, in: sectionID)
            },
            onPasteAfterMeasure: { measure, sectionID in
                pasteClipboard(after: measure, in: sectionID)
            },
            onDropMeasure: { payload, target in
                moveDraggedMeasure(payload, to: target)
            },
            onPlacePickedUpMeasures: { target in
                placePickedUpMeasures(at: target)
            }
        )
    }

    private func mutateSong(
        kind: ScoreOperationKind = .metadataUpdate,
        summary: String = "Local edit",
        _ operation: (inout Song) -> Void
    ) {
        let previousSong = song
        var draft = song
        operation(&draft)

        guard draft != previousSong else { return }

        draft.recordOperation(kind: kind, summary: summary)
        commitSongChange(from: previousSong, to: draft)
    }

    private func commitSongChange(from previousSong: Song, to updatedSong: Song) {
        guard updatedSong != previousSong else {
            reconcileTransientState()
            return
        }

        undoStack.append(previousSong)
        if undoStack.count > Self.historyLimit {
            undoStack.removeFirst(undoStack.count - Self.historyLimit)
        }

        redoStack.removeAll()
        song = updatedSong
        reconcileTransientState()
        store.updateSong(updatedSong)
    }

    private func undoLastEdit() {
        guard let previousSong = undoStack.popLast() else { return }

        redoStack.append(song)
        if redoStack.count > Self.historyLimit {
            redoStack.removeFirst(redoStack.count - Self.historyLimit)
        }

        song = previousSong
        reconcileTransientState()
        store.updateSong(previousSong)
    }

    private func redoLastEdit() {
        guard let nextSong = redoStack.popLast() else { return }

        undoStack.append(song)
        if undoStack.count > Self.historyLimit {
            undoStack.removeFirst(undoStack.count - Self.historyLimit)
        }

        song = nextSong
        reconcileTransientState()
        store.updateSong(nextSong)
    }

    private func reconcileTransientState() {
        let liveMeasureIDs = Set(song.sections.flatMap(\.measures).map(\.id))
        selectedMeasureIDs.formIntersection(liveMeasureIDs)
        pickedUpMeasureIDs.formIntersection(liveMeasureIDs)

        if !song.availableRoles.contains(selectedRole) {
            selectedRole = song.defaultRole
        }
    }

    private func selectMeasure(_ measure: Measure) {
        guard pickedUpMeasureIDs.isEmpty else { return }

        if selectedMeasureIDs.contains(measure.id) {
            return
        } else {
            selectedMeasureIDs = [measure.id]
        }
    }

    private func selectedMeasureLocations() -> [SelectedMeasureLocation] {
        song.sections.flatMap { section in
            section.measures.enumerated().compactMap { measureIndex, measure in
                guard selectedMeasureIDs.contains(measure.id) else { return nil }
                return SelectedMeasureLocation(
                    sectionID: section.id,
                    sectionName: section.name.isEmpty ? "未命名段落" : section.name,
                    measureIndex: measureIndex
                )
            }
        }
    }

    private func pickUpSelectedMeasures() {
        guard !selectedMeasureIDs.isEmpty else { return }
        pickedUpMeasureIDs = selectedMeasureIDs
    }

    private func placePickedUpMeasures(at target: ChartMeasureDropTarget) {
        let movingIDs = pickedUpMeasureIDs
        guard !movingIDs.isEmpty else { return }

        requestMeasureGroupMove(
            movingIDs,
            anchorMeasureID: nil,
            to: target,
            summary: "Place picked-up measure group",
            clearsPickedUpAfterMove: true
        )
    }

    private func addSection() {
        mutateSong(kind: .sectionAdd, summary: "Add section") { draft in
            let sectionNumber = draft.sections.count + 1
            draft.sections.append(
                SongSection(
                    name: "Section \(sectionNumber)",
                    rehearsalMark: "\(sectionNumber)",
                    measures: Measure.parseMany(from: "6m 4 1 5")
                )
            )
        }
    }

    private func duplicateSection(at index: Int) {
        mutateSong(kind: .sectionDuplicate, summary: "Duplicate section") { draft in
            guard draft.sections.indices.contains(index) else { return }
            draft.sections.insert(draft.sections[index].duplicated(), at: index + 1)
        }
    }

    private func moveSection(from index: Int, by offset: Int) {
        mutateSong(kind: .sectionMove, summary: "Move section") { draft in
            let destination = index + offset
            guard draft.sections.indices.contains(index), draft.sections.indices.contains(destination) else { return }
            draft.sections.swapAt(index, destination)
        }
    }

    private func addMeasure(to sectionID: UUID) {
        mutateSong(kind: .measureAdd, summary: "Add measure") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }) else { return }
            draft.sections[sectionIndex].measures.append(Measure(notation: "1"))
        }
    }

    private func insertMeasure(after measure: Measure, in sectionID: UUID) {
        mutateSong(kind: .measureAdd, summary: "Insert measure after selected measure") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }),
                  let measureIndex = draft.sections[sectionIndex].measures.firstIndex(where: { $0.id == measure.id }) else { return }
            let inserted = Measure(notation: "1")
            draft.sections[sectionIndex].measures.insert(inserted, at: measureIndex + 1)
            selectedMeasureIDs = [inserted.id]
        }
    }

    private func updateMeasure(_ measure: Measure, in sectionID: UUID) {
        mutateSong(kind: .measureUpdate, summary: "Update measure") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }),
                  let measureIndex = draft.sections[sectionIndex].measures.firstIndex(where: { $0.id == measure.id }) else { return }
            var updatedMeasure = measure
            if !updatedMeasure.notation.isEmpty ||
                !updatedMeasure.beatText.isEmpty ||
                !updatedMeasure.cue.isEmpty ||
                !updatedMeasure.rehearsalMark.isEmpty ||
                updatedMeasure.isBreak ||
                updatedMeasure.repeatCount > 1 ||
                updatedMeasure.barline != .standard ||
                !updatedMeasure.roleOverlays.isEmpty {
                updatedMeasure.isEmptySlot = false
            }
            draft.sections[sectionIndex].measures[measureIndex] = updatedMeasure
        }
    }

    private func updateSection(_ section: SongSection) {
        mutateSong(kind: .sectionUpdate, summary: "Update section") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == section.id }) else { return }
            draft.sections[sectionIndex] = section
        }
    }

    private func duplicateMeasure(_ measure: Measure, in sectionID: UUID) {
        mutateSong(kind: .measureDuplicate, summary: "Duplicate measure") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }),
                  let measureIndex = draft.sections[sectionIndex].measures.firstIndex(where: { $0.id == measure.id }) else { return }
            let copy = measure.duplicated()
            draft.sections[sectionIndex].measures.insert(copy, at: measureIndex + 1)
            selectedMeasureIDs = [copy.id]
            pickedUpMeasureIDs.removeAll()
        }
    }

    private func deleteMeasure(_ measure: Measure, in sectionID: UUID) {
        mutateSong(kind: .measureDelete, summary: "Delete measure") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }) else { return }
            guard let measureIndex = draft.sections[sectionIndex].measures.firstIndex(where: { $0.id == measure.id }) else { return }
            draft.sections[sectionIndex].measures[measureIndex] = .emptySlot()
            selectedMeasureIDs.remove(measure.id)
            pickedUpMeasureIDs.remove(measure.id)
        }
    }

    private func moveMeasure(_ measure: Measure, in sectionID: UUID, direction: MeasureMoveDirection) {
        mutateSong(kind: .measureMove, summary: "Move measure") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }),
                  let measureIndex = draft.sections[sectionIndex].measures.firstIndex(where: { $0.id == measure.id }) else { return }

            switch direction {
            case .left:
                guard measureIndex > 0 else { return }
                draft.sections[sectionIndex].measures.swapAt(measureIndex, measureIndex - 1)
            case .right:
                guard measureIndex < draft.sections[sectionIndex].measures.count - 1 else { return }
                draft.sections[sectionIndex].measures.swapAt(measureIndex, measureIndex + 1)
            case .previousSection:
                guard sectionIndex > 0 else { return }
                let moved = draft.sections[sectionIndex].measures[measureIndex]
                draft.sections[sectionIndex].measures[measureIndex] = .emptySlot()
                draft.sections[sectionIndex - 1].measures.append(moved)
            case .nextSection:
                guard sectionIndex < draft.sections.count - 1 else { return }
                let moved = draft.sections[sectionIndex].measures[measureIndex]
                draft.sections[sectionIndex].measures[measureIndex] = .emptySlot()
                draft.sections[sectionIndex + 1].measures.insert(moved, at: 0)
            }
        }
    }

    private func moveDraggedMeasure(_ payload: ChartMeasureDragPayload, to target: ChartMeasureDropTarget) {
        requestMeasureGroupMove(
            payload.measureIDs,
            anchorMeasureID: payload.measureID,
            to: target,
            summary: "Drag measure group into chart cell",
            clearsPickedUpAfterMove: false
        )
    }

    private func requestMeasureGroupMove(
        _ movingIDs: Set<UUID>,
        anchorMeasureID: UUID?,
        to target: ChartMeasureDropTarget,
        summary: String,
        clearsPickedUpAfterMove: Bool
    ) {
        guard let plan = measureMovePlan(movingIDs, anchorMeasureID: anchorMeasureID, target: target) else { return }

        if plan.shouldAskForOverflowChoice {
            pendingOverflowMove = PendingOverflowMeasureMove(
                movingIDs: movingIDs,
                anchorMeasureID: anchorMeasureID,
                target: target,
                summary: summary,
                flowStartIndex: plan.targetStartIndex,
                nextRowStartIndex: plan.nextRowStartIndex,
                measureCount: plan.measureCount,
                remainingSlots: plan.remainingSlots,
                clearsPickedUpAfterMove: clearsPickedUpAfterMove
            )
            isShowingOverflowMoveDialog = true
            return
        }

        moveMeasureGroup(
            movingIDs,
            anchorMeasureID: anchorMeasureID,
            to: target,
            targetStartIndex: plan.targetStartIndex,
            summary: summary
        )

        if clearsPickedUpAfterMove {
            pickedUpMeasureIDs.removeAll()
        }
    }

    private func commitPendingOverflowMove(placement: OverflowMovePlacement) {
        guard let pendingOverflowMove else { return }
        let targetStartIndex: Int

        switch placement {
        case .flowFromTarget:
            targetStartIndex = pendingOverflowMove.flowStartIndex
        case .nextRow:
            targetStartIndex = pendingOverflowMove.nextRowStartIndex
        }

        moveMeasureGroup(
            pendingOverflowMove.movingIDs,
            anchorMeasureID: pendingOverflowMove.anchorMeasureID,
            to: pendingOverflowMove.target,
            targetStartIndex: targetStartIndex,
            summary: pendingOverflowMove.summary
        )

        if pendingOverflowMove.clearsPickedUpAfterMove {
            pickedUpMeasureIDs.removeAll()
        }

        self.pendingOverflowMove = nil
    }

    private func measureMovePlan(
        _ movingIDs: Set<UUID>,
        anchorMeasureID: UUID?,
        target: ChartMeasureDropTarget
    ) -> MeasureMovePlan? {
        let movingMeasures = song.sections.flatMap(\.measures).filter {
            movingIDs.contains($0.id) && !$0.isEmptySlot
        }
        guard !movingMeasures.isEmpty else { return nil }

        let anchorOffset = anchorMeasureID.flatMap { anchorID in
            movingMeasures.firstIndex { $0.id == anchorID }
        } ?? 0
        let targetStartIndex = max(0, target.index - anchorOffset)
        let remainingSlots = ChartGrid.measuresPerRow - (targetStartIndex % ChartGrid.measuresPerRow)
        let nextRowStartIndex = ((targetStartIndex / ChartGrid.measuresPerRow) + 1) * ChartGrid.measuresPerRow

        return MeasureMovePlan(
            targetStartIndex: targetStartIndex,
            nextRowStartIndex: nextRowStartIndex,
            measureCount: movingMeasures.count,
            remainingSlots: remainingSlots
        )
    }

    private func moveMeasureGroup(
        _ movingIDs: Set<UUID>,
        anchorMeasureID: UUID?,
        to target: ChartMeasureDropTarget,
        targetStartIndex: Int? = nil,
        summary: String
    ) {
        guard !movingIDs.isEmpty else { return }

        mutateSong(kind: .measureMove, summary: summary) { draft in
            guard let destinationSectionIndex = draft.sections.firstIndex(where: { $0.id == target.sectionID }) else { return }

            var movedMeasures: [Measure] = []
            var sourceSlots: [(sectionIndex: Int, measureIndex: Int)] = []
            for sectionIndex in draft.sections.indices {
                for measureIndex in draft.sections[sectionIndex].measures.indices {
                    let measure = draft.sections[sectionIndex].measures[measureIndex]
                    if movingIDs.contains(measure.id), !measure.isEmptySlot {
                        var movedMeasure = measure
                        movedMeasure.isEmptySlot = false
                        movedMeasures.append(movedMeasure)
                        sourceSlots.append((sectionIndex, measureIndex))
                    }
                }
            }

            guard !movedMeasures.isEmpty else { return }

            let anchorOffset = anchorMeasureID.flatMap { anchorID in
                movedMeasures.firstIndex { $0.id == anchorID }
            } ?? 0

            for sourceSlot in sourceSlots {
                draft.sections[sourceSlot.sectionIndex].measures[sourceSlot.measureIndex] = .emptySlot()
            }

            let resolvedTargetStartIndex = targetStartIndex ?? max(0, target.index - anchorOffset)
            let insertionIndex = max(0, min(resolvedTargetStartIndex, draft.sections[destinationSectionIndex].measures.count))
            let targetRange = insertionIndex..<min(insertionIndex + movedMeasures.count, draft.sections[destinationSectionIndex].measures.count)
            let targetHasOccupiedCell = targetRange.contains {
                !draft.sections[destinationSectionIndex].measures[$0].isEmptySlot
            }

            if targetHasOccupiedCell, movedMeasures.count == 1 {
                if draft.sections[destinationSectionIndex].measures.indices.contains(insertionIndex) {
                    draft.sections[destinationSectionIndex].measures[insertionIndex] = movedMeasures[0]
                } else {
                    draft.sections[destinationSectionIndex].measures.append(movedMeasures[0])
                }
            } else if targetHasOccupiedCell {
                draft.sections[destinationSectionIndex].measures.insert(contentsOf: movedMeasures, at: insertionIndex)
            } else {
                while draft.sections[destinationSectionIndex].measures.count < insertionIndex {
                    draft.sections[destinationSectionIndex].measures.append(.emptySlot())
                }

                while draft.sections[destinationSectionIndex].measures.count < insertionIndex + movedMeasures.count {
                    draft.sections[destinationSectionIndex].measures.append(.emptySlot())
                }

                for (offset, measure) in movedMeasures.enumerated() {
                    draft.sections[destinationSectionIndex].measures[insertionIndex + offset] = measure
                }
            }

            selectedMeasureIDs = Set(movedMeasures.map(\.id))
        }
    }

    private func duplicateSelectedMeasures() {
        guard !selectedMeasureIDs.isEmpty else { return }

        mutateSong(kind: .measureGroupDuplicate, summary: "Duplicate selected measures") { draft in
            var newSelection = Set<UUID>()

            for sectionIndex in draft.sections.indices {
                let selectedIndexes = draft.sections[sectionIndex].measures.indices.filter {
                    selectedMeasureIDs.contains(draft.sections[sectionIndex].measures[$0].id)
                }

                var insertOffset = 0
                for index in selectedIndexes {
                    let sourceIndex = index + insertOffset
                    let copy = draft.sections[sectionIndex].measures[sourceIndex].duplicated()
                    draft.sections[sectionIndex].measures.insert(copy, at: sourceIndex + 1)
                    newSelection.insert(copy.id)
                    insertOffset += 1
                }
            }

            selectedMeasureIDs = newSelection
            pickedUpMeasureIDs.removeAll()
        }
    }

    private func copySelectedMeasuresToClipboard() {
        measureClipboard = orderedSelectedMeasures().map { $0.duplicated() }
    }

    private func pasteClipboard(to sectionID: UUID) {
        guard !measureClipboard.isEmpty else { return }

        mutateSong(kind: .measureGroupPaste, summary: "Paste measure group") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }) else { return }
            let copies = measureClipboard.map { $0.duplicated() }
            draft.sections[sectionIndex].measures.append(contentsOf: copies)
            selectedMeasureIDs = Set(copies.map(\.id))
            pickedUpMeasureIDs.removeAll()
        }
    }

    private func pasteClipboard(after measure: Measure, in sectionID: UUID) {
        guard !measureClipboard.isEmpty else { return }

        mutateSong(kind: .measureGroupPaste, summary: "Paste measure group after selected measure") { draft in
            guard let sectionIndex = draft.sections.firstIndex(where: { $0.id == sectionID }),
                  let measureIndex = draft.sections[sectionIndex].measures.firstIndex(where: { $0.id == measure.id }) else { return }
            let copies = measureClipboard.map { $0.duplicated() }
            draft.sections[sectionIndex].measures.insert(contentsOf: copies, at: measureIndex + 1)
            selectedMeasureIDs = Set(copies.map(\.id))
            pickedUpMeasureIDs.removeAll()
        }
    }

    private func pasteClipboardAfterSelection() {
        guard let target = selectedMeasureLocations().last,
              let section = song.sections.first(where: { $0.id == target.sectionID }),
              section.measures.indices.contains(target.measureIndex) else { return }

        let measure = section.measures[target.measureIndex]
        pasteClipboard(after: measure, in: target.sectionID)
    }

    private func orderedSelectedMeasures() -> [Measure] {
        song.sections.flatMap { section in
            section.measures.filter { selectedMeasureIDs.contains($0.id) }
        }
    }

    private func deleteSelectedMeasures() {
        guard !selectedMeasureIDs.isEmpty else { return }

        mutateSong(kind: .measureDelete, summary: "Delete selected measures") { draft in
            for sectionIndex in draft.sections.indices {
                for measureIndex in draft.sections[sectionIndex].measures.indices {
                    if selectedMeasureIDs.contains(draft.sections[sectionIndex].measures[measureIndex].id) {
                        draft.sections[sectionIndex].measures[measureIndex] = .emptySlot()
                    }
                }
            }
            selectedMeasureIDs.removeAll()
            pickedUpMeasureIDs.removeAll()
        }
    }
}

private struct MeasureEditContext: Identifiable {
    let sectionID: UUID
    let measure: Measure

    var id: UUID {
        measure.id
    }
}

private struct SectionEditContext: Identifiable {
    let section: SongSection

    var id: UUID {
        section.id
    }
}

private struct SelectedMeasureLocation {
    let sectionID: UUID
    let sectionName: String
    let measureIndex: Int
}

private struct MeasureMovePlan {
    let targetStartIndex: Int
    let nextRowStartIndex: Int
    let measureCount: Int
    let remainingSlots: Int

    var shouldAskForOverflowChoice: Bool {
        measureCount > remainingSlots
    }
}

private struct PendingOverflowMeasureMove {
    let movingIDs: Set<UUID>
    let anchorMeasureID: UUID?
    let target: ChartMeasureDropTarget
    let summary: String
    let flowStartIndex: Int
    let nextRowStartIndex: Int
    let measureCount: Int
    let remainingSlots: Int
    let clearsPickedUpAfterMove: Bool
}

private enum OverflowMovePlacement {
    case flowFromTarget
    case nextRow
}

private struct ChartMeasureDragPayload: Equatable {
    let measureID: UUID
    let sectionID: UUID
    let measureIDs: Set<UUID>

    var encoded: String {
        let group = measureIDs
            .map(\.uuidString)
            .sorted()
            .joined(separator: ",")
        return "rockband-measure-group|\(sectionID.uuidString)|\(measureID.uuidString)|\(group)"
    }

    init(measureID: UUID, sectionID: UUID, measureIDs: Set<UUID>) {
        self.measureID = measureID
        self.sectionID = sectionID
        self.measureIDs = measureIDs.isEmpty ? [measureID] : measureIDs
    }

    init?(encoded: String) {
        let parts = encoded.split(separator: "|").map(String.init)

        if parts.count == 4,
           parts[0] == "rockband-measure-group",
           let sectionID = UUID(uuidString: parts[1]),
           let measureID = UUID(uuidString: parts[2]) {
            let measureIDs = Set(
                parts[3]
                    .split(separator: ",")
                    .compactMap { UUID(uuidString: String($0)) }
            )

            self.sectionID = sectionID
            self.measureID = measureID
            self.measureIDs = measureIDs.isEmpty ? [measureID] : measureIDs
            return
        }

        guard parts.count == 3,
              parts[0] == "rockband-measure",
              let sectionID = UUID(uuidString: parts[1]),
              let measureID = UUID(uuidString: parts[2]) else { return nil }

        self.sectionID = sectionID
        self.measureID = measureID
        self.measureIDs = [measureID]
    }
}

private enum ChartMeasureDropTarget {
    case slot(sectionID: UUID, index: Int)

    var sectionID: UUID {
        switch self {
        case .slot(let sectionID, _):
            sectionID
        }
    }

    var index: Int {
        switch self {
        case .slot(_, let index):
            index
        }
    }
}

enum MeasureMoveDirection {
    case left
    case right
    case previousSection
    case nextSection
}

private struct ChartEditConfiguration {
    let selectedMeasureIDs: Set<UUID>
    let pickedUpMeasureIDs: Set<UUID>
    let measureOrder: [Measure]
    let hasClipboard: Bool
    let onSelectMeasure: (Measure) -> Void
    let onEditMeasure: (Measure, UUID) -> Void
    let onDuplicateMeasure: (Measure, UUID) -> Void
    let onDeleteMeasure: (Measure, UUID) -> Void
    let onMoveMeasure: (Measure, UUID, MeasureMoveDirection) -> Void
    let onInsertAfterMeasure: (Measure, UUID) -> Void
    let onPasteAfterMeasure: (Measure, UUID) -> Void
    let onDropMeasure: (ChartMeasureDragPayload, ChartMeasureDropTarget) -> Void
    let onPlacePickedUpMeasures: (ChartMeasureDropTarget) -> Void

    var isPlacingPickedUpMeasures: Bool {
        !pickedUpMeasureIDs.isEmpty
    }
}

private struct PerformanceChartPageView: View {
    let song: Song
    let selectedRole: BandRole
    var editConfiguration: ChartEditConfiguration? = nil
    private static let measuresPerRow = ChartGrid.measuresPerRow

    private var rows: [[ChartMeasurePlacement]] {
        var result: [[ChartMeasurePlacement]] = []

        for section in song.sections {
            let sectionPlacements = section.measures.enumerated().map { measureIndex, measure in
                ChartMeasurePlacement(
                    id: measure.id,
                    measure: measure,
                    sectionID: section.id,
                    slotIndex: measureIndex,
                    measureNumber: measureIndex + 1,
                    sectionMark: measureIndex == 0 ? section.rehearsalMark : "",
                    sectionName: measureIndex == 0 ? section.name : "",
                    sectionNotes: measureIndex == 0 ? section.notes : ""
                )
            }

            if sectionPlacements.isEmpty {
                result.append([
                    .spacer(
                        sectionID: section.id,
                        slotIndex: 0,
                        sectionMark: section.rehearsalMark,
                        sectionName: section.name,
                        sectionNotes: section.notes
                    )
                ])
            } else {
                result.append(contentsOf: sectionPlacements.chunked(into: Self.measuresPerRow))
            }
        }

        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            chartHeader

            VStack(spacing: 16) {
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    ChartStaffRowView(
                        rowNumber: rowIndex + 1,
                        placements: row,
                        selectedRole: selectedRole,
                        measuresPerRow: Self.measuresPerRow,
                        editConfiguration: editConfiguration
                    )
                }
            }
            .padding(.top, 26)
        }
        .padding(.horizontal, 54)
        .padding(.top, 18)
        .padding(.bottom, 34)
        .frame(maxWidth: 1080, alignment: .center)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 3))
        .overlay {
            RoundedRectangle(cornerRadius: 3)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 2)
    }

    private var chartHeader: some View {
        ZStack(alignment: .top) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    MetaLine(title: "Key", value: song.key)
                    MetaLine(title: "Tempo", value: "\(song.tempo)")
                    MetaLine(title: "Style", value: song.groove)
                    MetaLine(title: "Meter", value: song.timeSignature)
                }
                .frame(width: 150, alignment: .leading)

                Spacer()

                if selectedRole != .fullBand {
                    HStack(spacing: 5) {
                        Image(systemName: selectedRole.systemImage)
                        Text(selectedRole.label)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.black.opacity(0.72))
                    .frame(width: 150, alignment: .trailing)
                }
            }

            VStack(spacing: 4) {
                Text(song.title.isEmpty ? "untitled" : song.title)
                    .font(.system(size: 34, weight: .bold, design: .serif))
                    .foregroundStyle(.black)

                Rectangle()
                    .fill(.black.opacity(0.75))
                    .frame(width: 360, height: 1)
            }
            .padding(.top, 10)
        }
        .frame(height: 92)
    }
}

private struct MetaLine: View {
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text("\(title):")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.black.opacity(0.7))

            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(.black)
                .lineLimit(1)
        }
    }
}

private struct ChartMeasurePlacement: Identifiable {
    let id: UUID
    let measure: Measure?
    let sectionID: UUID?
    let slotIndex: Int?
    let measureNumber: Int
    let sectionMark: String
    let sectionName: String
    let sectionNotes: String
    let dropTarget: ChartMeasureDropTarget?

    static func spacer(
        sectionID: UUID?,
        slotIndex: Int?,
        sectionMark: String = "",
        sectionName: String = "",
        sectionNotes: String = ""
    ) -> ChartMeasurePlacement {
        ChartMeasurePlacement(
            id: UUID(),
            measure: nil,
            sectionID: sectionID,
            slotIndex: slotIndex,
            measureNumber: slotIndex.map { $0 + 1 } ?? 0,
            sectionMark: sectionMark,
            sectionName: sectionName,
            sectionNotes: sectionNotes,
            dropTarget: sectionID.flatMap { sectionID in
                slotIndex.map { .slot(sectionID: sectionID, index: $0) }
            }
        )
    }

    init(
        id: UUID = UUID(),
        measure: Measure?,
        sectionID: UUID?,
        slotIndex: Int?,
        measureNumber: Int,
        sectionMark: String,
        sectionName: String,
        sectionNotes: String,
        dropTarget: ChartMeasureDropTarget? = nil
    ) {
        self.id = id
        self.measure = measure
        self.sectionID = sectionID
        self.slotIndex = slotIndex
        self.measureNumber = measureNumber
        self.sectionMark = sectionMark
        self.sectionName = sectionName
        self.sectionNotes = sectionNotes
        if let dropTarget {
            self.dropTarget = dropTarget
        } else if let sectionID, let slotIndex {
            self.dropTarget = .slot(sectionID: sectionID, index: slotIndex)
        } else {
            self.dropTarget = nil
        }
    }
}

private struct ChartStaffRowView: View {
    let rowNumber: Int
    let placements: [ChartMeasurePlacement]
    let selectedRole: BandRole
    let measuresPerRow: Int
    let editConfiguration: ChartEditConfiguration?
    private let rowHeight = ChartRowMetrics.rowHeight

    private var paddedPlacements: [ChartMeasurePlacement] {
        let sectionID = placements.compactMap(\.sectionID).first
        let nextSlotIndex = (placements.compactMap(\.slotIndex).max() ?? -1) + 1
        return placements + (0..<max(0, measuresPerRow - placements.count)).map { offset in
            ChartMeasurePlacement.spacer(sectionID: sectionID, slotIndex: nextSlotIndex + offset)
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text("\(rowNumber)")
                .font(.caption2)
                .foregroundStyle(.black.opacity(0.42))
                .frame(width: 22, height: rowHeight, alignment: .bottomTrailing)
                .padding(.trailing, 10)
                .padding(.bottom, 8)

            ZStack {
                StaffGridShape(columns: measuresPerRow)
                    .stroke(Color.black.opacity(0.72), lineWidth: 1.35)

                HStack(spacing: 0) {
                    ForEach(paddedPlacements) { placement in
                        ChartPaperMeasureCell(
                            placement: placement,
                            selectedRole: selectedRole,
                            editConfiguration: editConfiguration
                        )
                    }
                }
                .frame(height: rowHeight)
            }
            .frame(height: rowHeight)
        }
    }
}

private enum ChartRowMetrics {
    static let rowHeight: CGFloat = 132
    static let topLine: CGFloat = 58
    static let bottomInset: CGFloat = 16
    static let verticalOverrun: CGFloat = 12
    static let horizontalOverrun: CGFloat = 4
    static var bottomLine: CGFloat { rowHeight - bottomInset }
    static var barlineTop: CGFloat { topLine - verticalOverrun }
    static var barlineHeight: CGFloat { bottomLine - topLine + verticalOverrun * 2 }
}

private struct StaffGridShape: Shape {
    let columns: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let top = rect.minY + ChartRowMetrics.topLine
        let bottom = rect.maxY - ChartRowMetrics.bottomInset
        let cellWidth = rect.width / CGFloat(max(columns, 1))

        path.move(to: CGPoint(x: rect.minX - ChartRowMetrics.horizontalOverrun, y: top))
        path.addLine(to: CGPoint(x: rect.maxX + ChartRowMetrics.horizontalOverrun, y: top))
        path.move(to: CGPoint(x: rect.minX - ChartRowMetrics.horizontalOverrun, y: bottom))
        path.addLine(to: CGPoint(x: rect.maxX + ChartRowMetrics.horizontalOverrun, y: bottom))

        for column in 0...columns {
            let x = rect.minX + CGFloat(column) * cellWidth
            path.move(to: CGPoint(x: x, y: top - ChartRowMetrics.verticalOverrun))
            path.addLine(to: CGPoint(x: x, y: bottom + ChartRowMetrics.verticalOverrun))
        }

        return path
    }
}

private struct ChartPaperMeasureCell: View {
    let placement: ChartMeasurePlacement
    let selectedRole: BandRole
    let editConfiguration: ChartEditConfiguration?

    private var isSelected: Bool {
        guard let measure = placement.measure else { return false }
        return editConfiguration?.selectedMeasureIDs.contains(measure.id) ?? false
    }

    private var isPickedUpSource: Bool {
        guard let measure = placement.measure else { return false }
        return editConfiguration?.pickedUpMeasureIDs.contains(measure.id) ?? false
    }

    private var canPlacePickedUpMeasuresHere: Bool {
        guard let editConfiguration,
              editConfiguration.isPlacingPickedUpMeasures,
              placement.dropTarget != nil else { return false }

        if let measure = placement.measure {
            return !editConfiguration.pickedUpMeasureIDs.contains(measure.id)
        }

        return true
    }

    private var isEmptySlotPlacement: Bool {
        placement.measure?.isEmptySlot == true || placement.measure == nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let measure = placement.measure, !measure.isEmptySlot, measure.isBreak {
                Rectangle()
                    .fill(Color.red.opacity(0.08))
                    .padding(.top, ChartRowMetrics.topLine)
                    .padding(.bottom, ChartRowMetrics.bottomInset)
            }

            if let measure = placement.measure {
                if measure.isEmptySlot {
                    emptyDropHint
                } else {
                    measureContent(measure)
                }
            } else {
                emptyDropHint
            }

            sectionHeader
            barline
        }
        .background(selectionBackground)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 2)
                    .stroke(Color.accentColor.opacity(0.95), lineWidth: 2)
                    .padding(.top, ChartRowMetrics.topLine - 3)
                    .padding(.bottom, ChartRowMetrics.bottomInset - 3)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, ChartRowMetrics.topLine + 4)
                    .padding(.trailing, 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if canPlacePickedUpMeasuresHere, let target = placement.dropTarget {
                editConfiguration?.onPlacePickedUpMeasures(target)
                return
            }

            guard let measure = placement.measure else { return }
            editConfiguration?.onSelectMeasure(measure)
        }
        .onTapGesture(count: 2) {
            guard editConfiguration?.isPlacingPickedUpMeasures != true else { return }
            guard let measure = placement.measure, let sectionID = placement.sectionID else { return }
            editConfiguration?.onEditMeasure(measure, sectionID)
        }
        .contextMenu(menuItems: editContextMenu)
        .onDrag {
            dragProvider()
        } preview: {
            dragPreview
        }
        .onDrop(
            of: [UTType.plainText],
            delegate: ChartMeasureDropDelegate(
                target: placement.dropTarget,
                editConfiguration: editConfiguration
            )
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var selectionBackground: some View {
        if editConfiguration != nil {
            RoundedRectangle(cornerRadius: 5)
                .fill(cellFillColor)
                .overlay {
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(
                            cellStrokeColor,
                            style: StrokeStyle(lineWidth: isSelected || isPickedUpSource ? 2 : 1, dash: cellStrokeDash)
                        )
                }
                .padding(.top, ChartRowMetrics.topLine - 3)
                .padding(.bottom, ChartRowMetrics.bottomInset - 3)
        } else if isSelected {
            Color.accentColor.opacity(0.07)
                .padding(.top, ChartRowMetrics.topLine)
                .padding(.bottom, ChartRowMetrics.bottomInset)
        }
    }

    private var cellFillColor: Color {
        if isPickedUpSource {
            return Color.orange.opacity(0.14)
        }

        if isSelected {
            return Color.accentColor.opacity(0.08)
        }

        if canPlacePickedUpMeasuresHere {
            return Color.accentColor.opacity(0.05)
        }

        return Color(.systemBackground).opacity(0.001)
    }

    private var cellStrokeColor: Color {
        if isPickedUpSource {
            return Color.orange.opacity(0.95)
        }

        if isSelected {
            return Color.accentColor.opacity(0.95)
        }

        if canPlacePickedUpMeasuresHere {
            return Color.accentColor.opacity(0.55)
        }

        return Color.black.opacity(0.16)
    }

    private var cellStrokeDash: [CGFloat] {
        if canPlacePickedUpMeasuresHere || isEmptySlotPlacement {
            return [5, 5]
        }

        return []
    }

    @ViewBuilder
    private var sectionHeader: some View {
        if !placement.sectionMark.isEmpty || !placement.sectionName.isEmpty {
            HStack(spacing: 6) {
                if !placement.sectionMark.isEmpty {
                    Text(placement.sectionMark)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.07), in: RoundedRectangle(cornerRadius: 3))
                }

                if !placement.sectionName.isEmpty {
                    Text(placement.sectionName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.black.opacity(0.8))
                        .lineLimit(1)
                }
            }
            .padding(.leading, 8)
            .padding(.top, 6)
        }
    }

    @ViewBuilder
    private var emptyDropHint: some View {
        if editConfiguration != nil, placement.dropTarget != nil {
            Image(systemName: editConfiguration?.isPlacingPickedUpMeasures == true ? "arrow.down.square.fill" : "arrow.down.to.line.compact")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor.opacity(editConfiguration?.isPlacingPickedUpMeasures == true ? 0.85 : 0.55))
                .padding(.top, ChartRowMetrics.topLine + 30)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    @ViewBuilder
    private func editContextMenu() -> some View {
        if let editConfiguration,
           let measure = placement.measure,
           let sectionID = placement.sectionID {
            Button {
                editConfiguration.onEditMeasure(measure, sectionID)
            } label: {
                Label("编辑小节", systemImage: "pencil")
            }

            Button {
                editConfiguration.onInsertAfterMeasure(measure, sectionID)
            } label: {
                Label("在后面插入小节", systemImage: "plus.square")
            }

            Button {
                editConfiguration.onDuplicateMeasure(measure, sectionID)
            } label: {
                Label("复制小节", systemImage: "doc.on.doc")
            }

            Button {
                editConfiguration.onPasteAfterMeasure(measure, sectionID)
            } label: {
                Label("粘贴到此后", systemImage: "arrow.down.doc")
            }
            .disabled(!editConfiguration.hasClipboard)

            Divider()

            Button {
                editConfiguration.onMoveMeasure(measure, sectionID, .left)
            } label: {
                Label("左移", systemImage: "arrow.left")
            }

            Button {
                editConfiguration.onMoveMeasure(measure, sectionID, .right)
            } label: {
                Label("右移", systemImage: "arrow.right")
            }

            Button {
                editConfiguration.onMoveMeasure(measure, sectionID, .previousSection)
            } label: {
                Label("移到上一段", systemImage: "arrow.up")
            }

            Button {
                editConfiguration.onMoveMeasure(measure, sectionID, .nextSection)
            } label: {
                Label("移到下一段", systemImage: "arrow.down")
            }

            Divider()

            Button(role: .destructive) {
                editConfiguration.onDeleteMeasure(measure, sectionID)
            } label: {
                Label("删除小节", systemImage: "trash")
            }
        }
    }

    private func measureContent(_ measure: Measure) -> some View {
        let cue = measure.projectedCue(for: selectedRole)
        let isHidden = measure.isHidden(for: selectedRole)

        return ZStack(alignment: .topLeading) {
            HStack(alignment: .top) {
                Text("\(placement.measureNumber)")
                    .font(.caption2)
                    .foregroundStyle(.black.opacity(0.28))

                Spacer()

                if measure.repeatCount > 1 {
                    Text("x\(measure.repeatCount)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.black.opacity(0.06), in: Capsule())
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, ChartRowMetrics.topLine + 4)

            Text(measure.displayNotation)
                .font(.system(size: measure.isBreak ? 24 : 22, weight: .bold, design: .default))
                .foregroundStyle(isHidden ? Color.black.opacity(0.3) : Color.black)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .padding(.leading, 8)
                .padding(.trailing, 8)
                .padding(.top, measure.isBreak ? ChartRowMetrics.topLine + 17 : ChartRowMetrics.topLine - 31)

            if editConfiguration != nil {
                Image(systemName: isPickedUpSource ? "hand.raised.fill" : "line.3.horizontal")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isPickedUpSource ? Color.orange.opacity(0.85) : Color.black.opacity(0.4))
                    .padding(.trailing, 7)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }

            if !cue.isEmpty {
                Text(cue)
                    .font(.caption2)
                    .foregroundStyle(selectedRole == .fullBand ? Color.black.opacity(0.55) : Color.blue.opacity(0.82))
                    .lineLimit(1)
                    .padding(.leading, 8)
                    .padding(.trailing, 8)
                    .padding(.top, ChartRowMetrics.topLine + 30)
            }
        }
        .opacity(isHidden ? 0.45 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var barline: some View {
        if let measure = placement.measure {
            switch measure.barline {
            case .standard:
                EmptyView()
            case .double:
                HStack(spacing: 2) {
                    Rectangle().fill(.black.opacity(0.7)).frame(width: 1)
                    Rectangle().fill(.black.opacity(0.7)).frame(width: 1)
                }
                .padding(.leading, 2)
                .frame(height: ChartRowMetrics.barlineHeight)
                .padding(.top, ChartRowMetrics.barlineTop)
                .frame(maxHeight: .infinity, alignment: .top)
            case .repeatStart:
                HStack(spacing: 3) {
                    Rectangle().fill(.black).frame(width: 3)
                    VStack(spacing: 8) {
                        Circle().frame(width: 4, height: 4)
                        Circle().frame(width: 4, height: 4)
                    }
                    .foregroundStyle(.black)
                }
                .padding(.leading, 3)
                .frame(height: ChartRowMetrics.barlineHeight)
                .padding(.top, ChartRowMetrics.barlineTop)
                .frame(maxHeight: .infinity, alignment: .top)
            case .repeatEnd:
                HStack(spacing: 3) {
                    VStack(spacing: 8) {
                        Circle().frame(width: 4, height: 4)
                        Circle().frame(width: 4, height: 4)
                    }
                    .foregroundStyle(.black)
                    Rectangle().fill(.black).frame(width: 3)
                }
                .padding(.leading, 3)
                .frame(height: ChartRowMetrics.barlineHeight)
                .padding(.top, ChartRowMetrics.barlineTop)
                .frame(maxHeight: .infinity, alignment: .top)
            case .final:
                HStack(spacing: 2) {
                    Rectangle().fill(.black.opacity(0.65)).frame(width: 1)
                    Rectangle().fill(.black).frame(width: 4)
                }
                .padding(.leading, 2)
                .frame(height: ChartRowMetrics.barlineHeight)
                .padding(.top, ChartRowMetrics.barlineTop)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func dragProvider() -> NSItemProvider {
        guard editConfiguration != nil,
              let measure = placement.measure,
              !measure.isEmptySlot,
              let sectionID = placement.sectionID else {
            return NSItemProvider()
        }

        return NSItemProvider(
            object: ChartMeasureDragPayload(
                measureID: measure.id,
                sectionID: sectionID,
                measureIDs: draggedMeasureIDs(for: measure)
            ).encoded as NSString
        )
    }

    private func draggedMeasureIDs(for measure: Measure) -> Set<UUID> {
        guard let editConfiguration,
              editConfiguration.selectedMeasureIDs.contains(measure.id),
              !editConfiguration.selectedMeasureIDs.isEmpty else {
            return [measure.id]
        }

        return editConfiguration.selectedMeasureIDs
    }

    private var dragPreview: some View {
        let previewMeasures = dragPreviewMeasures

        return VStack(alignment: .leading, spacing: 6) {
            Text(previewMeasures.count > 1 ? "\(previewMeasures.count) 小节组" : "1 小节")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.accentColor)

            HStack(spacing: 8) {
                ForEach(previewMeasures.prefix(4)) { measure in
                    Text(measure.displayNotation)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.black)
                }

                if previewMeasures.count > 4 {
                    Text("+\(previewMeasures.count - 4)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.white, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor, lineWidth: 2)
        }
    }

    private var dragPreviewMeasures: [Measure] {
        guard let measure = placement.measure else { return [] }
        let movingIDs = draggedMeasureIDs(for: measure)

        return editConfiguration?.orderedMeasures(matching: movingIDs) ?? [measure]
    }
}

private extension ChartEditConfiguration {
    func orderedMeasures(matching ids: Set<UUID>) -> [Measure] {
        measureOrder.filter { ids.contains($0.id) }
    }
}

private struct ChartMeasureDropDelegate: DropDelegate {
    let target: ChartMeasureDropTarget?
    let editConfiguration: ChartEditConfiguration?

    func validateDrop(info: DropInfo) -> Bool {
        editConfiguration != nil && target != nil && info.hasItemsConforming(to: [UTType.plainText])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let target,
              let editConfiguration,
              let provider = info.itemProviders(for: [UTType.plainText]).first else { return false }

        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let encoded = object as? String,
                  let payload = ChartMeasureDragPayload(encoded: encoded) else { return }

            DispatchQueue.main.async {
                editConfiguration.onDropMeasure(payload, target)
            }
        }

        return true
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

private struct ChartInfoPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value.isEmpty ? "-" : value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 7))
    }
}

private struct ChartSectionView: View {
    let section: SongSection
    let isEditing: Bool
    let selectedRole: BandRole
    let selectedMeasureIDs: Set<UUID>
    let onSelectMeasure: (Measure) -> Void
    let onEditMeasure: (Measure) -> Void
    let onDuplicateMeasure: (Measure) -> Void
    let onDeleteMeasure: (Measure) -> Void
    let onMoveMeasure: (Measure, MeasureMoveDirection) -> Void
    let onAddMeasure: () -> Void
    let onPasteMeasures: () -> Void
    let canPasteMeasures: Bool
    let onEditSection: () -> Void
    let onDuplicateSection: () -> Void
    let onMoveSectionUp: () -> Void
    let onMoveSectionDown: () -> Void
    let canMoveSectionUp: Bool
    let canMoveSectionDown: Bool

    private let columns = Array(repeating: GridItem(.flexible(minimum: 76), spacing: 0), count: 6)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
                ForEach(Array(section.measures.enumerated()), id: \.element.id) { index, measure in
                    MeasureCellView(
                        index: index + 1,
                        measure: measure,
                        isEditing: isEditing,
                        selectedRole: selectedRole,
                        isSelected: selectedMeasureIDs.contains(measure.id),
                        onSelect: { onSelectMeasure(measure) },
                        onEdit: { onEditMeasure(measure) },
                        onDuplicate: { onDuplicateMeasure(measure) },
                        onDelete: { onDeleteMeasure(measure) },
                        onMove: { onMoveMeasure(measure, $0) }
                    )
                }
            }
            .background(Color(.systemBackground))
            .overlay {
                Rectangle()
                    .stroke(Color.black.opacity(0.16), lineWidth: 1)
            }

            editActions
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if !section.rehearsalMark.isEmpty {
                        Text(section.rehearsalMark)
                            .font(.headline)
                            .frame(width: 34, height: 30)
                            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    }

                    Text(section.name)
                        .font(.title3.bold())
                }

                Text("\(section.measureCount) measures")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !section.notes.isEmpty {
                    Text(section.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if isEditing {
                Menu {
                    Button {
                        onEditSection()
                    } label: {
                        Label("编辑段落", systemImage: "pencil")
                    }

                    Button {
                        onDuplicateSection()
                    } label: {
                        Label("复制整组", systemImage: "doc.on.doc")
                    }

                    Button {
                        onPasteMeasures()
                    } label: {
                        Label("粘贴小节组到段尾", systemImage: "arrow.down.doc")
                    }
                    .disabled(!canPasteMeasures)

                    Divider()

                    Button {
                        onMoveSectionUp()
                    } label: {
                        Label("上移段落", systemImage: "arrow.up")
                    }
                    .disabled(!canMoveSectionUp)

                    Button {
                        onMoveSectionDown()
                    } label: {
                        Label("下移段落", systemImage: "arrow.down")
                    }
                    .disabled(!canMoveSectionDown)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    @ViewBuilder
    private var editActions: some View {
        if isEditing {
            HStack(spacing: 10) {
                Button {
                    onAddMeasure()
                } label: {
                    Label("添加小节到段尾", systemImage: "plus")
                }
                .buttonStyle(.bordered)

                Button {
                    onPasteMeasures()
                } label: {
                    Label("粘贴小节组", systemImage: "arrow.down.doc")
                }
                .buttonStyle(.bordered)
                .disabled(!canPasteMeasures)

                Spacer()

                Text("点小节选择，长按打开更多操作")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
    }
}

private struct MeasureCellView: View {
    let index: Int
    let measure: Measure
    let isEditing: Bool
    let selectedRole: BandRole
    let isSelected: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void
    let onMove: (MeasureMoveDirection) -> Void

    var body: some View {
        content
            .contextMenu(menuItems: contextMenuItems)
    }

    private var content: some View {
        let cue = measure.projectedCue(for: selectedRole)

        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("M\(index)")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: 4))

                Spacer()

                if measure.repeatCount > 1 {
                    Text("x\(measure.repeatCount)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(.secondary.opacity(0.15), in: Capsule())
                }
            }

            if !measure.rehearsalMark.isEmpty {
                Text(measure.rehearsalMark)
                    .font(.caption.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            }

            Text(measure.displayNotation)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !measure.beatText.isEmpty {
                Text(measure.beatText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if !cue.isEmpty {
                Text(cue)
                    .font(.caption2)
                    .foregroundStyle(selectedRole == .fullBand ? Color.secondary : Color.blue)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: isEditing ? 104 : 82, alignment: .topLeading)
        .background(backgroundStyle)
        .overlay(alignment: .leading) {
            barline
        }
        .overlay {
            Rectangle()
                .stroke(isSelected ? Color.accentColor : Color.black.opacity(0.22), lineWidth: isSelected ? 3 : 1)
        }
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .padding(5)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if isEditing {
                onSelect()
            }
        }
    }

    @ViewBuilder
    private func contextMenuItems() -> some View {
        if isEditing {
            Button {
                onEdit()
            } label: {
                Label("编辑小节", systemImage: "pencil")
            }

            Button {
                onDuplicate()
            } label: {
                Label("复制小节", systemImage: "doc.on.doc")
            }

            Divider()

            Button {
                onMove(.left)
            } label: {
                Label("左移", systemImage: "arrow.left")
            }

            Button {
                onMove(.right)
            } label: {
                Label("右移", systemImage: "arrow.right")
            }

            Button {
                onMove(.previousSection)
            } label: {
                Label("移到上一段", systemImage: "arrow.up")
            }

            Button {
                onMove(.nextSection)
            } label: {
                Label("移到下一段", systemImage: "arrow.down")
            }

            Divider()

                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("删除小节", systemImage: "trash")
                }
        }
    }

    private var backgroundStyle: Color {
        if isSelected {
            return Color.accentColor.opacity(0.08)
        }
        if measure.isBreak {
            return Color.red.opacity(0.08)
        }
        return Color.white
    }

    @ViewBuilder
    private var barline: some View {
        switch measure.barline {
        case .standard:
            Rectangle()
                .fill(.secondary.opacity(0.35))
                .frame(width: 1)
        case .double:
            HStack(spacing: 2) {
                Rectangle().fill(.secondary.opacity(0.6)).frame(width: 1)
                Rectangle().fill(.secondary.opacity(0.6)).frame(width: 1)
            }
            .padding(.leading, 2)
        case .repeatStart:
            HStack(spacing: 3) {
                Rectangle().fill(.primary.opacity(0.75)).frame(width: 3)
                VStack(spacing: 8) {
                    Circle().frame(width: 4, height: 4)
                    Circle().frame(width: 4, height: 4)
                }
            }
            .padding(.leading, 3)
        case .repeatEnd:
            HStack(spacing: 3) {
                VStack(spacing: 8) {
                    Circle().frame(width: 4, height: 4)
                    Circle().frame(width: 4, height: 4)
                }
                Rectangle().fill(.primary.opacity(0.75)).frame(width: 3)
            }
            .padding(.leading, 3)
        case .final:
            HStack(spacing: 2) {
                Rectangle().fill(.secondary.opacity(0.6)).frame(width: 1)
                Rectangle().fill(.primary.opacity(0.85)).frame(width: 4)
            }
            .padding(.leading, 2)
        }
    }
}

#Preview {
    NavigationStack {
        SongDetailView(song: .mirrorDemo, store: SongStore())
    }
}
