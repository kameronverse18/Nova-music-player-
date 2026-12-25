import React, { useEffect, useMemo, useState } from "react";
import {
  ActivityIndicator,
  FlatList,
  Image,
  Pressable,
  SafeAreaView,
  StatusBar,
  StyleSheet,
  Text,
  TextInput,
  View
} from "react-native";
import { getAudio, searchSongs, type Song } from "./src/music/ytmusic";
import {
  getPlayer,
  onTrackChange,
  showNowPlaying,
  startTrack
} from "./src/music/audioplayer";
import { log } from "./data/applog";

type Tab = "Home" | "Search" | "Library" | "Settings";

const colors = {
  bg: "#09090B",
  panel: "#151519",
  panel2: "#202026",
  text: "#F5F5F7",
  muted: "#9A9AA4",
  accent: "#B7F36B",
  line: "#292930"
};

export default function App() {
  const [tab, setTab] = useState<Tab>("Home");
  const [query, setQuery] = useState("");
  const [results, setResults] = useState<Song[]>([]);
  const [loading, setLoading] = useState(false);
  const [playing, setPlaying] = useState(false);
  const [current, setCurrent] = useState<Song | null>(null);
  const [error, setError] = useState("");
  const [statusText, setStatusText] = useState("Your music, your space");

  useEffect(() => {
    try {
      const player = getPlayer();
      const sub = player.addListener("playlistStatusUpdate", (status: any) => {
        setPlaying(Boolean(status.playing));
      });
      return () => sub.remove();
    } catch (e) {
      log("audio", String(e), "warn");
    }
  }, []);

  useEffect(() => {
    onTrackChange((key) => {
      log("audio", `Native playlist changed to ${key}`);
    });
    return () => onTrackChange(null);
  }, []);

  const doSearch = async () => {
    const q = query.trim();
    if (!q) return;
    setLoading(true);
    setError("");
    setStatusText("Searching YouTube Music…");
    try {
      const found = await searchSongs(q);
      setResults(found);
      setStatusText(found.length ? `${found.length} results` : "No results found");
    } catch (e: any) {
      const message = e?.message ?? String(e);
      setError(message);
      setStatusText("Search failed");
      log("music", message, "error");
    } finally {
      setLoading(false);
    }
  };

  const playSong = async (song: Song) => {
    setError("");
    setCurrent(song);
    setStatusText("Preparing audio…");
    try {
      const audio = await getAudio(song.id, (message) => log("music", message));
      startTrack(song.id, audio.url);
      showNowPlaying({
        title: song.title,
        artist: song.artist,
        albumTitle: song.album ?? "Nova",
        artworkUrl: song.thumb
      });
      setPlaying(true);
      setStatusText("Now playing");
    } catch (e: any) {
      const message = e?.message ?? String(e);
      setError(message);
      setStatusText("Couldn't play this track");
      log("music", message, "error");
    }
  };

  const togglePlayback = () => {
    try {
      const player = getPlayer();
      if (player.playing) {
        player.pause();
        setPlaying(false);
      } else {
        player.play();
        setPlaying(true);
      }
    } catch (e) {
      setError(String(e));
    }
  };

  const openPlayer = () => {
    if (current) setTab("Library");
  };

  const renderSong = ({ item }: { item: Song }) => (
    <Pressable style={styles.songRow} onPress={() => playSong(item)}>
      {item.thumb ? (
        <Image source={{ uri: item.thumb }} style={styles.thumb} />
      ) : (
        <View style={[styles.thumb, styles.thumbFallback]}>
          <Text style={styles.fallbackGlyph}>♫</Text>
        </View>
      )}
      <View style={styles.songCopy}>
        <Text numberOfLines={1} style={styles.songTitle}>{item.title}</Text>
        <Text numberOfLines={1} style={styles.songArtist}>{item.artist}</Text>
      </View>
      <Text style={styles.playGlyph}>▶</Text>
    </Pressable>
  );

  const body = useMemo(() => {
    if (tab === "Search") {
      return (
        <View style={styles.content}>
          <Text style={styles.heading}>Search</Text>
          <Text style={styles.subheading}>Find songs on YouTube Music.</Text>
          <View style={styles.searchBar}>
            <TextInput
              value={query}
              onChangeText={setQuery}
              onSubmitEditing={doSearch}
              placeholder="Songs, artists, albums…"
              placeholderTextColor={colors.muted}
              returnKeyType="search"
              style={styles.searchInput}
            />
            <Pressable onPress={doSearch} style={styles.searchButton}>
              <Text style={styles.searchButtonText}>Search</Text>
            </Pressable>
          </View>
          {loading ? <ActivityIndicator color={colors.accent} style={{ marginTop: 24 }} /> : null}
          {error ? <Text style={styles.error}>{error}</Text> : null}
          <FlatList
            data={results}
            keyExtractor={(item) => item.id}
            renderItem={renderSong}
            keyboardShouldPersistTaps="handled"
            contentContainerStyle={{ paddingBottom: 150 }}
            ListEmptyComponent={<Text style={styles.empty}>{statusText}</Text>}
          />
        </View>
      );
    }

    if (tab === "Library") {
      return (
        <View style={styles.content}>
          <Text style={styles.heading}>Library</Text>
          <Text style={styles.subheading}>Your saved music will live here.</Text>
          <View style={styles.placeholderCard}>
            <Text style={styles.placeholderTitle}>Library migration in progress</Text>
            <Text style={styles.placeholderText}>
              Your original Swift app's saved songs, playlists, likes and local-file library are preserved in
              legacy/App.swift as the migration reference. These screens are the next porting step.
            </Text>
          </View>
          {current ? renderSong({ item: current }) : null}
        </View>
      );
    }

    if (tab === "Settings") {
      return (
        <View style={styles.content}>
          <Text style={styles.heading}>Settings</Text>
          <Text style={styles.subheading}>Nova audio and app settings.</Text>
          <View style={styles.placeholderCard}>
            <Text style={styles.placeholderTitle}>Background audio</Text>
            <Text style={styles.placeholderText}>Configured through expo-audio. Lock-screen metadata and controls are enabled when a track starts.</Text>
          </View>
          <View style={styles.placeholderCard}>
            <Text style={styles.placeholderTitle}>About this build</Text>
            <Text style={styles.placeholderText}>Expo migration starter · YouTube Music search and playback path wired.</Text>
          </View>
        </View>
      );
    }

    return (
      <View style={styles.content}>
        <Text style={styles.eyebrow}>N O V A</Text>
        <Text style={styles.heroTitle}>Your music.{'\n'}Your universe.</Text>
        <Text style={styles.subheading}>A new home for everything you listen to.</Text>
        <Pressable style={styles.featureCard} onPress={() => setTab("Search")}>
          <View>
            <Text style={styles.featureEyebrow}>START LISTENING</Text>
            <Text style={styles.featureTitle}>Find your next song</Text>
            <Text style={styles.featureHint}>Search YouTube Music</Text>
          </View>
          <View style={styles.featurePlay}><Text style={styles.featurePlayText}>→</Text></View>
        </Pressable>
        <Text style={styles.sectionTitle}>Recently played</Text>
        {current ? renderSong({ item: current }) : <Text style={styles.empty}>Nothing playing yet. Go find something good.</Text>}
        {error ? <Text style={styles.error}>{error}</Text> : null}
      </View>
    );
  }, [tab, query, results, loading, error, statusText, current]);

  return (
    <SafeAreaView style={styles.safe}>
      <StatusBar barStyle="light-content" />
      <View style={styles.topBar}>
        <Text style={styles.brand}>NOVA</Text>
        <View style={styles.statusPill}><View style={styles.statusDot} /><Text style={styles.statusText}>{statusText}</Text></View>
      </View>
      {body}
      {current ? (
        <Pressable style={styles.miniPlayer} onPress={openPlayer}>
          {current.thumb ? <Image source={{ uri: current.thumb }} style={styles.miniThumb} /> : <View style={styles.miniThumb} />}
          <View style={{ flex: 1 }}>
            <Text numberOfLines={1} style={styles.miniTitle}>{current.title}</Text>
            <Text numberOfLines={1} style={styles.miniArtist}>{current.artist}</Text>
          </View>
          <Pressable onPress={togglePlayback} hitSlop={12} style={styles.miniControl}>
            <Text style={styles.miniControlText}>{playing ? "Ⅱ" : "▶"}</Text>
          </Pressable>
        </Pressable>
      ) : null}
      <View style={styles.tabBar}>
        {(["Home", "Search", "Library", "Settings"] as Tab[]).map((item) => (
          <Pressable key={item} onPress={() => setTab(item)} style={styles.tabItem}>
            <Text style={[styles.tabLabel, tab === item && styles.tabLabelActive]}>{item}</Text>
          </Pressable>
        ))}
      </View>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: colors.bg },
  topBar: { height: 54, paddingHorizontal: 22, flexDirection: "row", alignItems: "center", justifyContent: "space-between" },
  brand: { color: colors.text, fontSize: 15, fontWeight: "900", letterSpacing: 4 },
  statusPill: { flexDirection: "row", alignItems: "center", gap: 7, maxWidth: "68%", backgroundColor: colors.panel, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 30 },
  statusDot: { width: 6, height: 6, borderRadius: 4, backgroundColor: colors.accent },
  statusText: { color: colors.muted, fontSize: 10 },
  content: { flex: 1, paddingHorizontal: 22, paddingTop: 22 },
  heading: { color: colors.text, fontSize: 34, fontWeight: "800", letterSpacing: -1 },
  subheading: { color: colors.muted, fontSize: 14, marginTop: 8, lineHeight: 21 },
  eyebrow: { color: colors.accent, fontSize: 11, fontWeight: "800", letterSpacing: 5, marginTop: 22 },
  heroTitle: { color: colors.text, fontSize: 42, lineHeight: 47, fontWeight: "900", letterSpacing: -2, marginTop: 12 },
  featureCard: { backgroundColor: "#242A1D", borderRadius: 24, padding: 22, marginTop: 30, flexDirection: "row", alignItems: "center", justifyContent: "space-between" },
  featureEyebrow: { color: colors.accent, fontSize: 9, fontWeight: "900", letterSpacing: 2 },
  featureTitle: { color: colors.text, fontSize: 21, fontWeight: "800", marginTop: 9 },
  featureHint: { color: "#C0C5B7", fontSize: 12, marginTop: 5 },
  featurePlay: { width: 48, height: 48, borderRadius: 24, backgroundColor: colors.accent, alignItems: "center", justifyContent: "center" },
  featurePlayText: { color: "#111", fontSize: 28, fontWeight: "700" },
  sectionTitle: { color: colors.text, fontSize: 18, fontWeight: "800", marginTop: 30, marginBottom: 10 },
  searchBar: { flexDirection: "row", alignItems: "center", backgroundColor: colors.panel, borderRadius: 15, marginTop: 22, paddingLeft: 14, paddingRight: 5 },
  searchInput: { flex: 1, color: colors.text, paddingVertical: 14, fontSize: 14 },
  searchButton: { backgroundColor: colors.accent, borderRadius: 12, paddingHorizontal: 14, paddingVertical: 10 },
  searchButtonText: { color: "#101010", fontWeight: "800", fontSize: 12 },
  songRow: { flexDirection: "row", alignItems: "center", paddingVertical: 10, borderBottomWidth: 1, borderBottomColor: colors.line },
  thumb: { width: 48, height: 48, borderRadius: 9, backgroundColor: colors.panel2 },
  thumbFallback: { alignItems: "center", justifyContent: "center" },
  fallbackGlyph: { color: colors.accent, fontSize: 22 },
  songCopy: { flex: 1, marginLeft: 12 },
  songTitle: { color: colors.text, fontSize: 14, fontWeight: "700" },
  songArtist: { color: colors.muted, fontSize: 12, marginTop: 4 },
  playGlyph: { color: colors.accent, fontSize: 12, paddingHorizontal: 10 },
  empty: { color: colors.muted, fontSize: 13, marginTop: 20, lineHeight: 20 },
  error: { color: "#FF8B8B", fontSize: 12, marginTop: 12, lineHeight: 18 },
  placeholderCard: { backgroundColor: colors.panel, borderRadius: 18, padding: 18, marginTop: 18 },
  placeholderTitle: { color: colors.text, fontSize: 15, fontWeight: "800" },
  placeholderText: { color: colors.muted, fontSize: 12, lineHeight: 19, marginTop: 8 },
  miniPlayer: { position: "absolute", bottom: 72, left: 12, right: 12, backgroundColor: "#24242A", borderRadius: 16, padding: 9, flexDirection: "row", alignItems: "center", gap: 10, borderWidth: 1, borderColor: "#383840" },
  miniThumb: { width: 38, height: 38, borderRadius: 8, backgroundColor: colors.panel2 },
  miniTitle: { color: colors.text, fontSize: 12, fontWeight: "700" },
  miniArtist: { color: colors.muted, fontSize: 10, marginTop: 3 },
  miniControl: { width: 34, height: 34, alignItems: "center", justifyContent: "center" },
  miniControlText: { color: colors.text, fontSize: 18, fontWeight: "800" },
  tabBar: { height: 62, flexDirection: "row", justifyContent: "space-around", alignItems: "center", borderTopWidth: 1, borderTopColor: colors.line, backgroundColor: colors.bg, paddingBottom: 5 },
  tabItem: { flex: 1, alignItems: "center", paddingVertical: 12 },
  tabLabel: { color: colors.muted, fontSize: 11, fontWeight: "700" },
  tabLabelActive: { color: colors.accent }
});
