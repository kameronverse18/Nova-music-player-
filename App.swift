import SwiftUI
import AVFoundation
import MediaPlayer
import PhotosUI
import UniformTypeIdentifiers

struct Song: Codable, Identifiable, Equatable {
    var id = UUID()
    var file: String
    var title: String
    var artist = "Unknown artist"
    var liked = false
}

struct Playlist: Codable, Identifiable {
    var id = UUID()
    var name: String
    var songs: [UUID] = []
}

struct Saved: Codable {
    var songs: [Song] = []
    var playlists: [Playlist] = []
    var background: String? = nil
    var isVideo = false
    var dim = 0.45
}

let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
func fileURL(_ name: String) -> URL { docs.appendingPathComponent(name) }

@MainActor
final class Store: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var data = Saved() { didSet { save() } }
    @Published var current: Song?
    @Published var playing = false
    @Published var shuffle = false
    var queue: [UUID] = []
    var player: AVAudioPlayer?

    override init() {
        super.init()
        if let raw = try? Data(contentsOf: fileURL("nova.json")),
           let old = try? JSONDecoder().decode(Saved.self, from: raw) { data = old }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.resume() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.step(1) }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.step(-1) }; return .success }
    }

    func save() {
        if let raw = try? JSONEncoder().encode(data) { try? raw.write(to: fileURL("nova.json"), options: .atomic) }
    }

    func add(_ urls: [URL]) {
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let name = UUID().uuidString + "." + url.pathExtension
            guard (try? FileManager.default.copyItem(at: url, to: fileURL(name))) != nil else { continue }
            let song = Song(file: name, title: url.deletingPathExtension().lastPathComponent)
            data.songs.append(song)
            Task { await readInfo(song.id, name) }
        }
    }

    func readInfo(_ id: UUID, _ name: String) async {
        let asset = AVURLAsset(url: fileURL(name))
        guard let items = try? await asset.load(.commonMetadata) else { return }
        for item in items {
            guard let i = data.songs.firstIndex(where: { $0.id == id }) else { return }
            if item.commonKey == .commonKeyTitle, let v = try? await item.load(.stringValue) { data.songs[i].title = v }
            else if item.commonKey == .commonKeyArtist, let v = try? await item.load(.stringValue) { data.songs[i].artist = v }
            else if item.commonKey == .commonKeyArtwork, let v = try? await item.load(.dataValue) {
                try? v.write(to: fileURL(id.uuidString + ".art"))
                objectWillChange.send()
            }
        }
    }

    func play(_ song: Song, from list: [Song]) {
        queue = list.map { $0.id }
        start(song)
    }

    func start(_ song: Song) {
        guard let p = try? AVAudioPlayer(contentsOf: fileURL(song.file)) else { return }
        player?.stop()
        player = p
        p.delegate = self
        current = song
        resume()
    }

    func resume() {
        guard let p = player else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        p.play()
        playing = true
        nowPlaying()
    }

    func pause() { player?.pause(); playing = false; nowPlaying() }
    func toggle() { playing ? pause() : resume() }

    func seek(_ time: Double) { player?.currentTime = time; nowPlaying() }

    func step(_ by: Int) {
        guard let now = current, !queue.isEmpty else { return }
        var i = queue.firstIndex(of: now.id) ?? 0
        if shuffle && queue.count > 1 {
            i = queue.indices.filter { $0 != i }.randomElement() ?? i
        } else {
            i = (i + by + queue.count) % queue.count
        }
        if let next = data.songs.first(where: { $0.id == queue[i] }) { start(next) }
    }

    func nowPlaying() {
        guard let s = current, let p = player else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: s.title,
            MPMediaItemPropertyArtist: s.artist,
            MPMediaItemPropertyPlaybackDuration: p.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: p.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
    }

    func like(_ id: UUID) {
        if let i = data.songs.firstIndex(where: { $0.id == id }) { data.songs[i].liked.toggle() }
    }

    func delete(_ song: Song) {
        if current?.id == song.id { player?.stop(); player = nil; current = nil; playing = false }
        queue.removeAll { $0 == song.id }
        data.songs.removeAll { $0.id == song.id }
        for i in data.playlists.indices { data.playlists[i].songs.removeAll { $0 == song.id } }
        try? FileManager.default.removeItem(at: fileURL(song.file))
        try? FileManager.default.removeItem(at: fileURL(song.id.uuidString + ".art"))
    }

    func setBackground(_ raw: Data, video: Bool) {
        let name = "bg-" + UUID().uuidString + (video ? ".mov" : ".img")
        guard (try? raw.write(to: fileURL(name))) != nil else { return }
        removeBackground()
        data.isVideo = video
        data.background = name
    }

    func removeBackground() {
        if let old = data.background { try? FileManager.default.removeItem(at: fileURL(old)) }
        data.background = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.step(1) }
    }
}

