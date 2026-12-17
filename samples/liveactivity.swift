// 自前のライブアクティビティ (Sources/live/) の見た目を、架空の値で画像にする (README 用)。
// samples/render.sh が、Sources/live/Common と Widget/NowPlayingWidget.swift (@main を外した
// もの) と一緒にコンパイルして使う。
//   liveactivity <アートワークの PNG> <曲の JSON> <出力の PNG>
//
// 上に閉じているとき (アートワークと BPM)、下に開いたときのビューを並べる。地の色や角の
// 丸みは、メニューバーに出たものを見て合わせた。再生位置は止まった形で描く
import AppKit
import SwiftUI

struct Sample: Decodable {
    var name: String
    var artist: String
    var album: String
    var position: Double
    var duration: Double
    var bpm: Double?
}

@main
struct Render {
    @MainActor
    static func main() throws {
        let args = CommandLine.arguments
        let art = try Data(contentsOf: URL(fileURLWithPath: args[1]))
        let sample = try JSONDecoder().decode(Sample.self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
        let state = NowPlayingAttributes.ContentState(
            title: sample.name, artist: sample.artist, album: sample.album, isPlaying: true,
            bpm: sample.bpm, measuringBPM: false, artwork: art, artworkFile: nil, startedAt: nil,
            position: sample.position, duration: sample.duration, hasLink: false)
        let view = VStack(alignment: .center, spacing: 8) {
            // 閉じているとき: アートワークと BPM
            HStack(spacing: 6) {
                ArtworkView(state: state, size: 20, radius: 4)
                CompactTrailing(state: state)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Capsule().fill(Color(white: 0.12)))
            // 開いたとき: macOS は約 0.8 倍に縮めて描くので、それに合わせる
            NowPlayingView(state: state)
                .scaleEffect(1 / expandedScale)
                .frame(width: 285, height: 150)
                .background(RoundedRectangle(cornerRadius: 22).fill(Color(white: 0.12)))
        }
        .padding(12)
        .environment(\.colorScheme, .dark)
        .environment(\.drawsStaticProgress, true)
        .foregroundStyle(.white)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { fatalError("描けない") }
        try png.write(to: URL(fileURLWithPath: args[3]))
    }
}
