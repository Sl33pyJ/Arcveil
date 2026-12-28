import AppKit
import SwiftUI
import CoreAudio

@main struct DefaultDevicesCheck {
    @MainActor static func main(){
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        let system=Hardware.system
        let before=Hardware.read(system,kAudioHardwarePropertyDefaultInputDevice,UInt32(0))
        let microphones=Microphones.inputs()
        if before != 0 {
            precondition(microphones.contains{$0.id==before},"Default microphone must be selectable")
            var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultInputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0),same=before
            precondition(AudioObjectSetPropertyData(system,&key,0,nil,4,&same)==0)
            precondition(Hardware.read(system,kAudioHardwarePropertyDefaultInputDevice,UInt32(0))==before)
            print("PASS current default microphone can be reselected without changing devices")
        }
        let devices=Outputs.devices().filter{!$0.virtual}
        let selected=Outputs.playback(devices)
        let prefs=UserDefaults.standard,old=prefs.object(forKey:"playbackOutputUID")
        defer{if let old{prefs.set(old,forKey:"playbackOutputUID")}else{prefs.removeObject(forKey:"playbackOutputUID")}}
        if let device=devices.first(where:{$0.id==selected}){
            let endpoint=Hardware.device
            precondition(Outputs.choose(device))
            precondition(Outputs.playback()==device.id)
            precondition(prefs.string(forKey:"playbackOutputUID")==device.uid)
            if Outputs.devices().contains(where:{$0.id==endpoint && Outputs.isSurroundInput($0)}){precondition(Hardware.device==endpoint)}
            print("PASS default listening output persists; surround endpoint preserved when active")
        }
        let host=NSHostingView(rootView:DefaultDevices(changed:{}).frame(width:350))
        precondition(host.fittingSize.width<=350 && host.fittingSize.height>0)
        print("PASS default device selectors fit settings width")
    }
}
