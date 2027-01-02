import AVFoundation
import Flutter
import Speech

/// Native iOS bridge for 100% offline audio recording, playback, live mic level
/// metering, and on-device Speech Recognition (`requiresOnDeviceRecognition`).
final class SpeakingBridge: NSObject, AVAudioPlayerDelegate {
  static let channelName = "com.quarnstudio.vien/speaking"

  private let channel: FlutterMethodChannel
  private let recordingURL: URL

  private var audioRecorder: AVAudioRecorder?
  private var audioPlayer: AVAudioPlayer?
  private var meterTimer: Timer?

  private let audioEngine = AVAudioEngine()
  private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
  private var recognitionTask: SFSpeechRecognitionTask?
  private var speechRecognizer: SFSpeechRecognizer?
  private var listeningSessionId: Int = 0
  private var lastRmsEmitTime: TimeInterval = 0
  private var latestTranscript: String = ""
  private var isStoppingListening: Bool = false

  init(messenger: FlutterBinaryMessenger) {
    self.channel = FlutterMethodChannel(
      name: SpeakingBridge.channelName,
      binaryMessenger: messenger
    )
    self.recordingURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("shadowing_rec.m4a")
    super.init()

    self.channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getCapabilities":
      let hasMic = AVAudioSession.sharedInstance().recordPermission == .granted
      let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
      let canRecognize = recognizer?.supportsOnDeviceRecognition ?? false
      result([
        "canRecord": true,
        "canRecognize": canRecognize,
        "hasPermission": hasMic,
      ])

    case "requestMicPermission":
      requestPermissions(result: result)

    case "startRecording":
      startRecording(result: result)

    case "stopRecording":
      stopRecording(result: result)

    case "playRecording":
      playRecording(result: result)

    case "stopPlayback":
      stopPlaybackInternal()
      result(nil)

    case "startListening":
      let args = call.arguments as? [String: Any]
      let locale = args?["locale"] as? String ?? "en-US"
      startListening(localeId: locale, result: result)

    case "stopListening":
      stopListeningInternal(emitFinalIfNeeded: true)
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func requestPermissions(result: @escaping FlutterResult) {
    AVAudioSession.sharedInstance().requestRecordPermission { micGranted in
      guard micGranted else {
        DispatchQueue.main.async { result(false) }
        return
      }
      if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
        SFSpeechRecognizer.requestAuthorization { _ in
          DispatchQueue.main.async { result(true) }
        }
      } else {
        DispatchQueue.main.async { result(true) }
      }
    }
  }

  private func startRecording(result: @escaping FlutterResult) {
    guard AVAudioSession.sharedInstance().recordPermission == .granted else {
      result(FlutterError(code: "PERMISSION_DENIED", message: "Microphone permission required", details: nil))
      return
    }

    stopPlaybackInternal()
    stopListeningInternal(emitFinalIfNeeded: false)
    releaseRecorder()

    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playAndRecord,
        mode: .default,
        options: [.defaultToSpeaker, .allowBluetooth]
      )
      try session.setActive(true)

      let settings: [String: Any] = [
        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
        AVSampleRateKey: 44100.0,
        AVNumberOfChannelsKey: 1,
        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
      ]

