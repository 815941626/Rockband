import SwiftUI

struct SongRowView: View {
    let song: Song

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(song.title.isEmpty ? "未命名歌曲" : song.title)
                .font(.headline)

            HStack(spacing: 10) {
                Label(song.key, systemImage: "music.quarternote.3")
                Label("\(song.tempo) BPM", systemImage: "metronome")
                Label(song.timeSignature, systemImage: "timer")
                Label("\(song.sections.count) 段", systemImage: "rectangle.stack")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SongRowView(song: .mirrorDemo)
        .padding()
}
