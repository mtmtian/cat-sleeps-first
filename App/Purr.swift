import AVFAudio
import Observation
import OSLog

@Observable @MainActor
final class Purr: NSObject, AVAudioPlayerDelegate {
    private(set) var isPlaying = false
    private(set) var errorMessage: String?
    private var player: AVAudioPlayer?
    private var started = ContinuousClock.now
    private let session = AVAudioSession.sharedInstance()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SleepCat", category: "Purr")

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interruption), name: AVAudioSession.interruptionNotification, object: session)
        center.addObserver(self, selector: #selector(routeChange), name: AVAudioSession.routeChangeNotification, object: session)
    }

    func play() {
        guard player == nil else { return }
        errorMessage = nil
        do {
            guard let url = Bundle.main.url(forResource: "purr", withExtension: "m4a") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let track = try AVAudioPlayer(contentsOf: url)
            #if targetEnvironment(simulator)
            // Keep real playback timing without sending sound to the Mac.
            track.volume = 0
            #endif
            track.numberOfLoops = 0
            track.delegate = self
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            player = track
            started = .now
            guard track.play() else { throw CocoaError(.fileReadUnknown) }
            isPlaying = true
            trace("start duration=\(track.duration) loops=\(track.numberOfLoops) playing=\(track.isPlaying) volume=\(track.volume)")
        } catch {
            errorMessage = "呼噜声没能播放，请稍后再试。"
            stop()
        }
    }

    func stop() {
        player?.stop()
        releaseSession()
    }

    private func releaseSession() {
        player = nil
        isPlaying = false
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            logger.error("Could not deactivate playback session")
        }
    }

    // Interruption and route notifications may arrive off the main queue.
    @objc nonisolated private func interruption(_ note: Notification) {
        guard note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ==
                AVAudioSession.InterruptionType.began.rawValue else { return }
        Task { @MainActor in self.stopIfPlaying() }
    }

    @objc nonisolated private func routeChange(_ note: Notification) {
        guard note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ==
                AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor in self.stopIfPlaying() }
    }

    private func stopIfPlaying() {
        if isPlaying { stop() }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ track: AVAudioPlayer, successfully flag: Bool) {
        let identity = ObjectIdentifier(track)
        Task { @MainActor in
            guard let player, ObjectIdentifier(player) == identity else { return }
            trace("audioPlayerDidFinishPlaying success=\(flag) playing=\(player.isPlaying) elapsed=\(started.duration(to: .now))")
            if !flag { errorMessage = "呼噜声中断了，可以重新播放。" }
            releaseSession()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ track: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(track, successfully: false)
    }

    private func trace(_ event: String) {
        logger.notice("\(event, privacy: .public)")
        #if DEBUG && targetEnvironment(simulator)
        let file = URL.documentsDirectory.appending(path: "playback.log")
        let line = "\(Date.now.ISO8601Format()) \(event)\n"
        let previous = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        do {
            try (previous + line).write(to: file, atomically: true, encoding: .utf8)
        } catch {
            logger.error("Simulator trace could not be saved")
        }
        #endif
    }
}
