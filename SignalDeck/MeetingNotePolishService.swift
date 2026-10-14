import Foundation
import FirebaseAI

struct MeetingNotePolishResult: Codable, Identifiable, Equatable {
    let titleSuggestion: String
    let takeaway: String
    let followUp: String
    let polishedBody: String

    var id: String {
        [titleSuggestion, takeaway, followUp, polishedBody].joined(separator: "|")
    }
}

enum MeetingNotePolishServiceError: LocalizedError {
    case missingInput
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingInput:
            return "Add a few meeting details before asking AI to polish the note."
        case .invalidResponse:
            return "The AI response could not be read. Please try again."
        }
    }
}

@MainActor
final class MeetingNotePolishService {
    static let shared = MeetingNotePolishService()

    private let model = FirebaseAI.firebaseAI().generativeModel(
        modelName: "gemini-2.0-flash",
        generationConfig: GenerationConfig(
            temperature: 0.3,
            responseMIMEType: "application/json",
            responseSchema: Schema.object(
                properties: [
                    "titleSuggestion": .string(),
                    "takeaway": .string(),
                    "followUp": .string(),
                    "polishedBody": .string(),
                ]
            )
        )
    )

    func polish(_ note: MeetingNote) async throws -> MeetingNotePolishResult {
        let source = sourceText(for: note)
        guard !source.isEmpty else {
            throw MeetingNotePolishServiceError.missingInput
        }

        let prompt = """
        You are polishing a reporter's meeting note for a local news app.

        Rules:
        - Only use facts already present in the note.
        - Do not invent names, dates, quotes, actions, votes, or outcomes.
        - If a field is unclear or unsupported, return an empty string for that field.
        - Preserve uncertainty instead of filling gaps.
        - Keep the tone factual, concise, and newsroom-ready.
        - "polishedBody" should keep the original note's substance but improve structure, grammar, and readability.
        - "takeaway" should be one short sentence.
        - "followUp" should be one short sentence or empty if no follow-up is supported.
        - "titleSuggestion" should be short and specific, but only if supported by the note.

        Return valid JSON that matches the schema.

        Meeting note input:
        \(source)
        """

        let response = try await model.generateContent(prompt)
        guard let text = response.text,
              let data = text.data(using: .utf8) else {
            throw MeetingNotePolishServiceError.invalidResponse
        }

        do {
            return try JSONDecoder().decode(MeetingNotePolishResult.self, from: data)
        } catch {
            throw MeetingNotePolishServiceError.invalidResponse
        }
    }

    private func sourceText(for note: MeetingNote) -> String {
        func clean(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let parts: [String] = [
            "Meeting type: \(note.meetingType.localizedTitle)",
            clean(note.title).isEmpty ? "" : "Title: \(clean(note.title))",
            "Status: \(note.status.localizedTitle)",
            "Date: \(note.date.formatted(date: .abbreviated, time: .shortened))",
            clean(note.location).isEmpty ? "" : "Location: \(clean(note.location))",
            clean(note.takeaway).isEmpty ? "" : "Current takeaway: \(clean(note.takeaway))",
            clean(note.followUp).isEmpty ? "" : "Current follow-up: \(clean(note.followUp))",
            clean(note.body).isEmpty ? "" : "Body:\n\(clean(note.body))",
        ]

        return parts
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }
}
