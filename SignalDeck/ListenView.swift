//
//  ListenView.swift
//  SignalDeck
//
//  Import and listen to reading documents with native on-device speech.
//

import SwiftUI
import UniformTypeIdentifiers
import PDFKit

@MainActor
struct ListenView: View {
    @State private var showImporter = false
    @State private var documentTitle = ""
    @State private var documentText = ""
    @State private var importError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                brandHeader

                if !documentText.isEmpty {
                    SpeechPlayerPanel(
                        title: documentTitle,
                        subtitle: "DOCUMENT · \(documentText.split { $0.isWhitespace || $0.isNewline }.count.formatted()) WORDS",
                        text: documentText
                    )
                } else {
                    ContentUnavailableView {
                        Label("Start listening", systemImage: "headphones")
                    } description: {
                        Text("Bring a document into SignalDeck and listen while you read, commute, or take a break.")
                    } actions: {
                        Button {
                            showImporter = true
                        } label: {
                            Label("Import a document", systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(SignalDeckPalette.accent)
                    }
                    .padding(.vertical, 22)
                }

                Button {
                    showImporter = true
                } label: {
                    Label(documentText.isEmpty ? "Choose a file" : "Replace document", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                // One clearly attributed native placement after the primary reading controls.
                NativeAdCardView()
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Listen")
        .navigationBarTitleDisplayMode(.large)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false,
            onCompletion: handleImport
        )
        .alert("Couldn’t open document", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "The selected file could not be read.")
        }
    }

    private var brandHeader: some View {
        HStack(spacing: 14) {
            SignalDeckBrandMark(size: 54)

            VStack(alignment: .leading, spacing: 3) {
                Text("SIGNALDECK / LISTEN")
                    .font(.caption2.weight(.heavy))
                    .tracking(1.5)
                    .foregroundStyle(SignalDeckPalette.accent)
                Text("Your reading. In motion.")
                    .font(.headline.weight(.bold))
                Text("Articles and documents, spoken aloud.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

            let ext = url.pathExtension.lowercased()
            let extracted: String

            if ext == "pdf" {
                guard let pdf = PDFDocument(url: url), let value = pdf.string else {
                    throw ImportFailure.unreadable
                }
                extracted = value
            } else if ["txt", "md", "markdown", "text"].contains(ext) {
                extracted = try String(contentsOf: url, encoding: .utf8)
            } else {
                let type: NSAttributedString.DocumentType
                switch ext {
                case "rtf", "rtfd": type = .rtf
                case "html", "htm": type = .html
                // Foundation's iOS NSAttributedString importer does not support DOCX.
                // Keep unsupported formats explicit instead of using the macOS-only API.
                default: throw ImportFailure.unsupported(ext)
                }
                let attributed = try NSAttributedString(
                    url: url,
                    options: [.documentType: type, .characterEncoding: String.Encoding.utf8.rawValue],
                    documentAttributes: nil
                )
                extracted = attributed.string
            }

            let cleaned = extracted
                .replacingOccurrences(of: "\u{00a0}", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { throw ImportFailure.empty }

            documentTitle = url.deletingPathExtension().lastPathComponent
            documentText = cleaned
            importError = nil
        } catch {
            importError = error.localizedDescription
        }
    }

    private enum ImportFailure: LocalizedError {
        case unreadable
        case empty
        case unsupported(String)

        var errorDescription: String? {
            switch self {
            case .unreadable: return "SignalDeck couldn’t extract readable text from this PDF."
            case .empty: return "This file doesn’t contain extractable text."
            case .unsupported(let ext): return "The .\(ext) format isn’t supported yet. Try PDF, TXT, Markdown, RTF, or HTML."
            }
        }
    }
}

@MainActor
struct ArticleListenView: View {
    let headline: Headline

    @State private var articleText = ""
    @State private var isLoading = true
    @State private var loadError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    SignalDeckBrandMark(size: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("SIGNALDECK / LISTEN")
                            .font(.caption2.weight(.heavy))
                            .tracking(1.4)
                            .foregroundStyle(.orange)
                        Text(headline.sourceName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                if isLoading {
                    ProgressView("Preparing article audio…")
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else if let loadError, articleText.isEmpty {
                    ContentUnavailableView("Article text unavailable", systemImage: "doc.text.magnifyingglass", description: Text(loadError))
                } else {
                    SpeechPlayerPanel(
                        title: headline.title,
                        subtitle: "\(articleText.split { $0.isWhitespace || $0.isNewline }.count.formatted()) WORDS · \(headline.domain)",
                        text: articleText
                    )
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Listen")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadArticle() }
    }

    private func loadArticle() async {
        isLoading = true
        defer { isLoading = false }

        let normalized = URLTools.normalize(headline.url) ?? headline.url
        var components = URLComponents(string: normalized)
        if components?.scheme?.lowercased() == "http" {
            components?.scheme = "https"
        }
        guard let url = URL(string: components?.string ?? normalized) else {
            articleText = headline.summary ?? ""
            loadError = "The article URL is invalid."
            return
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            let extracted = Self.extractReadableText(from: html)
            articleText = extracted.count > 300 ? extracted : (headline.summary ?? extracted)
            if articleText.isEmpty { loadError = "The publisher may block direct article extraction." }
        } catch {
            articleText = headline.summary ?? ""
            loadError = error.localizedDescription
        }
    }

    private static func extractReadableText(from html: String) -> String {
        var value = html
        for pattern in ["(?is)<(script|style|noscript|svg)[^>]*>.*?</\\1>", "(?is)<(nav|footer|header|aside)[^>]*>.*?</\\1>"] {
            value = value.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        value = value.replacingOccurrences(of: "(?i)<(br|/p|/div|/article|/h[1-6]|/li)[^>]*>", with: "\n\n", options: .regularExpression)
        value = value.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""),
            ("&#39;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">")
        ]
        for (entity, replacement) in entities {
            value = value.replacingOccurrences(of: entity, with: replacement, options: .caseInsensitive)
        }
        if let regex = try? NSRegularExpression(pattern: "&#(x[0-9a-f]+|[0-9]+);", options: .caseInsensitive) {
            let mutable = NSMutableString(string: value)
            let matches = regex.matches(in: value, range: NSRange(value.startIndex..., in: value))
            for match in matches.reversed() {
                let token = mutable.substring(with: match.range(at: 1))
                let number = token.lowercased().hasPrefix("x")
                    ? UInt32(String(token.dropFirst()), radix: 16)
                    : UInt32(token)
                if let number, let scalar = UnicodeScalar(number) {
                    mutable.replaceCharacters(in: match.range, with: String(scalar))
                }
            }
            value = mutable as String
        }
        return value
            .components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }
}