      let recorder = try AVAudioRecorder(url: recordingURL, settings: settings)
      recorder.isMeteringEnabled = true
      recorder.prepareToRecord()
      recorder.record()
      audioRecorder = recorder
      startMeterPolling()
      result(recordingURL.path)
    } catch {
      releaseRecorder()
      result(FlutterError(code: "RECORD_ERROR", message: error.localizedDescription, details: nil))
    }
  }

  private func stopRecording(result: @escaping FlutterResult) {
    audioRecorder?.stop()
    releaseRecorder()
    let exists = FileManager.default.fileExists(atPath: recordingURL.path)
    let size = (try? FileManager.default.attributesOfItem(atPath: recordingURL.path)[.size] as? NSNumber)?.intValue ?? 0
    result(exists && size > 0)
  }

  private func playRecording(result: @escaping FlutterResult) {
    guard FileManager.default.fileExists(atPath: recordingURL.path) else {
      result(FlutterError(code: "NO_RECORDING", message: "No recorded audio file found", details: nil))
      return
    }
    stopPlaybackInternal()
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
      try session.setActive(true)

      let player = try AVAudioPlayer(contentsOf: recordingURL)
      player.delegate = self
      player.prepareToPlay()
      player.play()
      audioPlayer = player
      result(nil)
    } catch {
      stopPlaybackInternal()
      result(FlutterError(code: "PLAY_ERROR", message: error.localizedDescription, details: nil))
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    stopPlaybackInternal()
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onPlaybackComplete", arguments: nil)
    }
  }

  private func startListening(localeId: String, result: @escaping FlutterResult) {
    guard AVAudioSession.sharedInstance().recordPermission == .granted else {
      result(FlutterError(code: "PERMISSION_DENIED", message: "Microphone permission required", details: nil))
      return
    }
    guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
      result(FlutterError(code: "STT_PERMISSION_DENIED", message: "Speech recognition permission required", details: nil))
      return
    }

    stopPlaybackInternal()
    releaseRecorder()
    stopListeningInternal(emitFinalIfNeeded: false)

    let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeId))
      ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    guard let activeRecognizer = recognizer,
          activeRecognizer.isAvailable,
          activeRecognizer.supportsOnDeviceRecognition else {
      result(FlutterError(code: "STT_UNAVAILABLE", message: "On-device speech recognition unavailable", details: nil))
      return
    }

    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playAndRecord,
        mode: .measurement,
        options: [.duckOthers, .defaultToSpeaker, .allowBluetooth]
      )
      try session.setActive(true, options: .notifyOthersOnDeactivation)

      let request = SFSpeechAudioBufferRecognitionRequest()
      request.shouldReportPartialResults = true
      request.requiresOnDeviceRecognition = true
      recognitionRequest = request
      speechRecognizer = activeRecognizer
      latestTranscript = ""
      isStoppingListening = false

      let inputNode = audioEngine.inputNode
      let recordingFormat = inputNode.outputFormat(forBus: 0)
      guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
        stopListeningInternal(emitFinalIfNeeded: false)
        result(FlutterError(code: "AUDIO_FORMAT_ERROR", message: "Invalid audio input format", details: nil))
        return
      }
      listeningSessionId += 1
      let activeSessionId = listeningSessionId

      inputNode.removeTap(onBus: 0)
      inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
        self?.recognitionRequest?.append(buffer)
        self?.emitBufferMicLevel(buffer: buffer)
      }

      audioEngine.prepare()
      try audioEngine.start()

      recognitionTask = activeRecognizer.recognitionTask(with: request) { [weak self] recResult, error in
        let text = recResult?.bestTranscription.formattedString
        let isFinal = recResult?.isFinal ?? false
        let errorCode = error.map { String(($0 as NSError).code) }
        DispatchQueue.main.async {
          guard let self = self, self.listeningSessionId == activeSessionId else { return }
          if let text = text {
            self.latestTranscript = text
            if isFinal {
              self.stopListeningInternal(emitFinalIfNeeded: false)
              self.channel.invokeMethod("onSpeechResult", arguments: text)
              return
            } else if !text.isEmpty {
              self.channel.invokeMethod("onSpeechPartial", arguments: text)
            }
          }
          if let errorCode = errorCode {
            let wasStopping = self.isStoppingListening
            let fallbackText = self.latestTranscript
            self.stopListeningInternal(emitFinalIfNeeded: false)
            if wasStopping && !fallbackText.isEmpty {
              self.channel.invokeMethod("onSpeechResult", arguments: fallbackText)
            } else {
              self.channel.invokeMethod("onSpeechError", arguments: errorCode)
            }
          }
        }
      }

      result(nil)
    } catch {
      stopListeningInternal(emitFinalIfNeeded: false)
      result(FlutterError(code: "STT_ERROR", message: error.localizedDescription, details: nil))
    }
  }

  private func emitBufferMicLevel(buffer: AVAudioPCMBuffer) {
    let now = Date().timeIntervalSince1970
    guard now - lastRmsEmitTime >= 0.08 else { return }
    guard let channelData = buffer.floatChannelData?[0] else { return }
    let frameLength = Int(buffer.frameLength)
    guard frameLength > 0 else { return }

    var sumSquares: Float = 0
    for i in 0..<frameLength {
      let sample = channelData[i]
      sumSquares += sample * sample
    }
    let rms = sqrt(sumSquares / Float(frameLength))
    let db = 20 * log10(max(rms, 1e-6))
    let normalized = min(max((Double(db) + 50.0) / 50.0, 0.0), 1.0)
    lastRmsEmitTime = now
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onMicLevel", arguments: normalized)
    }
  }

  private func startMeterPolling() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.stopMeterPolling()
      self.meterTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
        guard let self = self, let recorder = self.audioRecorder, recorder.isRecording else { return }
        recorder.updateMeters()
        let power = recorder.averagePower(forChannel: 0)
        let normalized = min(max((Double(power) + 50.0) / 50.0, 0.0), 1.0)
        self.channel.invokeMethod("onMicLevel", arguments: normalized)
      }
    }
  }

  private func stopMeterPolling() {
    meterTimer?.invalidate()
    meterTimer = nil
  }

  private func releaseRecorder() {
    stopMeterPolling()
    audioRecorder = nil
  }

  private func stopPlaybackInternal() {
    audioPlayer?.stop()
    audioPlayer = nil
  }

  private func stopListeningInternal(emitFinalIfNeeded: Bool) {
    isStoppingListening = emitFinalIfNeeded
    if audioEngine.isRunning {
      audioEngine.stop()
      audioEngine.inputNode.removeTap(onBus: 0)
    }
    recognitionRequest?.endAudio()
    recognitionRequest = nil
    if !emitFinalIfNeeded {
      recognitionTask?.cancel()
      recognitionTask = nil
    }
  }

  deinit {
    releaseRecorder()
    stopPlaybackInternal()
    stopListeningInternal(emitFinalIfNeeded: false)
    channel.setMethodCallHandler(nil)
  }
}
