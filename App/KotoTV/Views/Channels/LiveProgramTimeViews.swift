import KotoTVCore
import SwiftUI

/// "残N分" label that refreshes itself once a minute, so parents never need a global timeline.
struct LiveRemainingTimeLabel: View {
    let program: ProgramSummary

    var body: some View {
        TimelineView(.everyMinute) { context in
            KotoRemainingTimeLabel(minutes: program.remainingMinutes(at: context.date))
        }
    }
}

/// Program progress bar that refreshes itself once a minute.
struct LiveProgramProgressBar: View {
    let program: ProgramSummary
    var tint: Color = KotoTheme.liveCrimson
    var height: CGFloat = 3

    var body: some View {
        TimelineView(.everyMinute) { context in
            KotoProgressBar(progress: program.progress(at: context.date), tint: tint, height: height)
        }
    }
}
