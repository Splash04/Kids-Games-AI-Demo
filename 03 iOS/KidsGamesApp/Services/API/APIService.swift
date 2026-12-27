//
//  APIService.swift
//  KidsGamesApp
//
//  Actor wrapper over the generated KidsGamesAPIClient. Enforces the
//  "unconfigured = zero requests" contract, injects publishable-key headers,
//  applies a 10 s timeout, and maps every failure to `APIOutcome.unavailable`.
//

import Foundation
import HTTPTypes
import KidsGamesAPIClient
import OpenAPIRuntime
import OpenAPIURLSession

nonisolated enum APIUnavailableReason: Sendable, Equatable {
    case notConfigured
    case offline
    case timeout
    case unauthorized
    case badRequest(statusCode: Int)
    case serverError(statusCode: Int)
    case decodingFailed
    case cancelled
    case transportError
}

nonisolated enum APIOutcome<Value: Sendable>: Sendable {
    case ok(Value)
    case unavailable(APIUnavailableReason)
}

nonisolated struct APIHeadersMiddleware: ClientMiddleware {
    let publishableKey: String

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var modified = request
        if let apiKeyField = HTTPField.Name("apikey") {
            modified.headerFields[apiKeyField] = publishableKey
        }
        modified.headerFields[.authorization] = "Bearer \(publishableKey)"
        return try await next(modified, body, baseURL)
    }
}

