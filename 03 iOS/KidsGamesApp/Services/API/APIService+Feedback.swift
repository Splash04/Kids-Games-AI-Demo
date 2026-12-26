//
//  APIService+Feedback.swift
//  KidsGamesApp
//
//  Parent-consented feedback delivery and deletion endpoints (KG-134).
//

import Foundation
import KidsGamesAPIClient

extension APIService {
    func submitFeedback(
        _ submission: Components.Schemas.FeedbackSubmission
    ) async -> APIOutcome<Components.Schemas.FeedbackAcceptedResponse> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.submitFeedback.Input(body: .json(submission))
            let output = try await client.submitFeedback(input)
            switch output {
            case let .accepted(response):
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

    func deleteFeedback(feedbackId: UUID) async -> APIOutcome<Components.Schemas.FeedbackDeletedResponse> {
        guard let client else { return .unavailable(.notConfigured) }
        do {
            let input = Operations.deleteFeedback.Input(
                path: .init(feedbackId: feedbackId.uuidString.lowercased())
            )
            let output = try await client.deleteFeedback(input)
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
}
