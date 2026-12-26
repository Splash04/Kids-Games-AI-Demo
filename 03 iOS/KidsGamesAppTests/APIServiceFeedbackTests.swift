//
//  APIServiceFeedbackTests.swift
//  KidsGamesAppTests
//
//  Covers submitFeedback and deleteFeedback transport/status mapping (KG-134).
//

import Foundation
import HTTPTypes
import KidsGamesAPIClient
@testable import KidsGamesApp
import OpenAPIRuntime
import Testing

private actor FeedbackStubTransport: ClientTransport {
    private let handler: @Sendable (HTTPRequest, HTTPBody?, URL, String) async throws -> (HTTPResponse, HTTPBody?)
    private(set) var callCount = 0

    init(
        handler: @escaping @Sendable (HTTPRequest, HTTPBody?, URL, String) async throws -> (HTTPResponse, HTTPBody?)
    ) {
        self.handler = handler
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        callCount += 1
        return try await handler(request, body, baseURL, operationID)
    }
}

private nonisolated func makeFeedbackEnv() -> APIEnvironment {
    guard let env = APIEnvironment.configured(
        baseURL: "https://example.supabase.co/",
        publishableKey: "pub_test_key"
    ) else {
        fatalError("Test environment must be valid")
    }
    return env
}

private nonisolated func feedbackJSON(_ json: String, status: HTTPResponse.Status = .ok) -> (HTTPResponse, HTTPBody?) {
    var headers = HTTPFields()
    headers[.contentType] = "application/json"
    return (HTTPResponse(status: status, headerFields: headers), HTTPBody(json))
}

struct APIServiceFeedbackTests {
    private let feedbackId = UUID(uuid: (0x66, 0x0E, 0x84, 0x00, 0xE2, 0x9B, 0x41, 0xD4,
                                         0xA7, 0x16, 0x44, 0x66, 0x55, 0x44, 0x00, 0x00))

    private var sampleSubmission: Components.Schemas.FeedbackSubmission {
        .init(
            feedbackId: feedbackId.uuidString.lowercased(),
            feedbackType: .bug_report,
            title: "Bug",
            message: "Details",
            consent: true,
            appVersion: "1.0.0",
            osVersion: "iOS 18.2"
        )
    }

    @Test func feedbackEndpointsUnconfiguredAndHappyPath() async {
        let stub = FeedbackStubTransport { _, _, _, _ in feedbackJSON("{}") }
        let unconfigured = APIService(environment: nil, transport: stub)
        if case .unavailable(.notConfigured) = await unconfigured.submitFeedback(sampleSubmission) {} else {
            Issue.record("submitFeedback unconfigured")
        }
        if case .unavailable(.notConfigured) = await unconfigured.deleteFeedback(feedbackId: feedbackId) {} else {
            Issue.record("deleteFeedback unconfigured")
        }
        #expect(await stub.callCount == 0)

        let submitOK = APIService(environment: makeFeedbackEnv(), transport: FeedbackStubTransport { _, _, _, _ in
            feedbackJSON(#"{"accepted":true}"#, status: .accepted)
        })
        if case let .ok(resp) = await submitOK.submitFeedback(sampleSubmission) {
            #expect(resp.accepted == true)
        } else { Issue.record("submitFeedback ok") }

        let deleteOK = APIService(environment: makeFeedbackEnv(), transport: FeedbackStubTransport { _, _, _, _ in
            feedbackJSON(#"{"deleted":true}"#, status: .ok)
        })
        if case let .ok(resp) = await deleteOK.deleteFeedback(feedbackId: feedbackId) {
            #expect(resp.deleted == true)
        } else { Issue.record("deleteFeedback ok") }
    }

    @Test func feedbackEndpointsMapErrorsAndOffline() async {
        let statusCases: [(HTTPResponse.Status, APIUnavailableReason)] = [
            (.badRequest, .badRequest(statusCode: 400)),
            (.methodNotAllowed, .badRequest(statusCode: 405)),
            (.internalServerError, .serverError(statusCode: 500)),
            (.serviceUnavailable, .serverError(statusCode: 503))
        ]
        for (status, expected) in statusCases {
            let api = APIService(environment: makeFeedbackEnv(), transport: FeedbackStubTransport { _, _, _, _ in
                feedbackJSON(#"{"error":{"code":"invalid_request","message":"bad"}}"#, status: status)
            })
            if case .unavailable(expected) = await api.submitFeedback(sampleSubmission) {} else {
                Issue.record("submitFeedback \(status)")
            }
            if case .unavailable(expected) = await api.deleteFeedback(feedbackId: feedbackId) {} else {
                Issue.record("deleteFeedback \(status)")
            }
        }

        let offline = APIService(environment: makeFeedbackEnv(), transport: FeedbackStubTransport { _, _, _, _ in
            throw URLError(.notConnectedToInternet)
        })
        if case .unavailable(.offline) = await offline.submitFeedback(sampleSubmission) {} else {
            Issue.record("submitFeedback offline")
        }
        if case .unavailable(.offline) = await offline.deleteFeedback(feedbackId: feedbackId) {} else {
            Issue.record("deleteFeedback offline")
        }
    }
}
