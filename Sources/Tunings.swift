import Foundation
import SwiftUI
import AppKit

struct SoundTuning:Codable,Equatable,Identifiable {
    var name:String
    var mode:Int
    var values:[Float]
    var id:String{name.lowercased()}
}
struct TuningLibrary:Codable {
    var schema=1
    var presets:[SoundTuning]
    static let low:[Float]=[0.5,0.3,0,0,0,0,0,0,-12,20,-18,2000,20,60,110,-30,-30,-30,-6,-6,0,0,0,0,100,100,0.15,0,0]
    static let high:[Float]=[1.5,1.5,2,2,2,2,3000,1.5,6,400,6,12000,70,120,170,30,45,45,6,6,0,0,1,2,12000,12000,1.2,20,1]
    static func valid(_ p:SoundTuning)->Bool {
        !p.name.isEmpty && p.name.utf16.count<=48 && p.name==p.name.trimmingCharacters(in:.whitespacesAndNewlines) &&
        !p.name.unicodeScalars.contains{CharacterSet.controlCharacters.contains($0)} &&
        (2...3).contains(p.mode) && p.values.count==29 && p.values.enumerated().allSatisfy{ i,x in x.isFinite && x>=low[i] && x<=high[i] }
    }
    static func decode(_ data:Data)throws->TuningLibrary {
        guard data.count<=131072,let root=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              Set(root.keys)==["schema","presets"],let entries=root["presets"] as? [[String:Any]],
              entries.allSatisfy({Set($0.keys)==["name","mode","values"]}) else {throw InvalidLibrary.invalid}
        let result=try JSONDecoder().decode(Self.self,from:data)
        guard result.schema==1,result.presets.count<=64,result.presets.allSatisfy(valid),Set(result.presets.map(\.id)).count==result.presets.count else {throw InvalidLibrary.invalid}
        return result
    }
    enum InvalidLibrary:Error {case invalid}
}
@MainActor final class SoundTunings:ObservableObject {
    static let shared=SoundTunings()
    @Published private(set) var presets:[SoundTuning]=[]
    init(){if let data=UserDefaults.standard.data(forKey:"soundTunings"),let library=try? TuningLibrary.decode(data){presets=library.presets}}
    private func persist(){UserDefaults.standard.set(try? JSONEncoder().encode(TuningLibrary(presets:presets)),forKey:"soundTunings")}
    func save(_ name:String,_ mix:Mix)->Bool {
        let value=SoundTuning(name:name.trimmingCharacters(in:.whitespacesAndNewlines),mode:mix.mode,values:mix.spatialTune.values)
        guard TuningLibrary.valid(value) else{return false}
        if let index=presets.firstIndex(where:{$0.id==value.id}){presets[index]=value}
        else {guard presets.count<64 else{return false};presets.append(value)}
        persist();return true
    }
    func merge(_ data:Data)throws->Int {
        let incoming=try TuningLibrary.decode(data).presets.filter{new in !presets.contains{$0.id==new.id}}
        guard presets.count+incoming.count<=64 else{throw TuningLibrary.InvalidLibrary.invalid}
        presets+=incoming;persist();return incoming.count
    }
    func remove(_ preset:SoundTuning){presets.removeAll{$0.id==preset.id};persist()}
    var data:Data?{try? JSONEncoder().encode(TuningLibrary(presets:presets))}
}
struct SavedTunings:View {
    @Binding var mix:Mix
    @ObservedObject private var library=SoundTunings.shared
    @State var expanded=false
    @State private var name=""
    @State private var message=""
    var body:some View {
        DisclosureGroup(isExpanded:$expanded) {
            HStack {
                Text("Name").font(.caption)
                TextField("Tuning name",text:$name).accessibilityLabel("Saved tuning name").textFieldStyle(.roundedBorder)
                Button("Save"){message=library.save(name,mix) ? "Saved. Matching names replace the saved tuning.":"Choose Studio or Room and a name up to 48 characters."}
                    .disabled(mix.mode<2 || name.trimmingCharacters(in:.whitespaces).isEmpty)
            }
            ForEach(library.presets){preset in
                HStack {
                    Button(preset.name){mix.selectScene(preset.mode);mix.tuning=SpatialTune(values:preset.values);message="Applied · volume and routing unchanged"}
                    Spacer()
                    Button {library.remove(preset)} label:{Image(systemName:"trash")}.help("Delete saved tuning")
                }
            }
            HStack {
                Button("Copy library"){
                    if let data=library.data,let text=String(data:data,encoding:.utf8){NSPasteboard.general.clearContents();NSPasteboard.general.setString(text,forType:.string);message="Library copied"}
                }
                Button("Paste library"){
                    guard let text=NSPasteboard.general.string(forType:.string),let data=text.data(using:.utf8) else{message="Copy an Arcveil tuning library first";return}
                    do {message="Imported \(try library.merge(data)) tunings · existing names kept"}
                    catch {message="Not a valid Arcveil tuning library. Nothing changed."}
                }
            }
            if !message.isEmpty{Text(message).font(.caption).foregroundStyle(.secondary)}
        } label:{HStack{Text("Saved tunings");Info("Saved tunings","Save a Studio or Room sound and apply it to any source. Volume, mute and routing never change. Copy and Paste share a portable library between macOS and Linux. A matching name is replaced only when you press Save.")}}
    }
}
