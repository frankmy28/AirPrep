//
//  ContentView.swift
//  AirPrep
//
//  Created by Frank Mathy on 2026-02-08.
//

import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

struct AudioItem: Identifiable {
    let id = UUID()
    let startTime: Date
    let artist: String
    let title: String
    let duration: TimeInterval
    let fileURL: URL?
}

struct DisplayItem: Identifiable {
    let id: UUID
    let startTime: Date
    let artist: String
    let title: String
    let duration: TimeInterval
}

private struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .frame(width: 16, height: 16, alignment: .center)
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .controlColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
            )
            .foregroundStyle(.primary)
            .opacity(configuration.isPressed ? 0.7 : 1.0)
    }
}

private final class PlayerDelegate: NSObject, AVAudioPlayerDelegate {
    var onFinish: (() -> Void)?

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onFinish?()
    }
}

struct ContentView: View {
    @State private var showStartTimeText = "18:00"
    @State private var isShowingFileImporter = false
    @State private var items: [AudioItem] = []
    @State private var selection = Set<DisplayItem.ID>()
    @State private var audioPlayer: AVAudioPlayer?
    @State private var playingURL: URL?
    @State private var isPlaying = false
    @State private var nowPlayingTitle: String?
    @State private var playerDelegate = PlayerDelegate()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    isShowingFileImporter = true
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(IconButtonStyle())

                Button {
                    deleteSelectedItems()
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(selection.isEmpty)

                Button {
                    playSelectedItem()
                } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(selection.count != 1)

                Button {
                    pausePlayback()
                } label: {
                    Image(systemName: "pause.fill")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(!isPlaying)

                Button {
                    stopPlayback()
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(audioPlayer == nil)

                Text("Sendungsstart")
                TextField("HH:mm", text: $showStartTimeText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)

                if let nowPlayingTitle {
                    Text("Now playing: \(nowPlayingTitle)")
                        .foregroundStyle(.secondary)
                }
            }

            Table(displayItems, selection: $selection) {
                TableColumn("Startzeit") { item in
                    rowCell(item) {
                        Text(Self.displayTimeFormatter.string(from: item.startTime))
                    }
                }
                .width(80)
                TableColumn("Künstler") { item in
                    rowCell(item) {
                        Text(item.artist)
                    }
                }
                TableColumn("Songtitel") { item in
                    rowCell(item) {
                        Text(item.title)
                    }
                }
                TableColumn("Dauer") { item in
                    rowCell(item) {
                        Text(Self.durationFormatter.string(from: item.duration) ?? "--:--")
                    }
                }
                .width(70)
            }
        }
        .padding(16)
        .frame(minWidth: 700, minHeight: 420)
        .fileImporter(isPresented: $isShowingFileImporter,
                      allowedContentTypes: [.mp3],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task {
                    let metadata = await Self.readMetadata(from: url)
                    await MainActor.run {
                        let newItem = AudioItem(startTime: Date(),
                                                artist: metadata.artist,
                                                title: metadata.title,
                                                duration: metadata.duration,
                                                fileURL: url)
                        items.append(newItem)
                    }
                }
            case .failure:
                break
            }
        }
    }

    private static let displayTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private static let parseTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let parseTimeFormatterWithSeconds: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private static let durationFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.unitsStyle = .positional
        formatter.zeroFormattingBehavior = [.pad]
        return formatter
    }()

    private static func time(_ value: String) -> Date {
        parseTimeFormatterWithSeconds.date(from: value)
            ?? parseTimeFormatter.date(from: value)
            ?? Date()
    }

    private var displayItems: [DisplayItem] {
        guard let base = Self.parseTimeFormatterWithSeconds.date(from: showStartTimeText)
            ?? Self.parseTimeFormatter.date(from: showStartTimeText) else {
            return items.map { item in
                DisplayItem(id: item.id,
                            startTime: item.startTime,
                            artist: item.artist,
                            title: item.title,
                            duration: item.duration)
            }
        }

        var current = base
        return items.map { item in
            let output = DisplayItem(id: item.id,
                                     startTime: current,
                                     artist: item.artist,
                                     title: item.title,
                                     duration: item.duration)
            current = current.addingTimeInterval(item.duration)
            return output
        }
    }

    private func deleteSelectedItems() {
        guard !selection.isEmpty else { return }
        items.removeAll { selection.contains($0.id) }
        selection.removeAll()
    }

    private func playSelectedItem() {
        guard selection.count == 1,
              let selectedID = selection.first,
              let item = items.first(where: { $0.id == selectedID }),
              let url = item.fileURL else {
            return
        }

        if let playingURL, playingURL != url {
            url.stopAccessingSecurityScopedResource()
        }

        let needsAccess = url.startAccessingSecurityScopedResource()
        if needsAccess {
            playingURL = url
        }

        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = playerDelegate
            playerDelegate.onFinish = { [weak audioPlayer] in
                guard audioPlayer != nil else { return }
                DispatchQueue.main.async {
                    isPlaying = false
                    nowPlayingTitle = nil
                }
            }
            audioPlayer?.play()
            isPlaying = true
            nowPlayingTitle = item.title
        } catch {
            audioPlayer = nil
            isPlaying = false
            nowPlayingTitle = nil
        }
    }

    private func pausePlayback() {
        audioPlayer?.pause()
        isPlaying = false
    }

    private func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
        isPlaying = false
        nowPlayingTitle = nil

        if let playingURL {
            playingURL.stopAccessingSecurityScopedResource()
        }
        playingURL = nil
    }

    @ViewBuilder
    private func rowCell<Content: View>(_ item: DisplayItem,
                                        @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .draggable(item.id.uuidString)
            .dropDestination(for: String.self) { droppedItems, _ in
                guard let draggedID = droppedItems.first,
                      let fromIndex = items.firstIndex(where: { $0.id.uuidString == draggedID }),
                      let toIndex = items.firstIndex(where: { $0.id == item.id }),
                      fromIndex != toIndex else {
                    return false
                }

                withAnimation(.easeInOut(duration: 0.12)) {
                    items.move(fromOffsets: IndexSet(integer: fromIndex),
                               toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
                }
                return true
            }
    }

    private static func readMetadata(from url: URL) async -> (artist: String, title: String, duration: TimeInterval) {
        let needsAccess = url.startAccessingSecurityScopedResource()
        defer {
            if needsAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let asset = AVURLAsset(url: url)
        let common = (try? await asset.load(.commonMetadata)) ?? []

        let artistItem = AVMetadataItem
            .metadataItems(from: common, withKey: AVMetadataKey.commonKeyArtist, keySpace: .common)
            .first
        let titleItem = AVMetadataItem
            .metadataItems(from: common, withKey: AVMetadataKey.commonKeyTitle, keySpace: .common)
            .first

        let artist = await loadString(from: artistItem)
        let title = await loadString(from: titleItem)

        let durationTime = (try? await asset.load(.duration)) ?? .zero
        let durationSeconds = CMTimeGetSeconds(durationTime)
        let safeDuration = durationSeconds.isFinite ? durationSeconds : 0

        return (
            artist: (artist?.isEmpty == false) ? artist! : "Unbekannt",
            title: (title?.isEmpty == false) ? title! : url.deletingPathExtension().lastPathComponent,
            duration: max(0, safeDuration)
        )
    }

    private static func loadString(from item: AVMetadataItem?) async -> String? {
        guard let item else { return nil }
        let value = try? await item.load(.stringValue)
        return value?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

#Preview {
    ContentView()
}
