import Foundation

/// Display settings used to group raw records into activity segments.
struct ActivityGroupingSettings: Equatable {
    /// Records with a lower confidence never change the current activity.
    var minimumConfidence: ActivityConfidence = .medium
    /// Segments shorter than this are absorbed by the surrounding activity (0 disables it).
    var minimumDuration: TimeInterval = 60
}

/// A continuous period of the same primary activity, built from raw records.
struct ActivitySegment: Identifiable, Hashable {
    /// Identifier of the first record of the segment.
    var id: UUID
    var type: ActivityType
    var startDate: Date
    /// `nil` while the activity is ongoing.
    var endDate: Date?
    /// Highest confidence of the records of the segment.
    var confidence: ActivityConfidence
}

extension ActivityLog {
    /// Groups records by primary activity type:
    /// - `unknown` records are ignored, the previous activity continues,
    /// - records below `minimumConfidence` never start a new activity,
    /// - finished segments shorter than `minimumDuration` are absorbed by their neighbours.
    func segments(settings: ActivityGroupingSettings) -> [ActivitySegment] {
        var segments: [ActivitySegment] = []
        for record in records {
            let type = record.primaryType
            guard type != .unknown, record.confidence >= settings.minimumConfidence else { continue }
            if let last = segments.last, last.type == type {
                segments[segments.count - 1].confidence = max(last.confidence, record.confidence)
            } else {
                if !segments.isEmpty {
                    segments[segments.count - 1].endDate = record.startDate
                }
                segments.append(ActivitySegment(id: record.id, type: type, startDate: record.startDate,
                                                endDate: nil, confidence: record.confidence))
            }
        }

        guard settings.minimumDuration > 0 else { return segments }

        // Remove the shortest too-short finished segment first, so short glitches
        // are absorbed before longer segments are considered.
        while let index = segments.indices
            .filter({ segments[$0].duration.map { $0 < settings.minimumDuration } ?? false })
            .min(by: { segments[$0].duration! < segments[$1].duration! }) {
            let removed = segments.remove(at: index)
            if index > 0 {
                // The previous activity continues until the next one.
                segments[index - 1].endDate = removed.endDate
            } else {
                // No previous activity: the next one starts earlier.
                segments[index].startDate = removed.startDate
                segments[index].id = removed.id
            }
            // Merge the neighbours if they are now the same activity.
            if index > 0, index < segments.count, segments[index - 1].type == segments[index].type {
                let next = segments.remove(at: index)
                segments[index - 1].endDate = next.endDate
                segments[index - 1].confidence = max(segments[index - 1].confidence, next.confidence)
            }
        }
        return segments
    }
}

extension ActivitySegment {
    var duration: TimeInterval? {
        endDate.map { $0.timeIntervalSince(startDate) }
    }
}
