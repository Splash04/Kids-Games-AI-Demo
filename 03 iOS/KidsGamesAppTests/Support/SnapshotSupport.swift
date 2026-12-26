//
//  SnapshotSupport.swift
//
//  Every snapshot assertion in this target goes through `assertAppSnapshot`, so reference images
//  live in one git-ignored cache at `<main checkout>/05 Snapshots/<env>/<Suite>/<level>/` instead
//  of next to test files (KG-137). `scripts/agent/snapshots.sh` writes a JSON run file mapping each
//  suite name to its image folder and passes `TEST_RUNNER_SNAPSHOT_RUN_FILE`; xcodebuild strips the
//  prefix so the test process reads `SNAPSHOT_RUN_FILE`.
//
//  Without `SNAPSHOT_RUN_FILE`, snapshot suites are skipped so plain `run_check.sh test` neither
//  records images nor fails on a Mac with an empty cache.
//
//  Compiled only once swift-snapshot-testing is linked, so targets without it still build.
//

#if canImport(SnapshotTesting)
import Foundation
import SnapshotTesting
import XCTest
#if canImport(UIKit)
import UIKit
#endif
#if canImport(Testing)
import Testing
#endif

nonisolated enum SnapshotPolicy {
    /// True when `scripts/agent/snapshots.sh` launched this test run with a run file.
    static var hasRunFile: Bool {
        guard let path = ProcessInfo.processInfo.environment["SNAPSHOT_RUN_FILE"] else { return false }
        return !path.isEmpty
    }

    /// True when a shadow clone or caller forbids recording against the shared image cache.
    static var isReadOnly: Bool {
        ProcessInfo.processInfo.environment["SNAPSHOT_STORE_READONLY"] == "1"
    }

    /// The folder this suite's reference images are read from and recorded into, or `nil` when
    /// running outside `scripts/agent/snapshots.sh` or when the suite is absent from the run file.
    static func directory(for testFile: StaticString) -> String? {
        guard let path = ProcessInfo.processInfo.environment["SNAPSHOT_RUN_FILE"], !path.isEmpty,
              let data = FileManager.default.contents(atPath: path),
              let folders = try? JSONDecoder().decode([String: String].self, from: data) else {
            return nil
        }
        let suite = URL(fileURLWithPath: "\(testFile)").deletingPathExtension().lastPathComponent
        return folders[suite]
    }

    /// Exact on the machine that records the references; a small tolerance everywhere else.
    /// Set `SNAPSHOT_STRICT=1` (`TEST_RUNNER_SNAPSHOT_STRICT=1` through xcodebuild) for exact
    /// matching on the recording machine.
    static var perceptualPrecision: Float {
        ProcessInfo.processInfo.environment["SNAPSHOT_STRICT"] == "1" ? 1 : 0.98
    }
}

/// `assertSnapshot`, with references read from and recorded into the folder chosen by
/// `scripts/agent/snapshots.sh`.
///
/// Outside a snapshot run (`SNAPSHOT_RUN_FILE` unset or suite missing), returns without invoking
/// `verifySnapshot` so nothing is recorded or failed. Suite-level `.enabled(if:)` traits mark
/// Swift Testing suites as skipped during plain unit-test runs. Record mode comes from the
/// library's `SNAPSHOT_TESTING_RECORD`, overridden to `.never` when `SNAPSHOT_STORE_READONLY=1`.
func assertAppSnapshot<Value, Format>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, Format>,
    named name: String? = nil,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    guard let directory = SnapshotPolicy.directory(for: filePath) else {
        if SnapshotPolicy.hasRunFile {
            let message = "Snapshot suite missing from SNAPSHOT_RUN_FILE"
            #if canImport(Testing)
            if Test.current != nil {
                Issue.record(
                    Comment(rawValue: message),
                    sourceLocation: SourceLocation(
                        fileID: "\(fileID)", filePath: "\(filePath)", line: Int(line), column: Int(column)
                    )
                )
                return
            }
            #endif
            XCTFail(message, file: filePath, line: line)
        }
        return
    }
    #if canImport(UIKit)
    if Thread.isMainThread {
        MainActor.assumeIsolated {
            UIView.setAnimationsEnabled(false)
        }
    }
    #endif
    let failure = verifySnapshot(
        of: try value(),
        as: snapshotting,
        named: name,
        record: SnapshotPolicy.isReadOnly ? .never : nil,
        snapshotDirectory: directory,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
    guard let message = failure else { return }
    #if canImport(Testing)
    if Test.current != nil {
        Issue.record(
            Comment(rawValue: message),
            sourceLocation: SourceLocation(
                fileID: "\(fileID)", filePath: "\(filePath)", line: Int(line), column: Int(column)
            )
        )
        return
    }
    #endif
    XCTFail(message, file: filePath, line: line)
}
#endif
