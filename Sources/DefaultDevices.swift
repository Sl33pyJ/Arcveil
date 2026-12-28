import SwiftUI
import CoreAudio

// Changes the OS default, rather than only the mixer's per-source destination.
struct DefaultDevices:View {
    @State private var outputs=[PlaybackDevice]()
    @State private var inputs=[InputDevice]()
    @State private var output:UInt32=0
    @State private var input:UInt32=0
    @State private var error=""
    @Environment(\.ink) var palette
    var preview=false
    let changed:()->Void
    private func refresh(){
        if preview {
            outputs=[PlaybackDevice(id:1,name:"MacBook Pro Speakers",uid:"preview-output",channels:2,volume:0.72,elements:[0])]
            inputs=[InputDevice(id:2,name:"MacBook Pro Microphone",volume:0.5,elements:[0])]
            output=1;input=2;return
        }
        outputs=Outputs.devices().filter{!$0.virtual}
        inputs=Microphones.inputs().filter{!$0.name.hasPrefix("CADefaultDevice")}
        output=Outputs.playback(outputs)
        input=Hardware.read(Hardware.system,kAudioHardwarePropertyDefaultInputDevice,UInt32(0))
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            HStack{Text("Default devices").font(.headline);Info("Default devices","Sets the system microphone and audio output for apps that follow system defaults. Apps with their own selected device keep that choice. With discrete 7.1 enabled, Arcveil keeps the virtual capture endpoint and changes your physical listening output.")}
            Picker("Audio output",selection:Binding(get:{output},set:{id in
                guard !preview else{return}
                guard let device=outputs.first(where:{$0.id==id}) else{return}
                error=Outputs.choose(device) ? "":"Could not change the default output. Reconnect the device and try again."
                refresh();changed()
            })){
                ForEach(outputs){Text($0.name).tag($0.id)}
                if !outputs.contains(where:{$0.id==output}){Text("No output available").tag(output)}
            }.accessibilityLabel("Default audio output")
            Picker("Microphone",selection:Binding(get:{input},set:{id in
                guard !preview else{return}
                var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultInputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),device=id
                let ok=AudioObjectSetPropertyData(Hardware.system,&key,0,nil,4,&device)==0
                error=ok ? "":"Could not change the default microphone. Reconnect the device and try again."
                refresh()
            })){
                ForEach(inputs){Text($0.name).tag($0.id)}
                if !inputs.contains(where:{$0.id==input}){Text("No microphone available").tag(input)}
            }.accessibilityLabel("Default microphone")
            if !error.isEmpty{Text(error).font(.caption).foregroundStyle(.orange)}
        }.onAppear{refresh()}
        .onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()){_ in refresh()}
    }
}
