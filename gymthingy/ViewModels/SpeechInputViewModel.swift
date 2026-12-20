import AVFoundation
import Foundation
import Observation
import Speech

enum SpeechState {
    case idle, preparing, listening, denied, unsupported
}

// Turns the microphone into text on the device.
@Observable
class SpeechInputViewModel {
    var state: SpeechState = .idle
    var transcript = ""
    var isFinishing = false
    // Text already in the field when dictation starts.
    var baseText = ""
    // Base text plus what was heard; the view shows this in the field.
    var mergedText: String { baseText.isEmpty ? transcript : baseText + " " + transcript }

    private var observers: [NSObjectProtocol] = []

    private var engine: AVAudioEngine?
    private var analyzer: SpeechAnalyzer?
    private var inputStream: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsToken = 0
    private var resultsTask: Task<Void, Never>?

    func toggle() async {
        if state == .listening {
            stop()
            return
        }
        if state == .preparing { return }

        // Preparing is set first so stop() can cancel while we wait below.
        state = .preparing
        let micAllowed = await AVAudioApplication.requestRecordPermission()
        if state != .preparing { return }
        if !micAllowed {
            state = .denied
            return
        }

        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) else {
            if state == .preparing { state = .unsupported }
            return
        }
        if state != .preparing { return }

        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: []
        )

        do {
            if await AssetInventory.status(forModules: [transcriber]) != .installed {
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                    try await request.downloadAndInstall()
                }
            }
            if state != .preparing { return }
            try await startListening(with: transcriber)
        } catch {
            if state == .preparing { state = .idle }
        }
    }

    // discardLateText: true drops words still being finalized (send / new chat).
    func stop(discardLateText: Bool = false) {
        let wasListening = state == .listening
        state = .idle
        if discardLateText {
            resultsTask?.cancel()
            resultsToken += 1
            isFinishing = false
            transcript = ""
        }
        guard wasListening else { return }
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        inputStream?.finish()
        inputStream = nil
        let oldAnalyzer = analyzer
        analyzer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if discardLateText {
            Task { await oldAnalyzer?.cancelAndFinishNow() }
        } else {
            isFinishing = true
            let oldResults = resultsTask
            Task {
                try? await oldAnalyzer?.finalizeAndFinishThroughEndOfInput()
                await oldResults?.value
                if oldResults?.isCancelled == false {
                    DispatchQueue.main.async { self.isFinishing = false }
                }
            }
        }
    }

    private func startListening(with transcriber: SpeechTranscriber) async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement)
        try session.setActive(true)

        let engine = AVAudioEngine()
        let micFormat = engine.inputNode.outputFormat(forBus: 0)

        if micFormat.sampleRate <= 0 {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            state = .idle
            return
        }
        let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber], considering: micFormat) ?? micFormat
        let converter = AVAudioConverter(from: micFormat, to: analyzerFormat)

        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.start(inputSequence: stream)
        if state != .preparing {
            continuation.finish()
            await analyzer.cancelAndFinishNow()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            return
        }

        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: micFormat) { buffer, _ in
            guard let converter else {
                continuation.yield(AnalyzerInput(buffer: buffer))
                return
            }
            let ratio = analyzerFormat.sampleRate / micFormat.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1
            guard let converted = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: capacity) else { return }
            var handedOver = false
            _ = converter.convert(to: converted, error: nil) { _, status in
                if handedOver {
                    status.pointee = .noDataNow
                    return nil
                }
                handedOver = true
                status.pointee = .haveData
                return buffer
            }
            continuation.yield(AnalyzerInput(buffer: converted))
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            continuation.finish()
            await analyzer.cancelAndFinishNow()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }

        resultsTask?.cancel()
        isFinishing = false
        self.engine = engine
        self.analyzer = analyzer
        self.inputStream = continuation
        transcript = ""
        state = .listening
        observers = [
            AVAudioSession.interruptionNotification,
            .AVAudioEngineConfigurationChange
        ].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.stop()
            }
        }

        resultsToken += 1
        let token = resultsToken
        resultsTask = Task {
            var finishedText = ""
            do {
                for try await result in transcriber.results {
                    if Task.isCancelled { break }
                    let text = String(result.text.characters)
                    if result.isFinal {
                        finishedText += text
                        let done = finishedText
                        DispatchQueue.main.async { if token == self.resultsToken { self.transcript = done } }
                    } else {
                        let live = finishedText + text
                        DispatchQueue.main.async { if token == self.resultsToken { self.transcript = live } }
                    }
                }
            } catch {}
        }
    }
}
