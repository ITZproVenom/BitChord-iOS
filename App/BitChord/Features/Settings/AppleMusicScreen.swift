import MusicKit
import SwiftUI

// Apple Music streams stay in Apple's protected system playback pipeline.
// Do not send them to BitChord's URL resolver, downloader or DSP engine.
@MainActor
struct AppleMusicScreen: View {
    @Environment(PlayerController.self) private var bitChordPlayer
    @State private var authorization = MusicAuthorization.currentStatus
    @State private var query = ""
    @State private var songs: [MusicKit.Song] = []
    @State private var busy = false
    @State private var message: String?
    @State private var requestID = UUID()
    private let music = SystemMusicPlayer.shared

    var body: some View {
        List {
            Section {
                if authorization == .authorized {
                    Label("Apple Music connected", systemImage: "checkmark.circle")
                    Button("My library") { Task { await loadLibrary() } }
                    HStack {
                        TextField("Search Apple Music", text: $query)
                            .submitLabel(.search)
                            .onSubmit { Task { await search() } }
                        Button("Search") { Task { await search() } }
                            .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } else {
                    Button("Connect Apple Music") {
                        Task { await authorize() }
                    }
                    if authorization == .denied || authorization == .restricted {
                        Text("Allow music access in iOS Settings to continue.")
                            .foregroundStyle(.secondary)
                    }
                }
                if busy { ProgressView() }
                if let message {
                    Text(message).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Apple's Music app handles playback and audio quality. Enable Lossless Audio in iOS Music settings. BitChord cannot verify the negotiated codec or sample rate.")
            }
            if authorization == .authorized {
                Section("Playback") {
                    HStack {
                        Spacer()
                        Button { Task { await transport { try await music.skipToPreviousEntry() } } } label: {
                            Image(systemName: "backward.fill")
                        }
                        .accessibilityLabel("Previous song")
                        Spacer()
                        Button { Task { await resume() } } label: {
                            Image(systemName: "play.fill")
                        }
                        .accessibilityLabel("Play")
                        Spacer()
                        Button { music.pause() } label: {
                            Image(systemName: "pause.fill")
                        }
                        .accessibilityLabel("Pause")
                        Spacer()
                        Button { Task { await transport { try await music.skipToNextEntry() } } } label: {
                            Image(systemName: "forward.fill")
                        }
                        .accessibilityLabel("Next song")
                        Spacer()
                    }
                    .buttonStyle(.borderless)
                    Text("Apple Music uses its own playback queue. BitChord's native player, equalizer, downloads and Discord track reporting are separate.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Songs") {
                    ForEach(songs, id: \.id) { song in
                        Button { Task { await play(song) } } label: {
                            HStack {
                                if let artwork = song.artwork {
                                    MusicKit.ArtworkImage(artwork, width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                }
                                VStack(alignment: .leading) {
                                    Text(song.title)
                                    Text(song.artistName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "play.circle")
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("Apple Music")
        .task {
            authorization = MusicAuthorization.currentStatus
        }
    }

    private func authorize() async {
        authorization = await MusicAuthorization.request()
        if authorization == .authorized {
            await loadLibrary()
        }
    }

    private func loadLibrary() async {
        guard authorization == .authorized else { return }
        let id = UUID()
        requestID = id
        busy = true
        message = nil
        defer { if requestID == id { busy = false } }
        do {
            var request = MusicLibraryRequest<MusicKit.Song>()
            request.limit = 100
            let response = try await request.response()
            guard requestID == id else { return }
            songs = Array(response.items)
            if songs.isEmpty { message = "Your music library is empty." }
        } catch {
            guard requestID == id else { return }
            message = error.localizedDescription
        }
    }

    private func search() async {
        guard authorization == .authorized else { return }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        let id = UUID()
        requestID = id
        busy = true
        message = nil
        defer { if requestID == id { busy = false } }
        do {
            var request = MusicCatalogSearchRequest(term: term, types: [MusicKit.Song.self])
            request.limit = 50
            let response = try await request.response()
            guard requestID == id else { return }
            songs = Array(response.songs)
            if songs.isEmpty { message = "No matching songs." }
        } catch {
            guard requestID == id else { return }
            message = "Apple Music search: " + error.localizedDescription
        }
    }

    private func play(_ song: MusicKit.Song) async {
        guard authorization == .authorized else { return }
        await transport {
            bitChordPlayer.pause()
            music.queue = SystemMusicPlayer.Queue(for: songs, startingAt: song)
            try await music.play()
        }
    }

    private func resume() async {
        await transport {
            bitChordPlayer.pause()
            try await music.play()
        }
    }

    private func transport(_ operation: () async throws -> Void) async {
        guard authorization == .authorized else { return }
        do {
            try await operation()
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}
