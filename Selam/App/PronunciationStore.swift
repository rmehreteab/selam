import AVFoundation
import Observation

/// Plays native-speaker recordings of phrases.
///
/// iOS has no Tigrinya (or Amharic) voice, and a synthetic voice guessing from the spelling would
/// teach the wrong sounds: the ejectives (ቀ ጠ ጸ) and throat sounds (ሐ ዐ) that make Tigrinya
/// Tigrinya. So, like the phrase bank, the app only plays audio a person produced:
///  1. clips bundled with the app (`Resources/Audio/<phrase id>.m4a`), reviewed like the bank
///  2. clips recorded on this phone in Me → Pronunciations, e.g. by a parent or grandparent
@MainActor @Observable
final class PronunciationStore: NSObject, AVAudioPlayerDelegate {
    private(set) var playingId: String?
    private(set) var recordingId: String?
    private(set) var recordedIds: Set<String> = []
    private(set) var micDenied = false

    private var player: AVAudioPlayer?
    private var recorder: AVAudioRecorder?

    override init() {
        super.init()
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        recordedIds = Set(((try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path)) ?? [])
            .filter { $0.hasSuffix(".m4a") }
            .map { String($0.dropLast(4)) })
    }

    static var folder: URL {
        URL.documentsDirectory.appendingPathComponent("Pronunciations", isDirectory: true)
    }

    func recordingURL(_ id: String) -> URL { Self.folder.appendingPathComponent("\(id).m4a") }

    func bundledURL(_ id: String) -> URL? {
        Bundle.main.url(forResource: id, withExtension: "m4a", subdirectory: "Audio")
            ?? Bundle.main.url(forResource: id, withExtension: "m4a")
    }

    func isBundled(_ id: String) -> Bool { bundledURL(id) != nil }
    func hasAudio(_ id: String) -> Bool { isBundled(id) || recordedIds.contains(id) }

    /// Bundled (reviewed) audio wins over a recording made on this phone.
    private func audioURL(_ id: String) -> URL? {
        bundledURL(id) ?? (recordedIds.contains(id) ? recordingURL(id) : nil)
    }

    // MARK: Playback

    func play(_ id: String) {
        stopRecording()
        player?.stop()
        guard let url = audioURL(id) else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.play()
            player = p
            playingId = id
        } catch {
            playingId = nil
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.playingId = nil }
    }

    // MARK: Recording

    func startRecording(_ id: String) async {
        player?.stop()
        playingId = nil
        guard await AVAudioApplication.requestRecordPermission() else {
            micDenied = true
            return
        }
        micDenied = false
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let r = try AVAudioRecorder(url: recordingURL(id), settings: settings)
            r.record()
            recorder = r
            recordingId = id
        } catch {
            recordingId = nil
        }
    }

    func stopRecording() {
        guard let recorder, let id = recordingId else { return }
        recorder.stop()
        self.recorder = nil
        recordingId = nil
        recordedIds.insert(id)
    }

    func deleteRecording(_ id: String) {
        try? FileManager.default.removeItem(at: recordingURL(id))
        recordedIds.remove(id)
    }

    /// Recordings made on this phone, to share and add to the app's Resources/Audio folder.
    var recordingURLs: [URL] { recordedIds.sorted().map(recordingURL) }
}
