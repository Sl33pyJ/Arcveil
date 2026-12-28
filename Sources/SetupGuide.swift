import SwiftUI
import AppKit

struct SetupGuide:View {
    @ObservedObject var mixer:Mixer
    @Binding var visible:Bool
    @AppStorage("setupComplete") private var complete=false
    @State private var step=0
    @State private var testLevel=0.06
    @ObservedObject private var test=SurroundTest.shared
    @Environment(\.ink) var palette
    private let titles=["Welcome to Arcveil","Choose your devices","Allow audio capture","Your first source","Try the surround test","Stereo or real 7.1?","Make it yours"]
    private let symbols=["waveform","hifispeaker.2","lock.shield","slider.horizontal.3","waveform.path","headphones","checkmark.circle"]
    init(mixer:Mixer,visible:Binding<Bool>,step:Int=0){
        self.mixer=mixer;self._visible=visible;self._step=State(initialValue:max(0,min(6,step)))
    }
    func finish(){test.stop();complete=true;visible=false}
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack {
                Image(systemName:symbols[step]).font(.title2).foregroundStyle(palette.accent)
                Spacer();Text("\(step+1) of \(titles.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(titles[step]).font(.title3.weight(.semibold))
            Group {
                switch step {
                case 0:
                    Text("A separate volume, output and sound for every app. Start with stereo; no virtual driver is needed.")
                    Text("This guide does not start recording, change devices or connect sources on its own. You choose each action.").foregroundStyle(.secondary)
                case 1:
                    DefaultDevices(preview:mixer.preview){mixer.refresh()}
                    Text("Start at a comfortable listening level. Apps with an explicit output keep their own choice. Microphone device gain is shared across apps.").foregroundStyle(.secondary)
                case 2:
                    Text("Linking a playing source asks macOS for system-audio recording access. Approve Arcveil if you want it to process that sound.")
                    Text("If capture fails, open System Settings → Privacy & Security → Screen & System Audio Recording. Allow Arcveil, then return and reconnect. Arcveil does not need Full Disk Access.").foregroundStyle(.secondary)
                    Button("Open Privacy & Security"){NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security")!)}
                    Button("Refresh audio devices"){mixer.refresh()}
                case 3:
                    Text("Play something, open Other apps and click + beside its source. Its volume slider controls that app only. Choose Studio for virtual front speakers, or Native to preserve audio already rendered for headphones.")
                    Text("Use the branch button to choose an output per app. Headphones solos among linked apps. More contains Hide and Disconnect. Hidden apps keep processing.").foregroundStyle(.secondary)
                    Text("Detected: \(mixer.apps.count) apps · \(mixer.devices.filter{!$0.virtual}.count) physical outputs").font(.caption).foregroundStyle(palette.accent)
                case 4:
                    Text("Use headphones and a comfortable device volume. This optional rotating knock checks the headphone renderer, not live app capture.")
                    Button(test.playing ? "Stop test":test.busy ? "Preparing…":"Play surround test"){test.start(.fitted,level:testLevel)}.disabled(test.busy)
                    if test.playing {
                        SurroundOrbit(tune:.fitted,angle:test.angle)
                        HStack {
                            Button("Surround"){test.compare(false)}
                            Button("Plain"){test.compare(true)}
                            Info("Test comparison","Surround renders separate speaker positions through headphone filters. Plain folds the same test to stereo. Neither reads your apps' audio.")
                        }
                        Fader(value:$testLevel,range:0...0.2,tint:palette.accent).accessibilityLabel("Surround test level").onChange(of:testLevel){test.level(testLevel)}
                    }
                    if !test.error.isEmpty{Text(test.error).foregroundStyle(.orange)}
                    DisclosureGroup("What do the surround controls do?"){
                        Text("Direct keeps the original signal at mixer volume. Native preserves existing binaural cues. Studio renders virtual front speakers; Room uses a deeper ambience. Real 7.1 requires actual separate source channels.")
                        ForEach(SpatialKnob.groups.indices,id:\.self){i in
                            Text(SpatialKnob.groups[i]).font(.callout.weight(.semibold))
                            ForEach(SpatialKnob.controls[i]){knob in Text("\(knob.name): \(knob.detail)").font(.caption).foregroundStyle(.secondary)}
                        }
                        Text("The reset arrow restores one value. Reset followed by a group name restores only that open group. Other groups, routing and volume stay unchanged.").font(.caption)
                    }
                case 5:
                    Text("For music and ordinary apps, choose Stereo / music. The Listen test is generated separately; hearing that test does not prove a live source is connected.")
                    Text("Real 7.1 is optional. Install a compatible virtual device such as BlackHole 16ch, send the source to it and choose 7.1 speakers in that source. Keep stereo fallback on to avoid a silent route. A stereo song does not contain independent rear tracks.").foregroundStyle(.secondary)
                    Text("Use one headphone renderer: keep already-binaural output on Native, or turn the source's headphone renderer off when sending discrete speakers to Arcveil.").foregroundStyle(.secondary)
                default:
                    Text("Room and Decay belong to each source. Room at zero removes the diffuse tail; Decay is easiest to hear after a short sound stops. Studio and Room keep separate tunings.")
                    Text("Settings has the theme library, reduced effects, default devices, hidden sources, music controls and updates. You can reopen this guide from General.").foregroundStyle(.secondary)
                    Text("If audio goes wrong: clear Solo, check the source's output and use Audio → Reconnect audio. Pause releases linked audio back to macOS; that can restore a louder original level.").foregroundStyle(.secondary)
                }
            }.font(.callout).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("Back"){step=max(0,step-1)}.disabled(step==0)
                Spacer()
                Button("Skip setup"){finish()}.foregroundStyle(.secondary)
                Button(step==titles.count-1 ? "Open mixer":"Next") {if step==titles.count-1{finish()}else{step+=1}}
                    .buttonStyle(Bloom(color:palette.accent))
            }.padding(.top,4)
        }.padding(14).onChange(of:step){test.stop()}.onDisappear{test.stop()}
    }
}
