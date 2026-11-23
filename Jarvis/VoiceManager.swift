import AVFAudio
import Combine
import Speech

@MainActor
final class VoiceManager: ObservableObject {
    @Published private(set) var transcript = ""
    @Published private(set) var isRecording = false
    @Published private(set) var errorMessage: String?
    @Published var speaksReplies = true

    private lazy var audioEngine = AVAudioEngine()
    private lazy var speechSynthesizer = AVSpeechSynthesizer()
    private lazy var speechRecognizer = SFSpeechRecognizer(locale: Locale.current)
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var onFinalTranscript: ((String) -> Void)?

    func startRecording(onFinalTranscript: @escaping (String) -> Void) async {
        guard !isRecording else { return }

        errorMessage = nil
        transcript = ""

        let speechAuthorized = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
        guard speechAuthorized else {
            errorMessage = "Allow Speech Recognition in Settings to use voice input."
            return
        }

        guard await AVAudioApplication.requestRecordPermission() else {
            errorMessage = "Allow microphone access in Settings to use voice input."
            return
        }

        guard let speechRecognizer, speechRecognizer.isAvailable else {
            errorMessage = "Speech recognition is unavailable right now."
            return
        }

        self.onFinalTranscript = onFinalTranscript
        recognitionTask?.cancel()
        recognitionTask = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = speechRecognizer.supportsOnDeviceRecognition
        recognitionRequest = request

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try audioSession.setActive(true)

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
                request.append(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }

                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                        if result.isFinal {
                            self.finishRecognition(with: self.transcript)
                        }
                    }

                    if let error, !self.transcript.isEmpty {
                        self.finishRecognition(with: self.transcript)
                    } else if error != nil {
                        self.errorMessage = "I couldn’t hear that clearly. Please try again."
                        self.finishRecognition(with: "")
                    }
                }
            }
        } catch {
            stopAudioCapture()
            errorMessage = "I couldn’t start the microphone. Please try again."
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
    }

    func cancelRecording() {
        isRecording = false
        onFinalTranscript = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        transcript = ""
        stopAudioCapture()
    }

    func speak(_ text: String) {
        guard speaksReplies, !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier)
        speechSynthesizer.speak(utterance)
    }

    func stopSpeaking() {
        speechSynthesizer.stopSpeaking(at: .immediate)
    }

    private func finishRecognition(with text: String) {
        guard onFinalTranscript != nil || isRecording else { return }
        isRecording = false
        stopAudioCapture()
        let callback = onFinalTranscript
        onFinalTranscript = nil

        let cleanedTranscript = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanedTranscript.isEmpty {
            callback?(cleanedTranscript)
        }
    }

    private func stopAudioCapture() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // Audio capture has stopped; the system can deactivate the session later.
        }
    }
}
