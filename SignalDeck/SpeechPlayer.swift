//
//  SpeechPlayer.swift
//  SignalDeck
//
//  Native on-device speech playback shared by article and document readers.
//

import AVFoundation
import SwiftUI
import Combine

enum SignalDeckTheme: String, CaseIterable, Identifiable {
    case signalOrange
    case midnight
    case ocean
    case emerald
    case violet
    case rose

    var id: String { rawValue }

    var title: String {
        switch self {
        case .signalOrange: "Signal Orange"
        case .midnight: "Midnight"
        case .ocean: "Ocean"
        case .emerald: "Emerald"
        case .violet: "Violet"
        case .rose: "Rose"
        }
    }

    var subtitle: String {
        switch self {
        case .signalOrange: "The original SignalDeck look"
        case .midnight: "Quiet graphite with an electric blue accent"
        case .ocean: "Cool blue with a crisp editorial feel"
        case .emerald: "Calm green for focused reading"
        case .violet: "A rich, modern purple"
        case .rose: "Warm coral with a softer edge"
        }
    }

    var accent: Color {
        switch self {
        case .signalOrange: Color(red: 1.0, green: 0.38, blue: 0.20)
        case .midnight: Color(red: 0.38, green: 0.66, blue: 1.0)
        case .ocean: Color(red: 0.12, green: 0.56, blue: 0.96)
        case .emerald: Color(red: 0.12, green: 0.68, blue: 0.48)
        case .violet: Color(red: 0.60, green: 0.43, blue: 0.96)
        case .rose: Color(red: 0.94, green: 0.35, blue: 0.48)
        }
    }

    var deep: Color {
        switch self {
        case .signalOrange, .rose: Color(red: 0.16, green: 0.075, blue: 0.09)
        case .midnight: Color(red: 0.035, green: 0.055, blue: 0.10)
        case .ocean: Color(red: 0.035, green: 0.09, blue: 0.16)
        case .emerald: Color(red: 0.035, green: 0.11, blue: 0.085)
        case .violet: Color(red: 0.085, green: 0.055, blue: 0.15)
        }
    }
}

enum SignalDeckPalette {
    static var selectedTheme: SignalDeckTheme {
        SignalDeckTheme(rawValue: UserDefaults.standard.string(forKey: "sd_theme") ?? "") ?? .signalOrange
    }

    static var accent: Color { selectedTheme.accent }
    static var midnight: Color { selectedTheme.deep }
}

struct SignalDeckBrandMark: View {
    var size: CGFloat = 54

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(LinearGradient(
                    colors: [SignalDeckPalette.midnight, Color(red: 0.12, green: 0.17, blue: 0.25)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            Circle()
                .stroke(SignalDeckPalette.accent.opacity(0.35), lineWidth: size * 0.045)
                .frame(width: size * 0.76, height: size * 0.76)
            Circle()
                .trim(from: 0.08, to: 0.92)
                .stroke(SignalDeckPalette.accent, style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size * 0.76, height: size * 0.76)
            Image(systemName: "waveform")
                .font(.system(size: size * 0.34, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("SignalDeck")
    }
}

@MainActor
final class SpeechPlayer: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var isSpeaking = false
    @Published private(set) var isPaused = false
    @Published private(set) var currentWordRange: NSRange?
    @Published var rate: Float = AVSpeechUtteranceDefaultSpeechRate
    @Published var voiceIdentifier = ""

    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
        let preferredLanguage = Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
        voiceIdentifier = AVSpeechSynthesisVoice(language: preferredLanguage)?.identifier ?? ""
    }

    var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().sorted {
            if $0.language == $1.language { return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return $0.language.localizedCaseInsensitiveCompare($1.language) == .orderedAscending
        }
    }

    func speak(_ text: String) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        synthesizer.stopSpeaking(at: .immediate)
        currentWordRange = nil

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // Speech can still proceed if an audio-session override is unavailable.
        }

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        utterance.voice = voices.first(where: { $0.identifier == voiceIdentifier })
            ?? AVSpeechSynthesisVoice(language: Locale.current.identifier.replacingOccurrences(of: "_", with: "-"))
        utterance.prefersAssistiveTechnologySettings = true
        synthesizer.speak(utterance)
        isPaused = false
    }

    func pauseOrResume() {
        if synthesizer.isSpeaking && !synthesizer.isPaused {
            synthesizer.pauseSpeaking(at: .word)
            isPaused = true
        } else if synthesizer.isPaused {
            synthesizer.continueSpeaking()
            isPaused = false
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        isPaused = false
        currentWordRange = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.isSpeaking = true }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.isPaused = true }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.isPaused = false }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
            self?.isPaused = false
            self?.currentWordRange = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
            self?.isPaused = false
            self?.currentWordRange = nil
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in self?.currentWordRange = characterRange }
    }
}

struct SpeechPlayerPanel: View {
    let title: String
    let subtitle: String
    let text: String

    @StateObject private var player = SpeechPlayer()

    private var highlightedText: AttributedString {
        var result = AttributedString(text)
        if let range = player.currentWordRange,
           let stringRange = Range(range, in: text),
           let attributedRange = Range(stringRange, in: result) {
            result[attributedRange].backgroundColor = SignalDeckPalette.accent.opacity(0.28)
            result[attributedRange].foregroundColor = Color.primary
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                Text(highlightedText)
                    .font(.body)
                    .lineSpacing(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(16)
            }
            .frame(minHeight: 180, maxHeight: 340)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Playback speed", systemImage: "speedometer")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(String(format: "%.2g×", Double(player.rate / AVSpeechUtteranceDefaultSpeechRate)))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Slider(value: $player.rate, in: 0.25...0.65)
                    .tint(SignalDeckPalette.accent)

                HStack {
                    Label("Voice", systemImage: "waveform")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Picker("Voice", selection: $player.voiceIdentifier) {
                        ForEach(player.voices, id: \.identifier) { voice in
                            Text("\(voice.name) · \(voice.language)").tag(voice.identifier)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 210, alignment: .trailing)
                }
            }

            HStack(spacing: 14) {
                Button {
                    if player.isSpeaking || player.isPaused {
                        player.pauseOrResume()
                    } else {
                        player.speak(text)
                    }
                } label: {
                    Label(
                        player.isPaused ? "Resume" : (player.isSpeaking ? "Pause" : "Listen"),
                        systemImage: player.isPaused ? "play.fill" : (player.isSpeaking ? "pause.fill" : "play.fill")
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                }
                .buttonStyle(.borderedProminent)
                .tint(SignalDeckPalette.accent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    player.stop()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.headline)
                        .frame(width: 50, height: 48)
                }
                .buttonStyle(.bordered)
                .disabled(!player.isSpeaking && !player.isPaused)
                .accessibilityLabel("Stop listening")
            }

            HStack(spacing: 7) {
                Image(systemName: "iphone")
                Text("Speech is generated on this device. Your text is not sent to a speech service.")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onDisappear { player.stop() }
    }
}
