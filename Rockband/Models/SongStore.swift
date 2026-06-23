import Foundation
import Combine

@MainActor
final class SongStore: ObservableObject {
    @Published private(set) var songs: [Song] = []

    private let fileName = "songs.json"

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent(fileName)
    }

    init() {
        load()
        if songs.isEmpty {
            songs = [.mirrorDemo]
            save()
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Song].self, from: data) else {
            songs = []
            return
        }
        songs = decoded
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let encoded = try? encoder.encode(songs) else { return }
        try? encoded.write(to: fileURL, options: .atomic)
    }

    func addSong(_ song: Song) {
        songs.insert(song, at: 0)
        save()
    }

    func updateSong(_ song: Song) {
        if let index = songs.firstIndex(where: { $0.id == song.id }) {
            songs[index] = song
            save()
        }
    }

    func deleteSong(_ song: Song) {
        songs.removeAll(where: { $0.id == song.id })
        save()
    }

    func deleteSongs(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) {
            songs.remove(at: index)
        }
        save()
    }
}
