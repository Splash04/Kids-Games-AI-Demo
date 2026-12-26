//
//  RetainedTestStore.swift
//  KidsGamesAppTests
//
//  An in-memory store that lives until the test process exits. A snapshot's hosting controller can run
//  one more SwiftUI update after its test returns, inside whichever test runs next; if the test's
//  container is gone by then, reading a model property hits a SwiftData assertion and the whole test
//  process crashes (seen on an Intel Mac, where the late update lands more often).
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Synchronization

enum RetainedTestStore {
    private static let containers = Mutex<[ModelContainer]>([])

    static func makeContainer() throws -> ModelContainer {
        let container = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        containers.withLock { $0.append(container) }
        return container
    }
}
