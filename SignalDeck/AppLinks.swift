import Foundation

enum AppRoute: Equatable {
    case headlines
    case stacks
    case article(URL)
}

enum AppLinks {
    static let appScheme = "signaldeck"
    static let appSchemes = ["signaldeck"]
    static let manageSubscriptions = requiredURL("https://apps.apple.com/account/subscriptions")
    static let widgetHeadlinesURL = requiredURL("signaldeck://headlines")
    static let publisherContactURL = requiredURL("https://riverheadlocal.com/contact-us/")

    static func requiredURL(_ string: StaticString) -> URL {
        guard let url = URL(string: "\(string)") else {
            preconditionFailure("Invalid static URL: \(string)")
        }
        return url
    }

    static func widgetArticleURL(for articleURL: URL) -> URL {
        var components = URLComponents()
        components.scheme = appScheme
        components.host = "article"
        components.queryItems = [URLQueryItem(name: "url", value: articleURL.absoluteString)]

        guard let url = components.url else {
            preconditionFailure("Invalid widget article URL for \(articleURL)")
        }

        return url
    }

    static func route(for incomingURL: URL) -> AppRoute? {
        guard let scheme = incomingURL.scheme?.lowercased(), appSchemes.contains(scheme) else {
            return nil
        }

        switch incomingURL.host?.lowercased() {
        case "headlines":
            return .headlines
        case "stacks":
            return .stacks
        case "article":
            guard let components = URLComponents(url: incomingURL, resolvingAgainstBaseURL: false),
                  let articleURLString = components.queryItems?.first(where: { $0.name == "url" })?.value,
                  let articleURL = URL(string: articleURLString) else {
                return nil
            }
            return .article(articleURL)
        default:
            return nil
        }
    }
}
