//
//  APIServiceTests.swift
//  KidsGamesAppTests
//
//  Covers APIEnvironment validation, APIService unconfigured zero-request guarantee,
//  publishable-key headers, and error/status mapping via a stub ClientTransport (KG-119).
//

import Foundation
import HTTPTypes
import KidsGamesAPIClient
@testable import KidsGamesApp
import OpenAPIRuntime
import SwiftData
import Testing

private actor StubTransport: ClientTransport {
    private var handler: @Sendable (HTTPRequest, HTTPBody?, URL, String) async throws -> (HTTPResponse, HTTPBody?)
    private(set) var callCount = 0
    private(set) var lastRequest: HTTPRequest?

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
        lastRequest = request
        return try await handler(request, body, baseURL, operationID)
    }
}

private nonisolated func makeEnvironment() -> APIEnvironment {
    guard let env = APIEnvironment.configured(
        baseURL: "https://example.supabase.co/",
        publishableKey: "pub_test_key"
    ) else {
        fatalError("Test environment must be valid")
    }
    return env
}

private nonisolated func jsonResponse(_ json: String, status: HTTPResponse.Status = .ok) -> (HTTPResponse, HTTPBody?) {
    var headers = HTTPFields()
    headers[.contentType] = "application/json"
    let response = HTTPResponse(status: status, headerFields: headers)
    return (response, HTTPBody(json))
}

struct APIEnvironmentTests {
    @Test func rejectsEmptyWhitespaceAndUnexpandedValues() {
        #expect(APIEnvironment.configured(baseURL: nil, publishableKey: "key") == nil)
        #expect(APIEnvironment.configured(baseURL: "", publishableKey: "key") == nil)
        #expect(APIEnvironment.configured(baseURL: "   ", publishableKey: "key") == nil)
        #expect(APIEnvironment.configured(baseURL: "$(KG_API_BASE_URL)", publishableKey: "key") == nil)
        #expect(APIEnvironment.configured(baseURL: "https://example.supabase.co", publishableKey: "") == nil)
        #expect(APIEnvironment.configured(baseURL: "https://example.supabase.co", publishableKey: "$(KG_API_PUBLISHABLE_KEY)") == nil)
    }

    @Test func rejectsInsecureRemoteOrigin() {
        var components = URLComponents()
        components.scheme = "http"
        components.host = "example.supabase.co"
        #expect(APIEnvironment.configured(baseURL: components.string, publishableKey: "key") == nil)
        #expect(APIEnvironment.configured(baseURL: "not-a-url-without-scheme", publishableKey: "key") == nil)
    }

    @Test func acceptsLocalLoopbackHTTPAndHTTPS() {
        var local = URLComponents()
        local.scheme = "http"
        local.host = "127.0.0.1"
        local.port = 54321
        let localEnv = APIEnvironment.configured(baseURL: local.string, publishableKey: "anon")
        #expect(localEnv?.serverURL.path == "/functions/v1")

        let prodEnv = makeEnvironment()
        #expect(prodEnv.baseURL.absoluteString == "https://example.supabase.co")
        #expect(prodEnv.serverURL.absoluteString == "https://example.supabase.co/functions/v1")
    }
}

struct APIServiceTests {
    @Test func emptyConfigPerformsZeroRequests() async {
        let stub = StubTransport { _, _, _, _ in
            jsonResponse("{}")
        }
        let service = APIService(environment: nil, transport: stub)
        #expect(service.isConfigured == false)

        let health = await service.getHealth()
        let config = await service.getConfig(appVersion: "1.0.0")

        if case .unavailable(.notConfigured) = health { } else {
            Issue.record("Expected .unavailable(.notConfigured) for getHealth")
        }
        if case .unavailable(.notConfigured) = config { } else {
            Issue.record("Expected .unavailable(.notConfigured) for getConfig")
        }
        #expect(await stub.callCount == 0)
    }

    @Test @MainActor func appServicesDefaultConfigMakesZeroRequests() async throws {
        let container = try KidsGamesStore.makeContainer(inMemoryName: "api-zero-request")
        let services = AppServices(modelContext: container.mainContext, api: APIService(environment: nil))
        #expect(services.api.isConfigured == false)
        let outcome = await services.api.getConfig(appVersion: "1.0.0")
        if case .unavailable(.notConfigured) = outcome { } else {
            Issue.record("Unconfigured AppServices must report .notConfigured with zero requests")
        }
        _ = container
    }

