// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct PlainTextExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        self.text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct PDFExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum MeetingNoteExporter {
    static func plainTextDocument(for note: MeetingNote) -> PlainTextExportDocument {
        PlainTextExportDocument(text: note.shareText)
    }

    static func pdfDocument(for note: MeetingNote) -> PDFExportDocument {
        PDFExportDocument(data: renderPDF(for: note))
    }

    static func suggestedFilename(for note: MeetingNote, fileExtension: String) -> String {
        let base = note.title.isEmpty ? note.meetingType.rawValue : note.title
        let slug = base
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))

        return "\(slug.isEmpty ? "meeting-note" : slug).\(fileExtension)"
    }

    private static func renderPDF(for note: MeetingNote) -> Data {
        let titleFont = UIFont.systemFont(ofSize: 22, weight: .bold)
        let headingFont = UIFont.systemFont(ofSize: 13, weight: .semibold)
        let bodyFont = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let metaFont = UIFont.systemFont(ofSize: 11, weight: .regular)

        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let format = NSMutableParagraphStyle()
        format.lineSpacing = 4

        let headingFormat = NSMutableParagraphStyle()
        headingFormat.lineSpacing = 2

        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: UIColor.black,
            .paragraphStyle: format
        ]

        return renderer.pdfData { context in
            var currentY: CGFloat = 40
            let left: CGFloat = 40
            let right: CGFloat = 40
            let width = pageRect.width - left - right

            func newPage() {
                context.beginPage()
                currentY = 40
            }

            func drawBlock(_ text: String, attributes: [NSAttributedString.Key: Any], spacingAfter: CGFloat = 12) {
                let attributed = NSAttributedString(string: text, attributes: attributes)
                let rect = attributed.boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )

                if currentY + ceil(rect.height) > pageRect.height - 50 {
                    newPage()
                }

                attributed.draw(
                    with: CGRect(x: left, y: currentY, width: width, height: ceil(rect.height)),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                currentY += ceil(rect.height) + spacingAfter
            }

            newPage()

            drawBlock(note.title.isEmpty ? note.meetingType.localizedTitle : note.title, attributes: [
                .font: titleFont,
                .foregroundColor: UIColor.black
            ], spacingAfter: 8)

            let meta = [
                "\(L10n.tr("Type:")) \(note.meetingType.localizedTitle)",
                "\(L10n.tr("Status:")) \(note.status.localizedTitle)",
                "\(L10n.tr("Date:")) \(note.date.formatted(date: .abbreviated, time: .shortened))",
                note.location.isEmpty ? nil : "\(L10n.tr("Location:")) \(note.location)"
            ].compactMap { $0 }.joined(separator: "\n")

            drawBlock(meta, attributes: [
                .font: metaFont,
                .foregroundColor: UIColor.darkGray,
                .paragraphStyle: headingFormat
            ], spacingAfter: 18)

            if !note.takeaway.isEmpty {
                drawBlock(L10n.tr("KEY TAKEAWAY"), attributes: [
                    .font: headingFont,
                    .foregroundColor: UIColor.black
                ], spacingAfter: 4)
                drawBlock(note.takeaway, attributes: bodyAttributes, spacingAfter: 16)
            }

            if !note.followUp.isEmpty {
                drawBlock(L10n.tr("FOLLOW-UP"), attributes: [
                    .font: headingFont,
                    .foregroundColor: UIColor.black
                ], spacingAfter: 4)
                drawBlock(note.followUp, attributes: bodyAttributes, spacingAfter: 16)
            }

            drawBlock(L10n.tr("NOTES"), attributes: [
                .font: headingFont,
                .foregroundColor: UIColor.black
            ], spacingAfter: 4)
            drawBlock(note.body.isEmpty ? L10n.tr("No notes.") : note.body, attributes: bodyAttributes, spacingAfter: 0)
        }
    }
}
