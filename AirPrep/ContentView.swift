//
//  ContentView.swift
//  AirPrep
//
//  Created by Frank Mathy on 2026-02-08.
//

import SwiftUI

struct AudioItem: Identifiable {
    let id = UUID()
    let startTime: Date
    let artist: String
    let title: String
    let duration: TimeInterval
}

struct ContentView: View {
    @State private var showStartTimeText = "06:00"
    @State private var items: [AudioItem] = [
        AudioItem(startTime: ContentView.time("06:00"),
                  artist: "Nina Simone",
                  title: "Feeling Good",
                  duration: 2 * 60 + 54),
        AudioItem(startTime: ContentView.time("06:03"),
                  artist: "Daft Punk",
                  title: "One More Time",
                  duration: 5 * 60 + 20),
        AudioItem(startTime: ContentView.time("06:09"),
                  artist: "Gorillaz",
                  title: "Clint Eastwood",
                  duration: 5 * 60 + 40)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Sendungsstart")
                TextField("HH:mm", text: $showStartTimeText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
            }

            Table(items) {
                TableColumn("Startzeit") { item in
                    Text(Self.timeFormatter.string(from: item.startTime))
                }
                .width(80)
                TableColumn("Künstler", value: \.artist)
                TableColumn("Songtitel", value: \.title)
                TableColumn("Dauer") { item in
                    Text(Self.durationFormatter.string(from: item.duration) ?? "--:--")
                }
                .width(70)
            }
        }
        .padding(16)
        .frame(minWidth: 700, minHeight: 420)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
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
        timeFormatter.date(from: value) ?? Date()
    }
}

#Preview {
    ContentView()
}