    @Test func injectsPublishableKeyAndBearerHeaders() async {
        let payload = """
        {"status":"ok","db":"ok","version":"1.0.0"}
        """
        let stub = StubTransport { _, _, _, _ in
            jsonResponse(payload)
        }
        let service = APIService(environment: makeEnvironment(), transport: stub)
        let outcome = await service.getHealth()

        if case let .ok(health) = outcome {
            #expect(health.status == .ok)
            #expect(health.db == .ok)
            #expect(health.version == "1.0.0")
        } else {
            Issue.record("Expected .ok health response")
        }

        let request = await stub.lastRequest
        let apiKeyField = HTTPField.Name("apikey")
        #expect(apiKeyField.flatMap { request?.headerFields[$0] } == "pub_test_key")
        #expect(request?.headerFields[.authorization] == "Bearer pub_test_key")
    }

    @Test func decodesRemoteConfig() async {
        let payload = """
        {
          "minimumSupportedVersion": "1.2.0",
          "ttlSeconds": 3600,
          "features": { "contentPacks": true, "parentInsights": false },
          "games": { "find_a_pair": { "enabled": true } }
        }
        """
        let stub = StubTransport { _, _, _, _ in
            jsonResponse(payload)
        }
        let service = APIService(environment: makeEnvironment(), transport: stub)
        let outcome = await service.getConfig(appVersion: "1.0.0")

        if case let .ok(config) = outcome {
            #expect(config.minimumSupportedVersion == "1.2.0")
            #expect(config.ttlSeconds == 3600)
            #expect(config.features.contentPacks == true)
            #expect(config.games.additionalProperties["find_a_pair"]?.enabled == true)
        } else {
            Issue.record("Expected .ok remote config")
        }
    }

