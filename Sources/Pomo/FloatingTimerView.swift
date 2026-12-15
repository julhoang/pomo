import SwiftUI
import TimerCore

struct FloatingTimerView: View {
    @ObservedObject var store: TimerStore
    var showTimer: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var metrics: FloatingTimerMetrics { FloatingTimerMetrics(fontSize: store.floatingFontSize) }
    private var finished: Bool { store.phase == .finished }
    private var size: CGSize { TimerLayout.floatingSize(for: store.time, fontSize: store.floatingFontSize, finished: finished) }
    private var motion: Animation? {
        reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: PomoMotion.floatingResizeDuration)
    }
    var toggleLabel: String {
        switch store.phase {
        case .idle: return "Start timer"
        case .running: return "Pause timer"
        case .paused: return "Resume timer"
        case .finished: return "Stop"
        }
    }

    var body: some View {
        HStack(spacing: metrics.gap) {
            Text(store.time)
                .font(PopoverTypography.font(metrics.fontSize, weight: .light)).monospacedDigit()
                .foregroundColor(.white).opacity(store.phase == .paused ? 0.55 : 1)
                .lineLimit(1).minimumScaleFactor(0.9)
                .frame(width: PopoverTypography.countdownWidth(store.time, fontSize: metrics.fontSize))
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: showTimer)
                .onTapGesture { if !finished { store.primary() } }
                .accessibilityLabel(finished ? "Time is up" : "\(toggleLabel), \(store.time)")
                .accessibilityAddTraits(finished ? [] : .isButton)
                .accessibilityAction { if !finished { store.primary() } }
            if finished {
                stopButton
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .padding(.leading, metrics.sidePadding).padding(.trailing, finished ? metrics.trailingPadding : metrics.sidePadding)
        .frame(width: size.width - TimerLayout.floatingInset * 2, height: metrics.height)
        .background(RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous).fill(.black))
        .overlay {
            if finished, let start = store.completionStartedAt {
                CompletionGlow(colors: PomoPalette(dark: false), start: start, floatingRadius: metrics.cornerRadius)
            }
        }
        .padding(TimerLayout.floatingInset)
        .frame(width: size.width, height: size.height)
        .opacity(store.floatingOpacity)
        .animation(motion, value: finished)
        .animation(motion, value: store.floatingFontSize)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: store.phase)
        .help((finished ? "Click Stop to dismiss." : "Click the time to " + toggleLabel.lowercased() + ".")
              + " Drag to move. Double-click to show the timer. Right-click for controls.")
    }

    private var stopButton: some View {
        Button { store.primary() } label: {
            HStack(spacing: metrics.stopIconGap) {
                RoundedRectangle(cornerRadius: 3).fill(.black).frame(width: metrics.stopIconSize, height: metrics.stopIconSize)
                Text("Stop").font(PopoverTypography.font(metrics.stopFontSize, weight: .semibold))
            }
            .foregroundColor(.black)
            .frame(width: metrics.stopWidth, height: metrics.stopHeight)
            .background(RoundedRectangle(cornerRadius: metrics.stopCornerRadius).fill(.white))
            .overlay(alignment: .bottomLeading) {
                if let progress = store.completionProgress {
                    let width = metrics.stopWidth - metrics.progressInset * 2
                    let accent = PomoPalette(dark: false).accent
                    Group {
                        if reduceMotion {
                            TimelineView(.explicit((0...Int(progress.duration)).map {
                                progress.deadline.addingTimeInterval(Double($0) - progress.duration)
                            })) { context in
                                let remaining = progress.deadline.timeIntervalSince(context.date) / progress.duration
                                Capsule().fill(accent).frame(width: width * min(1, max(0, remaining)))
                            }
                        } else {
                            CompletionEffect(kind: .bar(deadline: progress.deadline, duration: progress.duration),
                                             color: accent)
                        }
                    }
                    .frame(width: width, height: 3, alignment: .leading)
                    .allowsHitTesting(false)
                    .padding(.leading, metrics.progressInset).padding(.bottom, 5)
                }
            }
        }
        .buttonStyle(PomoTextButtonStyle())
        .accessibilityLabel("Dismiss finished timer")
    }
}
