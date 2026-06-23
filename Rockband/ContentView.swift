//
//  ContentView.swift
//  Rockband
//
//  Created by 王子威 on 2026/6/12.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var store = SongStore()
    @State private var isShowingNewSong = false

    var body: some View {
        NavigationStack {
            Group {
                #if DEBUG
                if shouldOpenMirrorEditMode, let mirror = store.songs.first(where: { $0.title == "mirror" }) {
                    SongDetailView(song: mirror, store: store, startsInChartEditMode: true)
                } else if store.songs.isEmpty {
                    ContentUnavailableView("还没有歌曲", systemImage: "music.note.list", description: Text("点右上角添加一首排练谱。"))
                } else {
                    songList
                }
                #else
                if store.songs.isEmpty {
                    ContentUnavailableView("还没有歌曲", systemImage: "music.note.list", description: Text("点右上角添加一首排练谱。"))
                } else {
                    songList
                }
                #endif
            }
            .navigationTitle("Rockband")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingNewSong = true
                    } label: {
                        Label("新增歌曲", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $isShowingNewSong) {
                SongEditorView(title: "新增歌曲", song: Song.empty) { song in
                    store.addSong(song)
                }
            }
        }
    }

    private var songList: some View {
        List {
            ForEach(store.songs) { song in
                NavigationLink {
                    SongDetailView(song: song, store: store)
                } label: {
                    SongRowView(song: song)
                }
            }
            .onDelete(perform: store.deleteSongs)
        }
    }

    #if DEBUG
    private var shouldOpenMirrorEditMode: Bool {
        ProcessInfo.processInfo.arguments.contains("-RockbandOpenMirrorEdit")
    }
    #endif
}

#Preview {
    ContentView()
}
