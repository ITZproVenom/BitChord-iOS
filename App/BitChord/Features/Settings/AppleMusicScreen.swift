import MusicKit
import SwiftUI

/// Subscription audio is played by MusicKit, not the custom stream resolver.
@MainActor
struct AppleMusicScreen: View {
    @Environment(PlayerController.self) private var bitChordPlayer
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var state = ApplicationMusicPlayer.shared.state
    @ObservedObject private var queue = ApplicationMusicPlayer.shared.queue
    @State private var authorization = MusicAuthorization.currentStatus
    @State private var query = ""
    @State private var songs: [MusicKit.Song] = []
    @State private var busy = false
    @State private var error: String?
    @State private var hasLoaded = false
    @State private var visible = false
    private let player = ApplicationMusicPlayer.shared

    var body: some View {
        NavigationStack {
            List {
                if authorization != .authorized {
                    Section {
                        Button("Connect Apple Music") { Task { await authorize() } }
                        Text("Allow media access in iOS Settings if permission was denied.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        Button("Search catalog") { Task { await load(library: false) } }
                            .disabled(busy || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button("Load my library") { Task { await load(library: true) } }
                            .disabled(busy)
                    }
                    if busy { ProgressView() }
                    if hasLoaded && songs.isEmpty && !busy { Text("No songs found.") }
                    ForEach(songs, id: \.id) { song in
                        Button { Task { await start(song) } } label: {
                            HStack(spacing: 12) {
                                if let artwork = song.artwork {
                                    MusicKit.ArtworkImage(artwork, width: 48, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                } else {
                                    Image(systemName: "music.note").frame(width: 48, height: 48)
                                }
                                VStack(alignment: .leading) {
                                    Text(song.title).foregroundStyle(.primary)
                                    Text(song.artistName).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "play.fill")
                            }
                        }.disabled(busy)
                    }
                }
                if let error { Text(error).foregroundStyle(.red).font(.footnote) }
            }
            .navigationTitle("Apple Music")
            .searchable(text: $query, prompt: "Search songs or artists")
            .onSubmit(of: .search) {
                guard authorization == .authorized, !busy else { return }
                Task { await load(library: false) }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                if let entry = queue.currentEntry {
                    VStack(spacing: 12) {
                        Text(entry.title).font(.headline).lineLimit(1)
                        Text(entry.subtitle ?? "Apple Music").font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 32) {
                            Button { Task { await perform { try await player.skipToPreviousEntry() } } } label: {
                                Image(systemName: "backward.fill")
                            }.accessibilityLabel("Previous")
                            Button {
                                if state.playbackStatus == .playing { player.pause() }
                                else { Task { await perform {
                                    guard visible else { return }
                                    bitChordPlayer.pause()
                                    try await player.play()
                                    if !visible { player.stop() }
                                } } }
                            } label: {
                                Image(systemName: state.playbackStatus == .playing ? "pause.fill" : "play.fill")
                            }.accessibilityLabel(state.playbackStatus == .playing ? "Pause" : "Play")
                            Button { Task { await perform { try await player.skipToNextEntry() } } } label: {
                                Image(systemName: "forward.fill")
                            }.accessibilityLabel("Next")
                        }.font(.title2).disabled(busy)
                    }.frame(maxWidth: .infinity).padding().background(.regularMaterial)
                }
            }
        }
        .onAppear {
            visible = true
            authorization = MusicAuthorization.currentStatus
        }
        // Until unified playback is implemented, only this screen owns the MusicKit queue.
        .onDisappear {
            visible = false
            player.stop()
        }
    }

    private func authorize() async {
        authorization = await MusicAuthorization.request()
        error = authorization == .authorized ? nil : "Apple Music access was not granted."
    }

    private func load(library: Bool) async {
        guard !busy, authorization == .authorized else { return }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard library || !term.isEmpty else { return }
        await perform {
            if library {
                var request = MusicLibraryRequest<MusicKit.Song>()
                request.limit = 100
                songs = Array(try await request.response().items)
            } else {
                var request = MusicCatalogSearchRequest(term: term, types: [MusicKit.Song.self])
                request.limit = 25
                songs = Array(try await request.response().songs)
            }
            hasLoaded = true
        }
    }

    private func start(_ song: MusicKit.Song) async {
        await perform {
            let subscription = try await MusicSubscription.current
            guard subscription.canPlayCatalogContent else {
                error = "An active Apple Music subscription is required for catalog playback."
                return
            }
            guard visible else { return }
            bitChordPlayer.pause()
            player.queue = ApplicationMusicPlayer.Queue(for: songs, startingAt: song)
            try await player.play()
            if !visible { player.stop() }
        }
    }

    private func perform(_ operation: () async throws -> Void) async {
        guard !busy, visible else { return }
        busy = true
        error = nil
        defer { busy = false }
        do { try await operation() }
        catch is CancellationError { }
        catch { self.error = "Apple Music request failed: \(error.localizedDescription)" }
    }
}
