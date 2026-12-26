import SwiftUI
import CoreAudio

struct OutputControls:View {
    @State private var devices=[PlaybackDevice]()
    @State private var other=false
    @State private var error=""
    @Environment(\.ink) var palette
    let changed:()->Void
    var body:some View {
        VStack(spacing:7) {
            if devices.contains(where:{$0.id==Hardware.device && $0.virtual}) {
                HStack {
                    Text("Virtual system output active").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("Restore speakers / headphones") {
                        if !Outputs.restoreSystemOutput(force:true){error="Could not restore the system output."}
                    }.font(.caption2).buttonStyle(Bloom(color:palette.accent))
                }
            }
            ForEach(devices.filter{!$0.virtual}) { d in
                HStack(spacing:8) {
                    Button {if Outputs.choose(d){changed()}else{error="Could not select this output."}} label:{
                        Image(systemName:d.id==Outputs.playback(devices) ? "checkmark.circle.fill":d.uid.contains("BuiltIn") ? "laptopcomputer":"headphones").foregroundStyle(palette.accent)
                    }.buttonStyle(Bloom(color:palette.accent)).help("Play through \(d.name)")
                    Text(d.name).font(.caption.weight(.medium)).lineLimit(1).frame(width:135,alignment:.leading).help(d.name)
                    if d.elements.isEmpty {Spacer();Image(systemName:"dial.low").font(.caption).foregroundStyle(.secondary).help("Use this DAC’s physical volume control.")}
                    else {
                        Fader(value:Binding(get:{devices.first{$0.id==d.id}?.volume ?? d.volume},set:{v in
                            if Outputs.level(d,v){devices=Outputs.devices()}else{error="Could not change output volume."}
                        }),range:0...1,tint:palette.accent).accessibilityLabel("\(d.name) volume")
                        Text(d.volume,format:.percent.precision(.fractionLength(0))).font(.caption2.monospacedDigit()).frame(width:30)
                    }
                }.padding(.horizontal,8).padding(.vertical,4)
            }
            if !error.isEmpty {Text(error).font(.caption).foregroundStyle(.orange)}
        }.onAppear{devices=Outputs.devices()}.onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()){_ in
            let current=Outputs.devices();if current != devices {devices=current}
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
                Text("8 channels · FL FR C LFE Rear L/R Side L/R").font(.caption2.monospaced()).foregroundStyle(.secondary)
            } else if devices.isEmpty {
                Text("Install an 8-channel or 16-channel virtual audio device to enable.").font(.caption2).foregroundStyle(.secondary)
            }
            if !error.isEmpty {Text(error).font(.caption).foregroundStyle(.orange)}
        }.onAppear{devices=Outputs.devices().filter{$0.virtual && $0.channels>=8}}
    }
}