final class VideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    let player = AVQueuePlayer()
    var looper: AVPlayerLooper?
    init(url: URL) {
        super.init(frame: .zero)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        let l = layer as! AVPlayerLayer
        l.player = player
        l.videoGravity = .resizeAspectFill
        player.play()
        NotificationCenter.default.addObserver(self, selector: #selector(wake), name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func wake() { player.play() }
}

struct LoopingVideo: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> VideoView { VideoView(url: url) }
    func updateUIView(_ view: VideoView, context: Context) {}
}

struct Backdrop: View {
    @EnvironmentObject var store: Store
    var body: some View {
        ZStack {
            Color.black
            if let name = store.data.background {
                Color.clear.overlay {
                    if store.data.isVideo {
                        LoopingVideo(url: fileURL(name)).id(name)
                    } else if let img = UIImage(contentsOfFile: fileURL(name).path) {
                        Image(uiImage: img).resizable().scaledToFill()
                    }
                }.clipped()
                Color.black.opacity(store.data.dim)
            }
        }.ignoresSafeArea()
    }
}

struct Art: View {
    let song: Song?
    let size: CGFloat
    var body: some View {
        Group {
            if let s = song, let img = UIImage(contentsOfFile: fileURL(s.id.uuidString + ".art").path) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Color.indigo.overlay(Image(systemName: "music.note").font(.system(size: size * 0.4)))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18))
    }
}

struct SongList: View {
    @EnvironmentObject var store: Store
    let songs: [Song]
    var playlist: UUID? = nil
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if songs.isEmpty { Text("No songs here yet").foregroundStyle(.secondary).padding(40) }
                ForEach(songs) { song in
                    HStack {
                        Button { store.play(song, from: songs) } label: {
                            HStack {
                                Art(song: song, size: 48)
                                VStack(alignment: .leading) {
                                    Text(song.title).bold().lineLimit(1)
                                    Text(song.artist).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Menu {
                            Button(song.liked ? "Unlike" : "Like") { store.like(song.id) }
                            ForEach(store.data.playlists) { p in
                                Button("Add to " + p.name) {
                                    if let i = store.data.playlists.firstIndex(where: { $0.id == p.id }),
                                       !store.data.playlists[i].songs.contains(song.id) {
                                        store.data.playlists[i].songs.append(song.id)
                                    }
                                }
                            }
                            if let pid = playlist {
                                Button("Remove from playlist") {
                                    if let i = store.data.playlists.firstIndex(where: { $0.id == pid }) {
                                        store.data.playlists[i].songs.removeAll { $0 == song.id }
                                    }
                                }
                            }
                            Button("Delete song", role: .destructive) { store.delete(song) }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 40, height: 40)
                        }
                    }
                }
            }.padding(.horizontal)
        }
    }
}

struct Card: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    var body: some View {
        HStack {
            Image(systemName: icon).font(.title2)
                .frame(width: 52, height: 52)
                .background(color, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading) {
                Text(title).bold().lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct Home: View {
    @EnvironmentObject var store: Store
    @State private var open: String?
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        if let open {
            let list = store.data.playlists.first { $0.id.uuidString == open }
            let songs = open == "liked"
                ? store.data.songs.filter { $0.liked }
                : (list?.songs.compactMap { id in store.data.songs.first { $0.id == id } } ?? [])
            VStack {
                HStack {
                    Button { self.open = nil } label: { Image(systemName: "chevron.left").padding() }
                    Text(list?.name ?? "Liked Songs").font(.title2.bold())
                    Spacer()
                    if let list {
                        Button(role: .destructive) {
                            self.open = nil
                            store.data.playlists.removeAll { $0.id == list.id }
                        } label: { Image(systemName: "trash").padding() }
                    }
                }
                SongList(songs: songs, playlist: list?.id)
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    Button { open = "liked" } label: {
                        Card(icon: "heart.fill", color: .indigo, title: "Liked Songs",
                             subtitle: "\(store.data.songs.filter { $0.liked }.count) songs")
                    }
                    ForEach(store.data.playlists) { p in
                        Button { open = p.id.uuidString } label: {
                            Card(icon: "music.note.list", color: .teal, title: p.name, subtitle: "\(p.songs.count) songs")
                        }
                    }
                    Button { newName = ""; naming = true } label: {
                        Card(icon: "plus", color: .gray, title: "New playlist", subtitle: "Create")
                    }
                }
                .buttonStyle(.plain)
                .padding()
            }
            .alert("New playlist", isPresented: $naming) {
                TextField("Name", text: $newName)
                Button("Create") { if !newName.isEmpty { store.data.playlists.append(Playlist(name: newName)) } }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

struct Library: View {
    @EnvironmentObject var store: Store
    @State private var importing = false
    var body: some View {
        VStack {
            HStack {
                Text("Library").font(.title.bold())
                Spacer()
                Button { importing = true } label: { Label("Add songs", systemImage: "plus") }
            }.padding(.horizontal)
            SongList(songs: store.data.songs)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if let urls = try? result.get() { store.add(urls) }
        }
    }
}

struct Search: View {
    @EnvironmentObject var store: Store
    @State private var text = ""
    var body: some View {
        VStack {
            TextField("Search your songs", text: $text)
                .padding(12)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.horizontal)
            SongList(songs: store.data.songs.filter {
                text.isEmpty || $0.title.localizedCaseInsensitiveContains(text) || $0.artist.localizedCaseInsensitiveContains(text)
            })
        }
    }
}

struct Settings: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var loading = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Background") {
                    PhotosPicker("Choose photo or video", selection: $pick, matching: .any(of: [.images, .videos]))
                    if loading { ProgressView() }
                    if store.data.background != nil {
                        VStack(alignment: .leading) {
                            Text("Darkness")
                            Slider(value: $store.data.dim, in: 0...0.85)
                        }
                        Button("Remove background", role: .destructive) { store.removeBackground() }
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
        }
        .onChange(of: pick) { item in
            guard let item else { return }
            loading = true
            let video = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self) {
                    store.setBackground(raw, video: video)
                }
                loading = false
            }
        }
    }
}