    @Test func mapsHTTPStatusErrors() async {
        let errorPayload = """
        {"error":{"code":"invalid_request","message":"bad"}}
        """

        let badReq = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in jsonResponse(errorPayload, status: .badRequest) }
        )
        if case .unavailable(.badRequest(statusCode: 400)) = await badReq.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected badRequest(400)")
        }

        let serverErr = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in jsonResponse(errorPayload, status: .internalServerError) }
        )
        if case .unavailable(.serverError(statusCode: 500)) = await serverErr.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected serverError(500)")
        }

        let unauthorized = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in jsonResponse("{}", status: .unauthorized) }
        )
        if case .unavailable(.unauthorized) = await unauthorized.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected unauthorized")
        }
    }

    @Test func mapsTransportAndDecodingErrors() async {
        let offline = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in throw URLError(.notConnectedToInternet) }
        )
        if case .unavailable(.offline) = await offline.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected offline")
        }

        let timeout = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in throw URLError(.timedOut) }
        )
        if case .unavailable(.timeout) = await timeout.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected timeout")
        }

        let cancelled = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in throw CancellationError() }
        )
        if case .unavailable(.cancelled) = await cancelled.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected cancelled")
        }

        let corrupt = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in jsonResponse("not-json") }
        )
        if case .unavailable(.decodingFailed) = await corrupt.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected decodingFailed")
        }
    }

    @Test func coversHealthErrorsStatusMappingAndDefaultTransport() async {
        _ = APIService.makeDefaultTransport()
        #expect(APIService.mapStatusCode(503) == .serverError(statusCode: 503))
        #expect(APIService.mapError(URLError(.cancelled)) == .cancelled)
        #expect(APIService.mapError(URLError(.badURL)) == .transportError)
        #expect(APIService.mapError(CancellationError()) == .cancelled)

        struct DummyError: Error {}
        #expect(APIService.mapError(DummyError()) == .transportError)

        let errBody = """
        {"error":{"code":"invalid_request","message":"bad"}}
        """
        let cases: [(HTTPResponse.Status, APIUnavailableReason)] = [
            (.methodNotAllowed, .badRequest(statusCode: 405)),
            (.internalServerError, .serverError(statusCode: 500)),
            (.serviceUnavailable, .serverError(statusCode: 503))
        ]
        for (status, expected) in cases {
            let service = APIService(
                environment: makeEnvironment(),
                transport: StubTransport { _, _, _, _ in jsonResponse(errBody, status: status) }
            )
            if case .unavailable(expected) = await service.getHealth() {} else {
                Issue.record("Expected \(expected) for getHealth status \(status.code)")
            }
        }
        let healthThrow = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in throw URLError(.notConnectedToInternet) }
        )
        if case .unavailable(.offline) = await healthThrow.getHealth() {} else {
            Issue.record("Expected offline for getHealth")
        }
        let config405 = APIService(
            environment: makeEnvironment(),
            transport: StubTransport { _, _, _, _ in jsonResponse(errBody, status: .methodNotAllowed) }
        )
        if case .unavailable(.badRequest(statusCode: 405)) = await config405.getConfig(appVersion: "1.0.0") {} else {
            Issue.record("Expected badRequest(405) for getConfig")
        }
    }

    @Test func contentPackEndpointsDecodeSuccess() async {
        let unconfigured = APIService(environment: nil)
        if case .unavailable(.notConfigured) = await unconfigured.listPacks() {} else { Issue.record("listPacks") }
        if case .unavailable(.notConfigured) = await unconfigured.downloadPack(packId: "starter", version: 1) {} else { Issue.record("downloadPack") }
        if case .unavailable(.notConfigured) = await unconfigured.verifyEntitlement(transactionJWS: "a.b.c") {} else { Issue.record("verify") }

        let listOK = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
            jsonResponse("""
            {"packs":[{"id":"starter","game":"find_a_pair","version":1,"title":{"en":"Starter"},"tier":"free","unlock":{"type":"none"},"assetCount":4,"sizeBytes":100,"thumbnailPath":"starter/thumb.png"}]}
            """)
        })
        if case let .ok(list) = await listOK.listPacks() { #expect(list.packs.first?.id == "starter") } else { Issue.record("listPacks ok") }

        let dlOK = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
            jsonResponse(#"{"packId":"starter","version":1,"expiresAt":"2026-12-22T12:10:00Z","assets":[]}"#)
        })
        if case let .ok(manifest) = await dlOK.downloadPack(packId: "starter", version: 1) { #expect(manifest.packId == "starter") } else { Issue.record("dl ok") }

        let verifyOK = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
            jsonResponse(#"{"entitlementToken":"tok","productIds":["kidsgames.premium.monthly"],"expiresAt":"2026-12-22T12:15:00Z"}"#)
        })
        if case let .ok(res) = await verifyOK.verifyEntitlement(transactionJWS: "a.b.c") { #expect(res.entitlementToken == "tok") } else { Issue.record("verify ok") }
    }

    @Test func contentPackEndpointsMapErrors() async {
        let errBody = #"{"error":{"code":"invalid_request","message":"bad"}}"#
        let cases: [(HTTPResponse.Status, APIUnavailableReason)] = [
            (.badRequest, .badRequest(statusCode: 400)),
            (.methodNotAllowed, .badRequest(statusCode: 405)),
            (.internalServerError, .serverError(statusCode: 500)),
            (.serviceUnavailable, .serverError(statusCode: 503))
        ]
        for (status, expected) in cases {
            let api = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in jsonResponse(errBody, status: status) })
            if case .unavailable(expected) = await api.listPacks() {} else { Issue.record("listPacks \(status)") }
            if case .unavailable(expected) = await api.downloadPack(packId: "starter", version: 1) {} else { Issue.record("downloadPack \(status)") }
            if case .unavailable(expected) = await api.verifyEntitlement(transactionJWS: "a.b.c") {} else { Issue.record("verify \(status)") }
        }
        let forbidden = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in jsonResponse(errBody, status: .forbidden) })
        if case .unavailable(.unauthorized) = await forbidden.downloadPack(packId: "starter", version: 1) {} else { Issue.record("downloadPack 403") }
        let notFound = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in jsonResponse(errBody, status: .notFound) })
        if case .unavailable(.badRequest(statusCode: 404)) = await notFound.downloadPack(packId: "starter", version: 1) {} else { Issue.record("downloadPack 404") }
        let unprocessable = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in jsonResponse(errBody, status: .unprocessableContent) })
        if case .unavailable(.badRequest(statusCode: 422)) = await unprocessable.verifyEntitlement(transactionJWS: "a.b.c") {} else { Issue.record("verify 422") }
    }
}

