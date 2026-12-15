import AVFoundation

/// 영상 전용 MP4와 음성 전용 m4a를 다시 인코딩하지 않고 하나의 MP4로 합친다(AVFoundation, ffmpeg 불필요).
enum Merger {
    struct MergeError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func merge(video: URL, audio: URL, output: URL) async throws {
        let v = AVURLAsset(url: video), a = AVURLAsset(url: audio)
        guard let vt = try await v.loadTracks(withMediaType: .video).first,
              let at = try await a.loadTracks(withMediaType: .audio).first else {
            throw MergeError(message: "영상 또는 음성 트랙을 찾을 수 없습니다")
        }
        let vdur = try await v.load(.duration), adur = try await a.load(.duration)
        let comp = AVMutableComposition()
        guard let ctv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let cta = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw MergeError(message: "합치기 준비에 실패했습니다")
        }
        try ctv.insertTimeRange(CMTimeRange(start: .zero, duration: vdur), of: vt, at: .zero)
        try cta.insertTimeRange(CMTimeRange(start: .zero, duration: min(adur, vdur)), of: at, at: .zero)
        ctv.preferredTransform = try await vt.load(.preferredTransform)

        try? FileManager.default.removeItem(at: output)
        guard let ex = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else {
            throw MergeError(message: "내보내기 세션을 만들 수 없습니다")
        }
        ex.outputURL = output
        ex.outputFileType = .mp4
        ex.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in ex.exportAsynchronously { c.resume() } }
        guard ex.status == .completed else {
            throw MergeError(message: "합치기 실패: \(ex.error?.localizedDescription ?? "알 수 없는 오류")")
        }
    }
}
