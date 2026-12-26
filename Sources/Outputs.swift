import SwiftUI
import CoreAudio

struct OutputControls:View {
    @State private var devices=[PlaybackDevice]()
    @State private var other=false
    @State private var error=""
    @Environment(\.ink) var palette
    var preview=false
    let changed:()->Void
    private var inventory:[PlaybackDevice]{preview ? [PlaybackDevice(id:0,name:"MacBook Pro Speakers",uid:"demo",channels:2,volume:0.72,elements:[0])]:devices}
    var body:some View {
        VStack(spacing:7) {
            if devices.contains(where:{$0.id==Hardware.device && Outputs.isSurroundInput($0)}) {
                HStack {
                    Text("7.1 system input").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("Restore default output") {
                        if !Outputs.restoreSystemOutput(force:true){error="Could not restore the system output."}
                    }.font(.caption2).buttonStyle(Bloom(color:palette.accent))
                }
            }
            HStack {
                Text("Outputs").font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                Info("Outputs","Physical playback devices and hardware volume. Core Audio sometimes creates aggregate devices to combine or route audio devices. The default-device aggregate is a macOS routing helper, not a separate speaker or headphone. These helpers are hidden here. Each app can choose its own output below. Spatial audio needs a stereo output. Some Bluetooth microphone modes switch headphones to mono. Multichannel interfaces use their first left/right pair.")
                Spacer()
            }.padding(.horizontal,7)
            ForEach(inventory.filter{!$0.virtual}) { d in
                HStack(spacing:8) {
                    Button {if preview{return};if Outputs.choose(d){changed()}else{error="Could not select this output."}} label:{
                        Image(systemName:(preview || d.id==Outputs.playback(devices)) ? "checkmark.circle.fill":d.uid.contains("BuiltIn") ? "laptopcomputer":"headphones").foregroundStyle(palette.accent)
                    }.buttonStyle(Bloom(color:palette.accent)).help("Play through \(d.name)")
                    Text(d.name).font(.caption.weight(.medium)).lineLimit(1).frame(width:135,alignment:.leading).help(d.name)
                    if d.elements.isEmpty {Spacer();Image(systemName:"dial.low").font(.caption).foregroundStyle(.secondary).help("Use this DAC’s physical volume control.")}
                    else {
                        Fader(value:Binding(get:{devices.first{$0.id==d.id}?.volume ?? d.volume},set:{v in
                            if preview{return}
                            if Outputs.level(d,v){devices=Outputs.devices()}else{error="Could not change output volume."}
                        }),range:0...1,tint:palette.accent).accessibilityLabel("\(d.name) volume")
                        Text(d.volume,format:.percent.precision(.fractionLength(0))).font(.caption2.monospacedDigit()).frame(width:30)
                    }
                }.padding(.horizontal,8).padding(.vertical,4)
            }
            if !error.isEmpty {Text(error).font(.caption).foregroundStyle(.orange)}
        }.onAppear{if !preview{devices=Outputs.devices()}}.onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()){_ in
            if !preview {let current=Outputs.devices();if current != devices {devices=current}}
        }
    }
}

struct ChannelInputControls:View {
    @Binding var mix:Mix
    @State private var devices=[PlaybackDevice]()
    @State private var error=""
    @Environment(\.ink) var palette
    var body:some View {
        VStack(alignment:.leading,spacing:7) {
            HStack {
                Text("Discrete 7.1 input").font(.caption.weight(.medium))
                Info("Discrete 7.1 input","Send this app’s 7.1 speaker output to the chosen virtual device. Arcveil captures eight separate channels and renders them to your physical headphones. Stereo media stays stereo. Disable any other headphone surround processor. Direct and Native fold eight channels to stereo; Studio and Room apply HRTF positioning.")
                Spacer()
                Toggle("Discrete 7.1 input",isOn:Binding(get:{mix.inputDevice != nil},set:{enabled in
                    if enabled,let device=devices.first {
                        if Outputs.configure71(device){mix.inputDevice=device.uid;mix.mode=2}
                        else{error="Could not prepare 7.1 speakers. Configure them in Audio MIDI Setup."}
                    }
                    else {mix.inputDevice=nil}
                })).labelsHidden().toggleStyle(.switch).controlSize(.mini).disabled(devices.isEmpty && mix.inputDevice==nil)
            }
            if let uid=mix.inputDevice {
                Picker("Input",selection:Binding(get:{mix.inputDevice ?? ""},set:{mix.inputDevice=$0})) {
                    ForEach(devices){d in Text(d.name).tag(d.uid)}
                    if !devices.contains(where:{$0.uid==uid}) {Text("Unavailable device").tag(uid)}
                }.font(.caption)
                DisclosureGroup("Setup") {
                Picker("Channel order",selection:Binding(get:{mix.sideFirst ?? false},set:{mix.sideFirst=$0})) {
                    Text("WAV / Windows").tag(false);Text("Side surrounds first").tag(true)
                }.font(.caption)
                HStack {
                    Text("Select this device in your source. System-wide sends all apps to it; link each app to hear it.").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("Use system-wide") {
                        guard let device=devices.first(where:{$0.uid==uid}) else{return}
                        if !Outputs.useSystemInput(device){error="Could not select the virtual system output."}
                    }.font(.caption).buttonStyle(Bloom(color:palette.accent))
                }
                HStack {
                    Text("Restart the source after selecting 7.1 speakers.").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("Restore device layout") {if let device=devices.first(where:{$0.uid==uid}),!Outputs.restoreLayout(device){error="Could not restore the device layout."}}
                        .font(.caption2).buttonStyle(Bloom(color:palette.accent))
                }
                }.font(.caption)

            } else if devices.isEmpty {
                Text("Install an 8-channel or 16-channel virtual audio device to enable.").font(.caption2).foregroundStyle(.secondary)
            }
            if !error.isEmpty {Text(error).font(.caption).foregroundStyle(.orange)}
        }.onAppear{devices=Outputs.devices().filter{$0.virtual && $0.transport != kAudioDeviceTransportTypeAggregate && $0.channels>=8}}
    }
}
