import SwiftUI
import AppKit

struct AudioStatus:View {
    @ObservedObject var mixer:Mixer
    @State private var copied=false
    @State var expanded=false
    var body:some View {
        DisclosureGroup(isExpanded:$expanded) {
            Text(mixer.paused ? "Mixing paused":"\(mixer.selected.count) pinned · \(mixer.opening.count) connecting")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(mixer.pinnedSources){app in
                HStack {
                    Text(app.name).lineLimit(1)
                    Spacer()
                    Text(mixer.engine(app.id) == nil ? (mixer.routeStatus[app.id] ?? "Waiting"):mixer.channelStatus(app.id))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }
            HStack {
                Button("Reconnect audio"){mixer.reconnect()}
                    .help("Rebuild audio connections while keeping your pins, volumes and outputs.")
                Spacer()
                Button(copied ? "Copied":"Copy report"){
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(mixer.audioReport(),forType:.string)
                    copied=true
                }
            }
            Text("Local status only. The report excludes audio, song titles and device identifiers.")
                .font(.caption).foregroundStyle(.secondary)
        } label:{HStack{Text("Audio status");Info("Audio status","Check captured channels and reconnect after an audio device changes. Reconnecting may briefly interrupt sound, but keeps your mix. Copy report only copies text to your clipboard.")}}
    }
}
