import Foundation
import AVFoundation
import UserNotifications

/// Keeps LocSign alive in the background **only while an active iOS 27 pairing session is waiting**,
/// so iOS does not freeze `idevice`'s `pairable_host_accept` socket when the user switches to
/// **Settings → Privacy & Security → Developer Mode**.
///
/// Also delivers a high-priority local notification banner with the **real 6-digit PIN**
/// the instant `idevice` emits it, so the user can read the code right over Settings.
@MainActor
public final class PairingKeepAlive {
    private var audioPlayer: AVAudioPlayer?
    private var isActive = false

    public init() {}

    public func requestNotificationPermission() async {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    public func start() {
        guard !isActive else { return }
        isActive = true

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let wavData = Self.makeSilentWAV(durationSeconds: 1.0, sampleRate: 8000)
            let player = try AVAudioPlayer(data: wavData)
            player.numberOfLoops = -1
            player.volume = 0.0
            player.prepareToPlay()
            player.play()
            audioPlayer = player
        } catch {
            // Keep-alive is best effort; pairing still runs if user stays in foreground / Split View.
        }
    }

    public func stop() {
        guard isActive else { return }
        isActive = false
        audioPlayer?.stop()
        audioPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Posts a local notification banner showing the real 6-digit PIN over iOS Settings.
    public func postPINNotification(pin: String, language: AppLanguage) {
        let content = UNMutableNotificationContent()
        content.title = language == .vietnamese ? "Mã ghép nối LocSign" : "LocSign Pairing PIN"
        content.body = language == .vietnamese
            ? "Nhập mã 6 số này vào Cài đặt iOS: \(pin)"
            : "Enter this 6-digit PIN in iOS Settings: \(pin)"
        content.sound = .default
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        let request = UNNotificationRequest(
            identifier: "com.wstudio.locsign.pairing.pin",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    public func postPairedNotification(deviceName: String, language: AppLanguage) {
        let content = UNMutableNotificationContent()
        content.title = language == .vietnamese ? "Ghép nối thành công!" : "Pairing Complete!"
        content.body = language == .vietnamese
            ? "Đã lưu file ghép nối với \(deviceName) vào Keychain."
            : "Saved RpPairingFile for \(deviceName) securely in Keychain."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "com.wstudio.locsign.pairing.done",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    /// Generates a tiny in-memory silent PCM WAV buffer (zero bundled audio files).
    private static func makeSilentWAV(durationSeconds: Double, sampleRate: Int) -> Data {
        let numSamples = Int(durationSeconds * Double(sampleRate))
        let dataSize = numSamples * 2 // 16-bit mono
        var data = Data()
        data.reserveCapacity(44 + dataSize)

        func appendUInt32LE(_ v: UInt32) {
            var le = v.littleEndian
            data.append(Data(bytes: &le, count: 4))
        }
        func appendUInt16LE(_ v: UInt16) {
            var le = v.littleEndian
            data.append(Data(bytes: &le, count: 2))
        }

        data.append(contentsOf: Array("RIFF".utf8))
        appendUInt32LE(UInt32(36 + dataSize))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        appendUInt32LE(16) // PCM chunk size
        appendUInt16LE(1)  // PCM format
        appendUInt16LE(1)  // mono
        appendUInt32LE(UInt32(sampleRate))
        appendUInt32LE(UInt32(sampleRate * 2)) // byte rate
        appendUInt16LE(2)  // block align
        appendUInt16LE(16) // bits per sample
        data.append(contentsOf: Array("data".utf8))
        appendUInt32LE(UInt32(dataSize))
        data.append(Data(count: dataSize))
        return data
    }
}
