import Foundation
import SwiftUI

struct LogEvent: Decodable {
    let k: String; let m: String?; let p: Double?; let speed: String?; let eta: String?
    let paths: [String]?; let i: Int?; let n: Int?; let title: String?; let failed: Int?; let cancelled: Bool?
}

@MainActor
final class Downloader: ObservableObject {
    @Published var running = false
    @Published var progress = 0.0
    @Published var status = ""
    @Published var log: [String] = []
    @Published var finishedFile: URL?
    @Published var stopping = false
    @Published var savedVideos: [URL] = []   // 이번에 저장한 mp4들(음성 추출 대상)
    @Published var converting = false

    private var total = 1, current = 1
    private var saved = 0, failed = 0
    private var folderNote = ""
    private var chain: Task<Void, Never>?   // 영상별 합치기·저장을 순서대로 처리
    private var logPath = ""

    private static let bookmarkKey = "saveFolderBookmark"
    @Published var folderName: String? = Downloader.resolveFolder()?.lastPathComponent

    private static func resolveFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    /// 폴더 선택 창에서 고른 폴더를 북마크로 저장한다(앱을 다시 켜도 유지).
    func setFolder(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        if let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            folderName = url.lastPathComponent
        }
    }

    func clearFolder() {
        UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
        folderName = nil
    }

    /// 선택한 폴더가 있으면 파일을 그곳으로 옮긴다. 실패하면 앱 폴더에 그대로 두고 이유를 로그에 남긴다.
    private func store(_ file: URL) {
        saved += 1
        guard let folder = Self.resolveFolder() else { finishedFile = file; savedVideos.append(file); return }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let dest = folder.appendingPathComponent(file.lastPathComponent)
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: file, to: dest)
            try? FileManager.default.removeItem(at: file)
            folderNote = " - \(folder.lastPathComponent) 폴더에 저장"
            finishedFile = dest; savedVideos.append(dest)
        } catch {
            folderNote = " (선택한 폴더에 저장하지 못해 앱 폴더에 남겼습니다)"
            log.append("폴더 저장 실패: \(error.localizedDescription)")
            finishedFile = file; savedVideos.append(file)
        }
    }

    /// 저장한 mp4들을 LAME으로 MP3로 바꿔 같은 위치에 저장하고, 성공한 mp4는 지운다.
    func convertAudio() {
        guard !running, !converting, !savedVideos.isEmpty else { return }
        converting = true
        let videos = savedVideos
        Task {
            var ok = 0
            var done = Set<URL>()
            for (n, video) in videos.enumerated() {
                status = "MP3 변환 중... (\(n + 1)/\(videos.count))"
                let dir = video.deletingLastPathComponent()
                // 선택한 폴더 안의 파일이면 폴더 접근 권한이 필요하다
                let folder = Self.resolveFolder()
                let scoped = folder?.startAccessingSecurityScopedResource() ?? false
                defer { if scoped { folder?.stopAccessingSecurityScopedResource() } }
                let name = video.deletingPathExtension().lastPathComponent + ".mp3"
                let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
                do {
                    try await Mp3Encoder.encode(from: video, to: tmp)
                    let dest = dir.appendingPathComponent(name)
                    try? FileManager.default.removeItem(at: dest)
                    try FileManager.default.copyItem(at: tmp, to: dest)
                    try? FileManager.default.removeItem(at: tmp)
                    try? FileManager.default.removeItem(at: video)   // mp4는 지우고 mp3만 남긴다
                    finishedFile = dest; ok += 1; done.insert(video)
                } catch {
                    try? FileManager.default.removeItem(at: tmp)
                    log.append("\(name): \(error.localizedDescription) (mp4는 남겨 두었습니다)")
                }
            }
            savedVideos.removeAll { done.contains($0) }
            status = "MP3 변환 완료 (\(videos.count)개 중 \(ok)개, mp4는 삭제)"
            converting = false
        }
    }

    static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    func start(url: String) {
        guard !running, !converting else { return }
        guard url.range(of: #"^https?://\S+$"#, options: .regularExpression) != nil else {
            status = "주소가 올바르지 않습니다"; return
        }
        running = true; stopping = false; progress = 0; log = []; finishedFile = nil; savedVideos = []; status = "준비 중..."
        total = 1; current = 1; saved = 0; failed = 0; folderNote = ""; chain = nil
        logPath = NSTemporaryDirectory() + "yt-run.log"
        FileManager.default.createFile(atPath: logPath, contents: nil)
        try? FileManager.default.removeItem(atPath: logPath + ".cancel")
        let out = Self.docs.path, lp = logPath

        DispatchQueue.global(qos: .userInitiated).async {
            do { try PythonBridge.start() } catch {
                DispatchQueue.main.async { self.status = error.localizedDescription; self.running = false }
                return
            }
            let rc = PythonBridge.run(url: url, outDir: out, logPath: lp)
            if rc != 0 {
                let err = (try? String(contentsOfFile: NSTemporaryDirectory() + "py-stderr.log")) ?? ""
                DispatchQueue.main.async { self.status = "Python 실행 실패"; self.log.append(err); self.running = false }
            }
        }
        Task { await tail(logPath) }
    }

    /// 초기화 버튼: 로그를 지운다. 다운로드 중이 아니면 상태 문구·진행률·완료 파일도 비운다.
    func clearScreen() {
        log = []
        guard !running else { return }
        guard !converting else { return }
        status = ""; progress = 0; finishedFile = nil; savedVideos = []
    }

    /// 중지: 지금 받는 영상과 남은 영상을 모두 멈춘다. 이미 끝난 영상은 그대로 저장된다.
    func stop() {
        guard running, !stopping else { return }
        stopping = true; status = "중지하는 중..."
        FileManager.default.createFile(atPath: logPath + ".cancel", contents: nil)
    }

    private func tail(_ path: String) async {
        var offset: UInt64 = 0
        var buf = Data()
        while running {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let h = FileHandle(forReadingAtPath: path) else { continue }
            try? h.seek(toOffset: offset)
            let data = h.readDataToEndOfFile(); try? h.close()
            offset += UInt64(data.count); buf.append(data)
            while let nl = buf.firstIndex(of: 10) {
                let line = buf.subdata(in: buf.startIndex..<nl); buf.removeSubrange(buf.startIndex...nl)
                if let e = try? JSONDecoder().decode(LogEvent.self, from: line) { handle(e) }
            }
        }
    }

    private var label: String { total > 1 ? "재생목록 (\(current)/\(total)) " : "" }

    /// 영상 하나가 끝났을 때: 파일이 영상+음성 두 개면 하나의 MP4로 합치고 저장한다.
    private func process(paths: [URL]) async {
        if paths.count == 2 {
            status = "\(label)합치는 중..."
            let video = paths.first { $0.pathExtension.lowercased() == "mp4" } ?? paths[0]
            let audio = paths.first { $0 != video } ?? paths[1]
            // "제목.f137.mp4" -> "제목.mp4"
            var base = video.deletingPathExtension()
            if base.pathExtension.hasPrefix("f") { base = base.deletingPathExtension() }
            let out = base.appendingPathExtension("mp4")
            do {
                try await Merger.merge(video: video, audio: audio, output: out)
                try? FileManager.default.removeItem(at: video)
                try? FileManager.default.removeItem(at: audio)
                store(out)
            } catch {
                failed += 1
                log.append("\(error.localizedDescription) (받은 파일은 남겨 두었습니다: \(video.lastPathComponent))")
            }
        } else if let f = paths.first {
            store(f)
        }
    }

    private func finalize(cancelled: Bool, fatal: String? = nil) {
        running = false; stopping = false
        if let fatal { status = "실패"; log.append(fatal); return }
        if total > 1 {
            let head = cancelled ? "중지됨" : "재생목록 완료"
            status = "\(head) (\(total)개 중 \(saved)개 저장, \(failed)개 실패)\(folderNote)"
        } else if cancelled { status = "중지됨" }
        else if saved == 1 { status = "완료\(folderNote)" }
        else { status = "실패" }
    }

    /// yt-dlp 진행 줄: "[download]" 뒤에 숫자(퍼센트·받은 크기)가 온다. "Destination:" 같은 줄은 아님
    private static func isProgress(_ s: String) -> Bool {
        guard s.hasPrefix("[download]") else { return false }
        return s.dropFirst("[download]".count).first(where: { $0 != " " })?.isNumber ?? false
    }

    private func handle(_ e: LogEvent) {
        switch e.k {
        case "log":
            let m = e.m ?? ""
            // 진행 줄("[download]  12.3% of ...")은 계속 쌓지 않고 마지막 줄 하나만 바꾼다
            if Self.isProgress(m), let last = log.last, Self.isProgress(last) { log[log.count - 1] = m }
            else { log.append(m); if log.count > 200 { log.removeFirst() } }
        case "playlist":
            total = e.n ?? 1
            log.append("재생목록: \(e.title ?? "") (\(total)개)")
        case "progress":
            progress = e.p ?? 0
            current = e.i ?? current; total = e.n ?? total
            status = "\(total > 1 ? "재생목록 다운로드 중... (\(current)/\(total)) " : "다운로드 중... ")\(Int(progress * 100))% \(e.speed ?? "") \(e.eta.map { "남은 \($0)" } ?? "")"
        case "item":
            current = e.i ?? current
            let paths = (e.paths ?? []).map { URL(fileURLWithPath: $0) }
            let prev = chain
            chain = Task { await prev?.value; await self.process(paths: paths) }
        case "item_fail":
            failed += 1
            log.append("실패 (\(e.i ?? 0)/\(e.n ?? 0)): \(e.m ?? "")")
        case "done":
            let cancelled = e.cancelled ?? false
            let prev = chain
            Task { await prev?.value; self.finalize(cancelled: cancelled) }
        case "error":
            let prev = chain
            Task { await prev?.value; self.finalize(cancelled: false, fatal: e.m ?? "알 수 없는 오류") }
        default: break
        }
    }
}
