import SwiftUI
import CoreAudio

struct OutputControls:View {
    @State private var devices=[PlaybackDevice]()
    @State private var other=false
    @State private var error=""
    @Environment(\.ink) var palette
    var preview=false
    var ornament:AnyView?=nil
    let changed:()->Void
    private var inventory:[PlaybackDevice]{preview ? [PlaybackDevice(id:0,name:"MacBook Pro Speakers",uid:"demo",channels:2,volume:0.72,elements:[0])]:devices.filter{!$0.virtual}}
    private var selected:PlaybackDevice?{preview ? inventory.first:inventory.first{$0.id==Outputs.playback(devices)}}
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:8) {
                VStack(alignment:.leading,spacing:4) {
                    HStack(spacing:4){
                        Text("Output").font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                        Info("Outputs","Choose your physical output here. Expand the device list to switch outputs or adjust another device. Each app can also choose its own output using the branch button on its row.")
                    }
                    Button {withAnimation(.easeOut(duration:0.18)){other.toggle()}} label:{
                        HStack(spacing:5){Text(selected?.name ?? "System default").font(.system(size:13,weight:.semibold)).lineLimit(1);Image(systemName:"chevron.down").font(.system(size:9,weight:.semibold)).rotationEffect(.degrees(other ? 180:0))}
                    }.frame(minHeight:22).contentShape(Rectangle()).buttonStyle(Bloom(color:palette.accent)).help("Choose output").accessibilityLabel("Choose output")
                }
                Spacer(minLength:0)
                if let ornament{ornament}
            }
            if let device=selected {level(device)}
            if other {
                ForEach(inventory.filter{$0.id != selected?.id}){device in
                    VStack(alignment:.leading,spacing:5){
                        Button {if !preview {if Outputs.choose(device){changed();devices=Outputs.devices();other=false}else{error="Could not select this output."}}} label:{Label(device.name,systemImage:"circle").font(.caption.weight(.medium)).frame(maxWidth:.infinity,alignment:.leading)}
                            .buttonStyle(Bloom(color:palette.accent)).help("Play through \(device.name)")
                        level(device)
                    }.padding(.top,5)
                }
                if inventory.count<=1{Text("No other physical outputs connected").font(.caption).foregroundStyle(.secondary)}
            }
            if devices.contains(where:{$0.id==Hardware.device && Outputs.isSurroundInput($0)}) {
                Button("Restore default output") {if !Outputs.restoreSystemOutput(force:true){error="Could not restore the system output."}}
                    .font(.caption).buttonStyle(Bloom(color:palette.accent))
            }
            if !error.isEmpty {Text(error).font(.caption).foregroundStyle(.orange)}
        }.padding(11)
        .background(LinearGradient(colors:[palette.accent.opacity(0.11),palette.base.opacity(0.36),palette.second.opacity(0.095)],startPoint:.leading,endPoint:.trailing),in:RoundedRectangle(cornerRadius:16))
        .overlay(TraceBorder(radius:16,first:palette.accent,second:palette.second))
        .onAppear{if !preview{devices=Outputs.devices()}}
        .onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()){_ in if !preview{let current=Outputs.devices();if current != devices {devices=current}}}
    }
    @ViewBuilder private func level(_ device:PlaybackDevice)->some View {
        HStack(spacing:9){
            Image(systemName:"speaker.wave.2").font(.system(size:12)).foregroundStyle(.secondary).frame(width:18)
            if device.elements.isEmpty {Text("Use device volume control").font(.caption).foregroundStyle(.secondary);Spacer()}
            else {
                Fader(value:Binding(get:{devices.first{$0.id==device.id}?.volume ?? device.volume},set:{v in
                    if !preview {if Outputs.level(device,v){devices=Outputs.devices()}else{error="Could not change output volume."}}
                }),range:0...1,tint:palette.accent).accessibilityLabel("\(device.name) volume")
                Text(device.volume,format:.percent.precision(.fractionLength(0))).font(.caption.monospacedDigit()).frame(width:36,alignment:.trailing)
            }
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
                Text("Audio input").font(.caption.weight(.medium))
                Info("Audio input","Stereo captures this app automatically, including music. Real 7.1 captures separate speaker channels from a virtual device; the source must output to that device. Stereo fallback keeps processing active if the app uses another output. The room test is generated separately and does not prove live capture.")
                Spacer()
            }
            Picker("Audio input",selection:Binding(get:{mix.inputDevice == nil ? 0:1},set:{mode in
                if mode==0 {mix.inputDevice=nil}
                else if let device=devices.first {
                    if Outputs.configure71(device){mix.inputDevice=device.uid}
                    else{error="Could not prepare 7.1 speakers. Configure them in Audio MIDI Setup."}
                }
            })) {
                Text("Stereo / music").tag(0)
                Text("Real 7.1").tag(1)
            }.pickerStyle(.segmented).accessibilityLabel("Audio input mode")
            if let uid=mix.inputDevice {
                Toggle("Stereo fallback",isOn:Binding(get:{mix.stereoFallback != false},set:{mix.stereoFallback=$0})).font(.caption)
                    .help("Keep Studio active using stereo capture when this app is not playing through the selected 7.1 device. Return to 7.1 automatically when it does.")
                Picker("7.1 device",selection:Binding(get:{mix.inputDevice ?? ""},set:{mix.inputDevice=$0})) {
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
                Text("Stereo works without a virtual device. Install an 8-channel or 16-channel device for real 7.1.").font(.caption2).foregroundStyle(.secondary)
            }
            if !error.isEmpty {Text(error).font(.caption).foregroundStyle(.orange)}
        }.onAppear{devices=Outputs.devices().filter{$0.virtual && $0.transport != kAudioDeviceTransportTypeAggregate && $0.channels>=8}}
    }
}
