// ライブアクティビティの見た目。メニューバーでは、閉じているとき compact leading
// (アートワーク) と compact trailing (再生中の印) を並べ、開くと最初のクロージャの
// ビュー (ロック画面用のビュー) を出す。Dynamic Island の expanded 領域は macOS では
// 使われないが、宣言は要るので同じビューを置く。
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct NowPlayingWidgets: WidgetBundle {
    var body: some Widget {
        NowPlayingLiveActivity()
    }
}

struct NowPlayingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowPlayingAttributes.self) { context in
            NowPlayingView(state: context.state)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    NowPlayingView(state: context.state)
                }
            } compactLeading: {
                ArtworkView(data: context.state.artwork, size: 20, radius: 4)
            } compactTrailing: {
                Waveform(state: context.state, size: 15)
            } minimal: {
                ArtworkView(data: context.state.artwork, size: 20, radius: 4)
            }
        }
    }
}

/// 開いたときのビュー。Music.app のライブアクティビティと同じ 3 段の構成にそろえる
/// (2026-12 に macOS 27.3 で測った大きさは約 283 × 147pt):
/// - 上段: アートワーク・曲名・アーティスト。右上 (Music.app では波形) に BPM
/// - 中段: 経過時間・再生位置のバー・残り時間
/// - 下段: 前の曲・再生/一時停止・次の曲のボタン
struct NowPlayingView: View {
    let state: NowPlayingAttributes.ContentState

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                ArtworkView(data: state.artwork, size: 56, radius: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    if !state.artist.isEmpty {
                        Text(state.artist)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                // Music.app で波形がある右上に、波形と BPM を縦に並べる
                VStack(alignment: .trailing, spacing: 6) {
                    Waveform(state: state, size: 13)
                    BPMLabel(state: state)
                }
            }
            PlaybackProgress(state: state)
            HStack(spacing: 44) {
                Button(intent: PreviousTrackIntent()) {
                    Image(systemName: "backward.fill").font(.system(size: 24))
                }
                Button(intent: PlayPauseIntent()) {
                    Image(systemName: state.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 30))
                        .frame(width: 32)
                }
                Button(intent: NextTrackIntent()) {
                    Image(systemName: "forward.fill").font(.system(size: 24))
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 285)
    }
}

/// 経過時間・再生位置のバー・残り時間。再生中は Widget の側で進める (5 秒ごとに更新
/// しなくても動く)
struct PlaybackProgress: View {
    let state: NowPlayingAttributes.ContentState

    var body: some View {
        if let duration = state.duration, duration > 0 {
            HStack(spacing: 8) {
                if let start = state.startedAt {
                    let end = start.addingTimeInterval(duration)
                    Text(timerInterval: start...end, countsDown: false, showsHours: false)
                        .frame(width: 36, alignment: .leading)
                    ProgressView(timerInterval: start...end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    HStack(spacing: 0) {
                        Text("-")
                        Text(timerInterval: start...end, countsDown: true, showsHours: false)
                    }
                    .frame(width: 40, alignment: .trailing)
                } else {
                    let position = min(max(state.position ?? 0, 0), duration)
                    Text(Self.format(position))
                        .frame(width: 36, alignment: .leading)
                    ProgressView(value: position, total: duration)
                    Text("-" + Self.format(duration - position))
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private static func format(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// 再生中の印の波形。アートワークから取った色で塗り、再生中は動かす。一時停止中は止める
struct Waveform: View {
    let state: NowPlayingAttributes.ContentState
    let size: CGFloat

    var body: some View {
        Image(systemName: "waveform")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(color)
            .symbolEffect(.variableColor.iterative.dimInactiveLayers, isActive: state.isPlaying)
            .opacity(state.isPlaying ? 1 : 0.5)
    }

    private var color: Color {
        guard let tint = state.tint, tint.count == 3 else { return .primary }
        return Color(red: tint[0], green: tint[1], blue: tint[2])
    }
}

/// メトロノームの記号と BPM。推定しているところなら「…」、分からなければ出さない
struct BPMLabel: View {
    let state: NowPlayingAttributes.ContentState

    var body: some View {
        if let text {
            HStack(spacing: 3) {
                Image(systemName: "metronome")
                Text(text).monospacedDigit()
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
        }
    }

    private var text: String? {
        if let bpm = state.bpm { return "\(Int(bpm.rounded()))" }
        if state.measuringBPM { return "…" }
        return nil
    }
}

struct ArtworkView: View {
    let data: Data?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let data, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.gray.opacity(0.3)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.5))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}
