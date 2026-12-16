import AVFoundation

/// 영상 전용 MP4와 음성 전용 m4a를 다시 인코딩하지 않고 하나의 MP4로 합친다(AVFoundation, ffmpeg 불필요).
enum Merger {
    struct MergeError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// YouTube의 조각난(fragmented) mp4를 AVFoundation이 읽으면 끝에 시간이 잘못된 가짜 샘플(nan, 실제의 2배 지점)이
    /// 붙어서 `asset.duration`이 실제의 2배가 된다. 이 값으로 합치면 파일 길이는 2배인데 음성은 절반 지점에서 끝난다.
    /// 그래서 길이가 있는 정상 샘플의 (시작+길이) 최댓값을 실제 길이로 쓴다. 압축 데이터만 읽고 디코딩하지 않는다.
    static func realDuration(of track: AVAssetTrack, in asset: AVAsset) async throws -> CMTime {
        let declared = try await asset.load(.duration)
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        out.alwaysCopiesSampleData = false
        reader.add(out)
        guard reader.startReading() else { return declared }
        var end = CMTime.zero
        while let buf = out.copyNextSampleBuffer() {
            let pts = CMSampleBufferGetPresentationTimeStamp(buf), dur = CMSampleBufferGetDuration(buf)
            guard pts.isNumeric, dur.isNumeric, dur > .zero else { continue }
            end = max(end, pts + dur)
        }
        guard end > .zero else { return declared }
        return min(end, declared)
    }

    static func merge(video: URL, audio: URL, output: URL) async throws {
        let v = AVURLAsset(url: video), a = AVURLAsset(url: audio)
        guard let vt = try await v.loadTracks(withMediaType: .video).first,
              let at = try await a.loadTracks(withMediaType: .audio).first else {
            throw MergeError(message: "영상 또는 음성 트랙을 찾을 수 없습니다")
        }
        // asset.duration은 믿을 수 없다(아래 realDuration 설명). 실제 샘플 시간으로 길이를 구한다.
        let vdur = try await realDuration(of: vt, in: v), adur = try await realDuration(of: at, in: a)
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
