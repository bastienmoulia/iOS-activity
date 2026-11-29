import XCTest
@testable import iOSActivity

final class ActivityGroupingTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func record(_ offset: TimeInterval, _ types: [ActivityType], _ confidence: ActivityConfidence = .high) -> ActivityRecord {
        ActivityRecord(startDate: start.addingTimeInterval(offset), types: types, confidence: confidence)
    }

    private func segments(_ records: [ActivityRecord], confidence: ActivityConfidence = .medium, duration: TimeInterval = 0) -> [ActivitySegment] {
        ActivityLog(records: records).segments(settings: ActivityGroupingSettings(minimumConfidence: confidence, minimumDuration: duration))
    }

    func testGroupsByPrimaryTypeAndIgnoresUnknown() {
        let result = segments([
            record(0, [.walking]),
            record(100, [.unknown]),
            record(200, [.walking, .stationary]),
            record(300, [.automotive, .stationary]),
            record(400, [.automotive]),
        ])

        XCTAssertEqual(result.map(\.type), [.walking, .automotive])
        XCTAssertEqual(result[0].endDate, start.addingTimeInterval(300))
        XCTAssertNil(result[1].endDate)
    }

    func testLowConfidenceDoesNotChangeActivity() {
        let result = segments([
            record(0, [.walking], .high),
            record(100, [.running], .low),
            record(200, [.cycling], .medium),
        ])

        XCTAssertEqual(result.map(\.type), [.walking, .cycling])
        XCTAssertEqual(result[0].endDate, start.addingTimeInterval(200))
    }

    func testShortSegmentsAreAbsorbedAndNeighboursMerged() {
        let result = segments([
            record(0, [.walking]),
            record(300, [.stationary]),
            record(330, [.walking]),
            record(600, [.automotive]),
        ], duration: 60)

        XCTAssertEqual(result.map(\.type), [.walking, .automotive])
        XCTAssertEqual(result[0].startDate, start)
        XCTAssertEqual(result[0].endDate, start.addingTimeInterval(600))
    }

    func testShortFirstSegmentIsAbsorbedByNextAndOngoingIsKept() {
        let result = segments([
            record(0, [.stationary]),
            record(30, [.walking]),
            record(600, [.running]),
        ], duration: 60)

        XCTAssertEqual(result.map(\.type), [.walking, .running])
        XCTAssertEqual(result[0].startDate, start)
        XCTAssertNil(result[1].endDate)
    }
}
