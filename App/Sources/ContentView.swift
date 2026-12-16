import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var dl = Downloader()
    @State private var url = ""
    @State private var showShare = false
    @State private var pickFolder = false

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                HStack(spacing: 0) {
                    Button("붙여넣기") { url = UIPasteboard.general.string ?? url }
                    Text("     ")
                    Button("초기화") { url = ""; dl.clearScreen() }
                    Text("     ")
                    Button(dl.converting ? "변환 중..." : "MP3 추출") { dl.convertAudio() }
                        .disabled(dl.running || dl.converting || dl.savedVideos.isEmpty)
                    Spacer()
                }
                TextField("유튜브 영상 또는 재생목록 주소", text: $url)
                    .textFieldStyle(.roundedBorder).autocapitalization(.none).disableAutocorrection(true)
                HStack {
                    Button(dl.running ? "다운로드 중..." : "다운로드") { dl.start(url: url) }
                        .buttonStyle(.borderedProminent).disabled(dl.running || url.isEmpty)
                    if dl.running {
                        Button("중지") { dl.stop() }.buttonStyle(.bordered).tint(.red).disabled(dl.stopping)
                    }
                }
                if dl.running { ProgressView(value: dl.progress) }
                Text(dl.status).font(.footnote)
                if let f = dl.finishedFile {
                    Button("파일에 저장 / 공유") { showShare = true }.buttonStyle(.bordered)
                    Text(f.lastPathComponent).font(.caption).foregroundColor(.secondary)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Text(dl.log.joined(separator: "\n")).font(.system(size: 10, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Color.clear.frame(height: 1).id("logBottom")  // 항상 맨 아래를 가리키는 표식
                        }
                    }
                    .background(Color(.secondarySystemBackground))
                    // 로그가 늘 때마다 맨 아래(최신)로 스크롤
                    .onChange(of: dl.log) { _ in proxy.scrollTo("logBottom", anchor: .bottom) }
                }
                HStack {
                    Button("저장 폴더 선택") { pickFolder = true }
                    if dl.folderName != nil { Button("해제") { dl.clearFolder() } }
                    Spacer()
                }.font(.footnote)
                Text(dl.folderName.map { "저장 위치: \($0) 폴더" } ?? "저장 위치: 파일 앱 > 나의 iPhone > YT 다운로더 (폴더를 고르면 그곳에 저장)")
                    .font(.caption2).foregroundColor(.secondary)
            }
            .padding().navigationTitle("YT 다운로더")
            .onAppear {
                // 테스트용: YT_SELFTEST_URL 환경변수가 있으면 자동으로 받기 시작
                if let u = ProcessInfo.processInfo.environment["YT_SELFTEST_URL"] { url = u; dl.start(url: u) }
            }
            .fileImporter(isPresented: $pickFolder, allowedContentTypes: [.folder]) { result in
                if case .success(let url) = result { dl.setFolder(url) }
            }
            .sheet(isPresented: $showShare) { if let f = dl.finishedFile { ShareSheet(items: [f]) } }
        }.navigationViewStyle(.stack)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { .init(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
