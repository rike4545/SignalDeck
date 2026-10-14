//
//  FeedClientError.swift
//  SignalDeck
//
//  Modernized error type (no legacy NewsSource/Article references).
//

import Foundation

enum FeedClientError: LocalizedError, Identifiable, Equatable {
    case badURL(String)
    case networkFailed(sourceName: String, message: String)
    case httpError(sourceName: String, statusCode: Int)
    case parseFailed(sourceName: String, message: String)
    case unsupportedFormat(sourceName: String)
    case blockedOrPaywalled(sourceName: String)

    var id: String { localizedDescription }

    var errorDescription: String? {
        switch self {
        case .badURL(let s):
            return "Bad URL: \(s)"
        case .networkFailed(let sourceName, let message):
            return "\(sourceName): Network error (\(message))"
        case .httpError(let sourceName, let statusCode):
            return "\(sourceName): HTTP \(statusCode)"
        case .parseFailed(let sourceName, let message):
            return "\(sourceName): Parse failed (\(message))"
        case .unsupportedFormat(let sourceName):
            return "\(sourceName): Unsupported feed format"
        case .blockedOrPaywalled(let sourceName):
            return "\(sourceName): Reader may be blocked or paywalled"
        }
    }
}