actor APIService {
    static let requestTimeoutSeconds: TimeInterval = 10

    nonisolated let isConfigured: Bool
    let client: Client?

    init(
        environment: APIEnvironment? = APIEnvironment.fromBundle(),
        transport: (any ClientTransport)? = nil
    ) {
        guard let environment else {
            client = nil
            isConfigured = false
            return
        }
        let resolvedTransport = transport ?? Self.makeDefaultTransport()
        client = Client(
            serverURL: environment.serverURL,
            transport: resolvedTransport,
            middlewares: [APIHeadersMiddleware(publishableKey: environment.publishableKey)]
        )
        isConfigured = true
    }

    func getHealth() async -> APIOutcome<Components.Schemas.HealthResponse> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let output = try await client.getHealth(.init())
            switch output {
            case let .ok(response):
                return .ok(try response.body.json)
            case .methodNotAllowed:
                return .unavailable(.badRequest(statusCode: 405))
            case .internalServerError:
                return .unavailable(.serverError(statusCode: 500))
            case let .undocumented(statusCode, _):
                return .unavailable(Self.mapStatusCode(statusCode))
            }
        } catch {
            return .unavailable(Self.mapError(error))
        }
    }

    func getConfig(appVersion: String) async -> APIOutcome<Components.Schemas.RemoteConfig> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.getConfig.Input(
                query: .init(platform: .ios, appVersion: appVersion)
            )
            let output = try await client.getConfig(input)
            switch output {
            case let .ok(response):
                return .ok(try response.body.json)
            case .badRequest:
                return .unavailable(.badRequest(statusCode: 400))
            case .methodNotAllowed:
                return .unavailable(.badRequest(statusCode: 405))
            case .internalServerError:
                return .unavailable(.serverError(statusCode: 500))
            case let .undocumented(statusCode, _):
                return .unavailable(Self.mapStatusCode(statusCode))
            }
        } catch {
            return .unavailable(Self.mapError(error))
        }
    }

    func listPacks(game: Components.Schemas.GameId = .find_a_pair) async -> APIOutcome<Components.Schemas.PackListResponse> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.listPacks.Input(query: .init(game: game))
            let output = try await client.listPacks(input)
            switch output {
            case let .ok(response):
                return .ok(try response.body.json)
            case .badRequest:
                return .unavailable(.badRequest(statusCode: 400))
            case .methodNotAllowed:
                return .unavailable(.badRequest(statusCode: 405))
            case .internalServerError:
                return .unavailable(.serverError(statusCode: 500))
            case let .undocumented(statusCode, _):
                return .unavailable(Self.mapStatusCode(statusCode))
            }
        } catch {
            return .unavailable(Self.mapError(error))
        }
    }

    func downloadPack(
        packId: String,
        version: Int,
        entitlementToken: String? = nil
    ) async -> APIOutcome<Components.Schemas.PackManifest> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.downloadPack.Input(
                path: .init(packId: packId),
                body: .json(.init(version: version, entitlementToken: entitlementToken))
            )
            let output = try await client.downloadPack(input)
            switch output {
            case let .ok(response):
                return .ok(try response.body.json)
            case .badRequest:
                return .unavailable(.badRequest(statusCode: 400))
            case .forbidden:
                return .unavailable(.unauthorized)
            case .notFound:
                return .unavailable(.badRequest(statusCode: 404))
            case .methodNotAllowed:
                return .unavailable(.badRequest(statusCode: 405))
            case .internalServerError:
                return .unavailable(.serverError(statusCode: 500))
            case let .undocumented(statusCode, _):
                return .unavailable(Self.mapStatusCode(statusCode))
            }
        } catch {
            return .unavailable(Self.mapError(error))
        }
    }

    func verifyEntitlement(transactionJWS: String) async -> APIOutcome<Components.Schemas.VerifyResponse> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.verifyEntitlement.Input(
                body: .json(.init(transaction: transactionJWS))
            )
            let output = try await client.verifyEntitlement(input)
            switch output {
            case let .ok(response):
                return .ok(try response.body.json)
            case .badRequest:
                return .unavailable(.badRequest(statusCode: 400))
            case .methodNotAllowed:
                return .unavailable(.badRequest(statusCode: 405))
            case .unprocessableContent:
                return .unavailable(.badRequest(statusCode: 422))
            case .internalServerError:
                return .unavailable(.serverError(statusCode: 500))
            case let .undocumented(statusCode, _):
                return .unavailable(Self.mapStatusCode(statusCode))
            }
        } catch {
            return .unavailable(Self.mapError(error))
        }
    }

    func submitInsights(
        week: String,
        items: [Components.Schemas.InsightItem],
        nonce: UUID
    ) async -> APIOutcome<Components.Schemas.InsightsAcceptedResponse> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.submitInsights.Input(
                body: .json(.init(week: week, items: items, nonce: nonce.uuidString.lowercased()))
            )
            let output = try await client.submitInsights(input)
            switch output {
            case let .accepted(response):
                return .ok(try response.body.json)
            case .badRequest:
                return .unavailable(.badRequest(statusCode: 400))
            case .methodNotAllowed:
                return .unavailable(.badRequest(statusCode: 405))
            case .unprocessableContent:
                return .unavailable(.badRequest(statusCode: 422))
            case .internalServerError:
                return .unavailable(.serverError(statusCode: 500))
            case let .undocumented(statusCode, _):
                return .unavailable(Self.mapStatusCode(statusCode))
            }
        } catch {
            return .unavailable(Self.mapError(error))
        }
    }

    func getInsightBand(
        metric: Components.Schemas.InsightMetric,
        week: String,
        bin: Operations.getInsightBand.Input.Query.binPayload
    ) async -> APIOutcome<Components.Schemas.InsightBand> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.getInsightBand.Input(
                query: .init(metric: metric, week: week, bin: bin)
            )
            let output = try await client.getInsightBand(input)
            switch output {
            case let .ok(response):
                return .ok(try response.body.json)
            case .badRequest:
                return .unavailable(.badRequest(statusCode: 400))
            case .methodNotAllowed:
                return .unavailable(.badRequest(statusCode: 405))
            case .unprocessableContent:
                return .unavailable(.badRequest(statusCode: 422))
            case .internalServerError:
                return .unavailable(.serverError(statusCode: 500))
            case let .undocumented(statusCode, _):
                return .unavailable(Self.mapStatusCode(statusCode))
            }
        } catch {
            return .unavailable(Self.mapError(error))
        }
    }

    nonisolated static func makeDefaultTransport() -> URLSessionTransport {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeoutSeconds
        config.timeoutIntervalForResource = requestTimeoutSeconds
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        return URLSessionTransport(configuration: .init(session: session))
    }

    nonisolated static func mapStatusCode(_ statusCode: Int) -> APIUnavailableReason {
        switch statusCode {
        case 401, 403: .unauthorized
        case 400...499: .badRequest(statusCode: statusCode)
        default: .serverError(statusCode: statusCode)
        }
    }

    nonisolated static func mapError(_ error: any Error) -> APIUnavailableReason {
        if error is CancellationError { return .cancelled }
        if error is DecodingError { return .decodingFailed }
        if let clientError = error as? ClientError {
            return mapUnderlyingError(clientError.underlyingError)
        }
        return mapUnderlyingError(error)
    }

    private nonisolated static func mapUnderlyingError(_ error: any Error) -> APIUnavailableReason {
        if error is CancellationError { return .cancelled }
        if error is DecodingError { return .decodingFailed }
        if let urlError = error as? URLError {
            return mapURLError(urlError)
        }
        return .transportError
    }

    private nonisolated static func mapURLError(_ error: URLError) -> APIUnavailableReason {
        switch error.code {
        case .timedOut:
            .timeout
        case .cancelled:
            .cancelled
        case .notConnectedToInternet, .networkConnectionLost,
             .cannotFindHost, .cannotConnectToHost,
             .dnsLookupFailed, .dataNotAllowed:
            .offline
        default:
            .transportError
        }
    }
}