struct APIServiceInsightsTests {
    private let nonce = UUID(uuid: (0x55, 0x0E, 0x84, 0x00, 0xE2, 0x9B, 0x41, 0xD4,
                                    0xA7, 0x16, 0x44, 0x66, 0x55, 0x44, 0x00, 0x00))
    private let items: [Components.Schemas.InsightItem] = [
        .activeDays(.init(metric: .activeDays, bin: ._3_hyphen_4))
    ]

    @Test func insightsEndpointsUnconfiguredAndHappyPath() async {
        let stub = StubTransport { _, _, _, _ in jsonResponse("{}") }
        let unconfigured = APIService(environment: nil, transport: stub)
        if case .unavailable(.notConfigured) = await unconfigured.submitInsights(week: "2026-W51", items: items, nonce: nonce) {} else { Issue.record("submitInsights unconfigured") }
        if case .unavailable(.notConfigured) = await unconfigured.getInsightBand(metric: .activeDays, week: "2026-W51", bin: ._3_hyphen_4) {} else { Issue.record("getInsightBand unconfigured") }
        #expect(await stub.callCount == 0)

        let submitOK = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
            jsonResponse(#"{"accepted":true}"#, status: .accepted)
        })
        if case let .ok(resp) = await submitOK.submitInsights(week: "2026-W51", items: items, nonce: nonce) {
            #expect(resp.accepted == true)
        } else { Issue.record("submitInsights ok") }

        let bandOK = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
            jsonResponse(#"{"metric":"activeDays","week":"2026-W51","band":"top25","cohortSize":40}"#)
        })
        if case let .ok(band) = await bandOK.getInsightBand(metric: .activeDays, week: "2026-W51", bin: ._3_hyphen_4) {
            #expect(band.band == .top25)
            #expect(band.cohortSize == 40)
        } else { Issue.record("getInsightBand ok") }
    }

    @Test func insightsEndpointsMapErrorsAndOffline() async {
        let errBody = #"{"error":{"code":"week_out_of_range","message":"out of range"}}"#
        let outOfRange = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
            jsonResponse(errBody, status: .unprocessableContent)
        })
        if case .unavailable(.badRequest(statusCode: 422)) = await outOfRange.submitInsights(week: "2020-W01", items: items, nonce: nonce) {} else { Issue.record("submitInsights 422") }
        if case .unavailable(.badRequest(statusCode: 422)) = await outOfRange.getInsightBand(metric: .activeDays, week: "2020-W01", bin: ._3_hyphen_4) {} else { Issue.record("getInsightBand 422") }

        let statusCases: [(HTTPResponse.Status, APIUnavailableReason)] = [
            (.badRequest, .badRequest(statusCode: 400)),
            (.methodNotAllowed, .badRequest(statusCode: 405)),
            (.internalServerError, .serverError(statusCode: 500)),
            (.serviceUnavailable, .serverError(statusCode: 503))
        ]
        for (status, expected) in statusCases {
            let api = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
                jsonResponse(#"{"error":{"code":"invalid_request","message":"bad"}}"#, status: status)
            })
            if case .unavailable(expected) = await api.submitInsights(week: "2026-W51", items: items, nonce: nonce) {} else { Issue.record("submitInsights \(status)") }
            if case .unavailable(expected) = await api.getInsightBand(metric: .activeDays, week: "2026-W51", bin: ._3_hyphen_4) {} else { Issue.record("getInsightBand \(status)") }
        }

        let offline = APIService(environment: makeEnvironment(), transport: StubTransport { _, _, _, _ in
            throw URLError(.notConnectedToInternet)
        })
        if case .unavailable(.offline) = await offline.submitInsights(week: "2026-W51", items: items, nonce: nonce) {} else { Issue.record("submitInsights offline") }
        if case .unavailable(.offline) = await offline.getInsightBand(metric: .activeDays, week: "2026-W51", bin: ._3_hyphen_4) {} else { Issue.record("getInsightBand offline") }
    }
}
