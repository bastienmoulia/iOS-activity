import CoreMotion
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var tracker: ActivityTracker
    @EnvironmentObject private var store: ActivityStore
    @State private var isConfirmingClear = false
    @State private var isShowingSettings = false
    @AppStorage(SettingsKey.minimumConfidence) private var minimumConfidence = ActivityConfidence.medium.rawValue
    @AppStorage(SettingsKey.minimumDurationMinutes) private var minimumDurationMinutes = 1
    @AppStorage(SettingsKey.showRawHistory) private var showRawHistory = false

    var body: some View {
        NavigationStack {
            List {
                if let message = statusMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(sections) { section in
                    Section(section.day.formatted(date: .complete, time: .omitted)) {
                        ForEach(section.rows) { row in
                            ActivityRow(row: row)
                        }
                    }
                }
            }
            .overlay {
                if store.log.records.isEmpty {
                    ContentUnavailableView(
                        "No Activity",
                        systemImage: "figure.walk.motion",
                        description: Text("Activities detected by the motion coprocessor will appear here.")
                    )
                }
            }
            .navigationTitle("Activities")
            .refreshable {
                await tracker.syncHistory()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") {
                        isShowingSettings = true
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", role: .destructive) {
                        isConfirmingClear = true
                    }
                    .disabled(store.log.records.isEmpty)
                }
            }
            .confirmationDialog("Delete all saved activities?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
                Button("Delete All", role: .destructive) {
                    store.removeAll()
                }
            }
            .sheet(isPresented: $isShowingSettings) {
                SettingsView()
            }
        }
    }

    private var rows: [ActivityRowModel] {
        if showRawHistory {
            let records = store.log.records
            return records.indices.map { index in
                let record = records[index]
                return ActivityRowModel(id: record.id, symbolName: record.primaryType.symbolName, title: record.title,
                                        startDate: record.startDate,
                                        endDate: index + 1 < records.count ? records[index + 1].startDate : nil,
                                        confidence: record.confidence)
            }
        }
        let settings = ActivityGroupingSettings(
            minimumConfidence: ActivityConfidence(rawValue: minimumConfidence) ?? .medium,
            minimumDuration: TimeInterval(minimumDurationMinutes) * 60
        )
        return store.log.segments(settings: settings).map { segment in
            ActivityRowModel(id: segment.id, symbolName: segment.type.symbolName, title: segment.type.title,
                             startDate: segment.startDate, endDate: segment.endDate,
                             confidence: segment.confidence)
        }
    }

    private var sections: [DaySection] {
        let calendar = Calendar.current
        var result: [DaySection] = []
        for row in rows.reversed() {
            let day = calendar.startOfDay(for: row.startDate)
            if result.last?.day == day {
                result[result.count - 1].rows.append(row)
            } else {
                result.append(DaySection(day: day, rows: [row]))
            }
        }
        return result
    }

    private var statusMessage: String? {
        if !tracker.isAvailable {
            return "Motion activity is not available on this device."
        }
        switch tracker.authorizationStatus {
        case .denied:
            return "Motion & Fitness access is denied. Enable it in Settings > Privacy & Security > Motion & Fitness."
        case .restricted:
            return "Motion & Fitness access is restricted on this device."
        default:
            return tracker.lastError
        }
    }
}

struct DaySection: Identifiable {
    let day: Date
    var rows: [ActivityRowModel]

    var id: Date { day }
}

struct ActivityRowModel: Identifiable {
    let id: UUID
    let symbolName: String
    let title: String
    let startDate: Date
    let endDate: Date?
    let confidence: ActivityConfidence
}

struct ActivityRow: View {
    let row: ActivityRowModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: row.symbolName)
                .font(.title2)
                .frame(width: 36)
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.headline)
                Text(row.startDate.formatted(date: .abbreviated, time: .standard))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if let endDate = row.endDate {
                    Text(Duration.seconds(endDate.timeIntervalSince(row.startDate))
                        .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2)))
                        .font(.subheadline)
                        .monospacedDigit()
                } else {
                    Text("Now")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                }
                Text(row.confidence.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

enum SettingsKey {
    static let minimumConfidence = "minimumConfidence"
    static let minimumDurationMinutes = "minimumDurationMinutes"
    static let showRawHistory = "showRawHistory"
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.minimumConfidence) private var minimumConfidence = ActivityConfidence.medium.rawValue
    @AppStorage(SettingsKey.minimumDurationMinutes) private var minimumDurationMinutes = 1
    @AppStorage(SettingsKey.showRawHistory) private var showRawHistory = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Minimum Confidence", selection: $minimumConfidence) {
                        ForEach([ActivityConfidence.low, .medium, .high], id: \.rawValue) { confidence in
                            Text(confidence.title).tag(confidence.rawValue)
                        }
                    }
                    Stepper(value: $minimumDurationMinutes, in: 0...60) {
                        LabeledContent("Minimum Duration",
                                       value: minimumDurationMinutes == 0 ? "Off" : "\(minimumDurationMinutes) min")
                    }
                } header: {
                    Text("Grouping")
                } footer: {
                    Text("Unknown activities are ignored. The activity only changes with a confidence at least equal to the minimum, and shorter activities are merged into the surrounding one.")
                }
                .disabled(showRawHistory)

                Section {
                    Toggle("Show Raw History", isOn: $showRawHistory)
                } footer: {
                    Text("Shows every saved activity change without grouping.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    let tracker = ActivityTracker(store: ActivityStore(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("preview.json")))
    return ContentView()
        .environmentObject(tracker)
        .environmentObject(tracker.store)
}