struct Player: View {
    @EnvironmentObject var store: Store
    @State private var time = 0.0
    @State private var dragging = false
    let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    func clock(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Art(song: store.current, size: 280)
            VStack {
                Text(store.current?.title ?? "").font(.title2.bold()).lineLimit(1)
                Text(store.current?.artist ?? "").foregroundStyle(.secondary)
            }
            VStack {
                Slider(value: $time, in: 0...max(store.player?.duration ?? 1, 1)) { editing in
                    dragging = editing
                    if !editing { store.seek(time) }
                }
                HStack {
                    Text(clock(time))
                    Spacer()
                    Text(clock(store.player?.duration ?? 0))
                }.font(.caption)
            }
            HStack(spacing: 36) {
                Button { store.shuffle.toggle() } label: {
                    Image(systemName: "shuffle").opacity(store.shuffle ? 1 : 0.35)
                }
                Button { store.step(-1) } label: { Image(systemName: "backward.fill") }
                Button { store.toggle() } label: {
                    Image(systemName: store.playing ? "pause.fill" : "play.fill").font(.largeTitle).frame(width: 40)
                }
                Button { store.step(1) } label: { Image(systemName: "forward.fill") }
                Button { if let s = store.current { store.like(s.id) } } label: {
                    Image(systemName: store.data.songs.first { $0.id == store.current?.id }?.liked == true ? "heart.fill" : "heart")
                }
            }
            .font(.title2)
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(30)
        .background(Backdrop())
        .presentationDragIndicator(.visible)
        .onAppear { time = store.player?.currentTime ?? 0 }
        .onReceive(tick) { _ in if !dragging { time = store.player?.currentTime ?? 0 } }
    }
}

struct Root: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0
    @State private var settings = false
    @State private var full = false

    func tabButton(_ i: Int, _ icon: String, _ name: String) -> some View {
        Button { tab = i } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.title3)
                Text(name).font(.caption2.bold())
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(tab == i ? Color.white.opacity(0.15) : .clear, in: Capsule())
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("NOVA").font(.title.weight(.black)).foregroundStyle(.teal)
                Spacer()
                Button { settings = true } label: { Image(systemName: "gearshape.fill").font(.title2) }
            }.padding(.horizontal)

            Group {
                if tab == 0 { Home() } else if tab == 1 { Library() } else { Search() }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if let song = store.current {
                HStack {
                    Button { full = true } label: {
                        HStack {
                            Art(song: song, size: 44)
                            VStack(alignment: .leading) {
                                Text(song.title).bold().lineLimit(1)
                                Text(song.artist).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button { store.toggle() } label: {
                        Image(systemName: store.playing ? "pause.fill" : "play.fill").font(.title2).frame(width: 44, height: 44)
                    }
                    Button { store.step(1) } label: { Image(systemName: "forward.fill").font(.title2) }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.horizontal)
            }

            HStack {
                HStack {
                    tabButton(0, "house.fill", "Home")
                    tabButton(1, "music.note.list", "Library")
                }
                .padding(4)
                .background(.ultraThinMaterial, in: Capsule())
                Button { tab = 2 } label: {
                    Image(systemName: "magnifyingglass").font(.title2)
                        .frame(width: 60, height: 60)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            .padding(.horizontal)
        }
        .tint(.white)
        .background(Backdrop())
        .sheet(isPresented: $settings) { Settings() }
        .sheet(isPresented: $full) { Player() }
    }
}

@main
struct NovaApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            Root().environmentObject(store).preferredColorScheme(.dark)
        }
    }
}
