import AppIntents
import SwiftUI
import WidgetKit

@main
struct BernardControls: WidgetBundle {
    var body: some Widget { TalkControl() }
}

struct TalkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "Bernard.Talk") {
            ControlWidgetButton(action: StartVoice()) {
                Label("Talk to Bernard", systemImage: "waveform")
            }
        }
        .displayName("Talk to Bernard")
        .description("Start a voice conversation.")
    }
}
