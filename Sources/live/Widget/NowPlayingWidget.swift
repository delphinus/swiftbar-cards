// ライブアクティビティの見た目。メニューバーでは、閉じているとき compact leading
// (アートワーク) と compact trailing (BPM) を並べ、開くと最初のクロージャの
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
                CompactTrailing(state: context.state)
            } minimal: {
                ArtworkView(data: context.state.artwork, size: 20, radius: 4)
            }
        }
    }
}

/// 閉じているときの右側。BPM の数字だけを出す (推定しているところなら「…」)。
///
/// macOS 27.3 のメニューバーでは、ここに使える幅は 3 桁の数字ほどしかない。メトロノームの
/// 記号を足すと「1…」に切られ、曲名まで足すと何も描かれなくなった。Music.app はここに
/// 動く波形を出すが、自前のものは動かせないので代わりに BPM を置く
struct CompactTrailing: View {
    let state: NowPlayingAttributes.ContentState

    var body: some View {
        if let text {
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
        }
    }

    private var text: String? {
        if let bpm = state.bpm { return "\(Int(bpm.rounded()))" }
        if state.measuringBPM { return "…" }
        return nil
    }
}

/// 開いたときのビューの寸法に掛ける倍率。macOS 27.3 は、メニューバーで開いたライブ
/// アクティビティのビューを約 0.8 倍に縮めて描く (64pt と指定したアートワークが約 51pt、
/// 幅 285pt のビューが約 225pt で描かれた)。Music.app と同じ大きさに見えるよう、
/// 寸法はすべて縮められた後の大きさで決め、これを掛けて指定する
let expandedScale: CGFloat = 1.25

/// 開いたときのビュー。Music.app のライブアクティビティと同じ 3 段の構成にそろえる
/// (2026-12 に macOS 27.3 で測った大きさは約 283 × 147pt):
/// - 上段: アートワーク・曲名・アーティスト・アルバム
/// - 中段: 経過時間・再生位置のバー・残り時間
/// - 下段: 前の曲・再生/一時停止・次の曲のボタン。左端に BPM、右端にコピーのボタン
///
/// 上段をクリックすると曲のページを開く (nowplaying のカードと同じ)
struct NowPlayingView: View {
    let state: NowPlayingAttributes.ContentState
    private let k = expandedScale

    var body: some View {
        VStack(spacing: 12 * k) {
            // 曲のページが見つかっていれば、上段をクリックすると開く
            if state.hasLink {
                Button(intent: OpenSourceLinkIntent()) {
                    header.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                header
            }
            PlaybackProgress(state: state, scale: k)
            // 左端に BPM、真ん中に再生の操作のボタン、右端にコピーのボタンを横に並べる。
            // BPM とコピーは同じ幅の枠に入れて、ボタンが真ん中に来るようにする。重ねて
            // 置くと、ボタンの間に指定とは別の余白が入るせいで BPM とぶつかった。枠の幅は、
            // ボタンの段が実際に描かれた幅から逆算した。BPM が枠に入りきらなければ文字を縮める
            HStack(spacing: 0) {
                BPMLabel(state: state, size: 11 * k)
                    .frame(width: 50, alignment: .leading)
                Spacer(minLength: 0)
                buttons
                Spacer(minLength: 0)
                Button(intent: CopyTrackIntent()) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 13 * k))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .frame(width: 50, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14 * k)
        .padding(.vertical, 12 * k)
        .frame(width: 285 * k)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12 * k) {
            ArtworkView(data: state.artwork, size: 56 * k, radius: 8 * k)
            VStack(alignment: .leading, spacing: 2 * k) {
                Text(state.title)
                    .font(.system(size: 15 * k, weight: .semibold))
                    .lineLimit(1)
                    // 入りきらなければ少し縮める。Music.app のように流して見せることは
                    // できない (ライブアクティビティのビューは動かせない)
                    .minimumScaleFactor(0.85)
                // アーティストとアルバム (nowplaying のカードと同じ並び)
                // (アーティスト名とアルバム名が同じこともあるので、位置で見分ける)
                ForEach(Array([state.artist, state.album].filter { !$0.isEmpty }.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 13 * k))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            // Music.app は右上に動く波形を出すが、自前のものは動かせないので置かない。
            // BPM もここには置かない (曲名とアーティストに使える幅が狭くなって切れる)
            Spacer(minLength: 0)
        }
    }

    private var buttons: some View {
        HStack(spacing: 26 * k) {
            Button(intent: PreviousTrackIntent()) {
                Image(systemName: "backward.fill").font(.system(size: 24 * k))
            }
            Button(intent: PlayPauseIntent()) {
                Image(systemName: state.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 30 * k))
                    .frame(width: 32 * k)
            }
            Button(intent: NextTrackIntent()) {
                Image(systemName: "forward.fill").font(.system(size: 24 * k))
            }
        }
        .buttonStyle(.plain)
    }
}

/// 経過時間・再生位置のバー・残り時間。再生中は Widget の側で進める (5 秒ごとに更新
/// しなくても動く)
struct PlaybackProgress: View {
    let state: NowPlayingAttributes.ContentState
    let scale: CGFloat

    var body: some View {
        if let duration = state.duration, duration > 0 {
            HStack(spacing: 8 * scale) {
                if let start = state.startedAt {
                    let end = start.addingTimeInterval(duration)
                    Text(timerInterval: start...end, countsDown: false, showsHours: false)
                        .frame(width: 36 * scale, alignment: .leading)
                    ProgressView(timerInterval: start...end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .modifier(ProgressBarStyle(scale: scale))
                    HStack(spacing: 0) {
                        Text("-")
                        Text(timerInterval: start...end, countsDown: true, showsHours: false)
                    }
                    .frame(width: 40 * scale, alignment: .trailing)
                } else {
                    let position = min(max(state.position ?? 0, 0), duration)
                    Text(Self.format(position))
                        .frame(width: 36 * scale, alignment: .leading)
                    ProgressView(value: position, total: duration)
                        .modifier(ProgressBarStyle(scale: scale))
                    Text("-" + Self.format(duration - position))
                        .frame(width: 40 * scale, alignment: .trailing)
                }
            }
            .font(.system(size: 11 * scale).monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private static func format(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// 再生位置のバーの見た目。Music.app のバーは高さ約 10pt で角の丸い灰色だが、標準の
/// ProgressView は約 3pt の線で、太さを変える指定が無い。再生中のバーは時刻で進む
/// `ProgressView(timerInterval:)` でしか動かせず、自前で描いたバーは止まってしまうので、
/// 標準のものを縦に引き伸ばし、色を明るい灰色にする
struct ProgressBarStyle: ViewModifier {
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .tint(Color.white.opacity(0.75))
            .scaleEffect(x: 1, y: 3.2, anchor: .center)
            .frame(height: 10 * scale)
            // 引き伸ばすと両端の丸みが潰れるので、カプセル形で切り抜いて丸くする
            .clipShape(Capsule())
    }
}

/// メトロノームの記号と BPM。推定しているところなら「…」、分からなければ出さない
struct BPMLabel: View {
    let state: NowPlayingAttributes.ContentState
    let size: CGFloat

    var body: some View {
        if let text {
            HStack(spacing: size * 0.25) {
                Image(systemName: "metronome")
                Text(text).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .font(.system(size: size, weight: .medium))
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
