import Foundation
import Darwin
import Synchronization

struct SpatialTune:Codable,Equatable,Sendable {
    var values:[Float]
    static let fitted=SpatialTune(values:[0.980094,0.747875,0.834084,1.0258,0.434911,0.9529,18.1179,0.663981,-3.53549,171.974,-9.11723,5578.91,42.6106,85.3018,136.767,-17.9653,17.3703,3.02427,0.136804,-0.535721,0.0,0.0,0.0,0.716398,1033.36,6271.11,0.43569,5.04038,0.5])
    static var room:SpatialTune { var t=fitted;t.values[23]=2;t.values[26]=0.8755888;return t }
    var normalized:SpatialTune { values.count==29 && values.allSatisfy(\.isFinite) ? self:.fitted }
    mutating func set(_ index:Int,_ value:Double) { self=normalized;values[index]=Float(value) }
    mutating func reset(_ indices:[Int],to reference:SpatialTune){
        self=normalized
        for index in indices where values.indices.contains(index){values[index]=reference.normalized.values[index]}
    }
}
struct SpatialKnob:Identifiable {
    let index:Int,name:String,range:ClosedRange<Double>,unit:String,detail:String
    var id:Int {index}
    static let groups=["Position","Height","Ears","Room","Tone"]
    static let controls:[[SpatialKnob]]=[
        [.init(index:12,name:"Front",range:20...70,unit:"°",detail:"Angle of the front virtual speaker pair."),
         .init(index:13,name:"Sides",range:60...120,unit:"°",detail:"Side speaker angle in the 7.1 preview and multichannel material."),
         .init(index:14,name:"Rear",range:110...170,unit:"°",detail:"Rear speaker angle in the 7.1 preview and multichannel material.")],
        [.init(index:15,name:"Front",range:-30...30,unit:"°",detail:"Elevation of front speakers. This also changes their ear-filter tone."),
         .init(index:16,name:"Sides",range:-30...45,unit:"°",detail:"Elevation of side speakers in multichannel input."),
         .init(index:17,name:"Rear",range:-30...45,unit:"°",detail:"Elevation of rear speakers in multichannel input.")],
        [.init(index:1,name:"Ear level",range:0.3...1.5,unit:"×",detail:"How much louder the nearer ear hears each speaker."),
         .init(index:0,name:"Ear timing",range:0.5...1.5,unit:"×",detail:"How much earlier the nearer ear hears each speaker.")],
        [.init(index:23,name:"Room",range:0...2,unit:"×",detail:"Reverb amount for this app in Studio or Room. Zero removes the diffuse tail; 0–1 keeps the fitted range, and 1–2 adds a more audible wet tail. This does not create missing rear channels."),
         .init(index:26,name:"Decay",range:0.15...1.2,unit:" s",detail:"Length of the diffuse tail. Most obvious after a short sound stops; has no effect when Room amount is zero.")],
        [.init(index:8,name:"Bass",range:-12...6,unit:" dB",detail:"Low-frequency shelf gain."),
         .init(index:10,name:"Treble",range:-18...6,unit:" dB",detail:"High-frequency shelf gain."),
         .init(index:18,name:"Sides",range:-6...6,unit:" dB",detail:"Level of side speakers in multichannel input."),
         .init(index:19,name:"Rear",range:-6...6,unit:" dB",detail:"Level of rear speakers in multichannel input.")]
    ]
}
final class HeadBackend:@unchecked Sendable {
    typealias Create=@convention(c)(UnsafePointer<CChar>?,Double)->UnsafeMutableRawPointer?
    typealias Prepare=@convention(c)(UnsafeMutableRawPointer?,UnsafePointer<Float>?,Int32)->Int32
    typealias Process=@convention(c)(UnsafeMutableRawPointer?,UnsafePointer<Float>?,Int32,UnsafeMutablePointer<Float>?,Int32)->Void
    typealias Stereo=@convention(c)(UnsafeMutableRawPointer?,Float,Float,UnsafeMutablePointer<Float>?)->Void
    typealias Destroy=@convention(c)(UnsafeMutableRawPointer?)->Void
    typealias Ready=@convention(c)(UnsafeMutableRawPointer?)->Int32
    typealias Test=@convention(c)(UnsafeMutableRawPointer?,UnsafeMutablePointer<Float>?,Int32,Int32,Float)->Void
    typealias Angle=@convention(c)(UnsafeMutableRawPointer?)->Float
    static let shared=HeadBackend()
    let process:Process?
    let create:Create?,prepare:Prepare?,stereo:Stereo?,destroy:Destroy?,ready:Ready?,testInit:Ready?,test:Test?,angle:Angle?
    let data:URL
    private let library:UnsafeMutableRawPointer?
    init(){
        let local=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("build/Arcveil.app/Contents")
        let path=Bundle.main.privateFrameworksURL?.appendingPathComponent("libArcveilSpatial.dylib")
        let handle=dlopen((path.flatMap{FileManager.default.fileExists(atPath:$0.path) ? $0:nil} ?? local.appendingPathComponent("Frameworks/libArcveilSpatial.dylib")).path,RTLD_NOW|RTLD_LOCAL)
        library=handle
        data=Bundle.main.url(forResource:"kemar",withExtension:"head") ?? local.appendingPathComponent("Resources/kemar.head")
        func symbol<T>(_ name:String,_ type:T.Type)->T?{
            guard let handle,let value=dlsym(handle,name) else{return nil}
            return unsafeBitCast(value,to:type)
        }
        process=symbol("av_spatial_process",Process.self)
        create=symbol("av_spatial_create",Create.self);prepare=symbol("av_spatial_prepare",Prepare.self)
        stereo=symbol("av_spatial_stereo",Stereo.self);destroy=symbol("av_spatial_destroy",Destroy.self)
        ready=symbol("av_spatial_ready",Ready.self);testInit=symbol("av_spatial_test_init",Ready.self)
        test=symbol("av_spatial_test",Test.self);angle=symbol("av_spatial_test_angle",Angle.self)
    }
}
final class HeadRenderer:@unchecked Sendable {
    private let backend=HeadBackend.shared
    let context:UnsafeMutableRawPointer?
    private var last:SpatialTune?
    private let revision=Atomic<Int>(0)
    private let queue=DispatchQueue(label:"Arcveil.headphone.configuration",qos:.userInitiated)
    let channels=UnsafeMutablePointer<Float>.allocate(capacity:8)
    let pair=UnsafeMutablePointer<Float>.allocate(capacity:2)
    init(rate:Double,tune:SpatialTune?=nil){
        context=backend.create?(backend.data.path,rate)
        pair.initialize(repeating:0,count:2);channels.initialize(repeating:0,count:8)
        if let tune {last=tune;_ = prepare(tune)}
    }
    deinit{backend.destroy?(context);pair.deallocate();channels.deallocate()}
    private let preparedRoom=Atomic<UInt32>(0)
    private let preparedDecay=Atomic<UInt32>(0)
    var roomSettings:(Float,Float){(Float(bitPattern:preparedRoom.load(ordering:.relaxed)),Float(bitPattern:preparedDecay.load(ordering:.relaxed)))}
    var available:Bool {context != nil}
    var ready:Bool {backend.ready?(context) == 1}
    @discardableResult func prepare(_ tune:SpatialTune)->Bool {
        let value=tune.normalized
        let ok=value.values.withUnsafeBufferPointer { backend.prepare?(context,$0.baseAddress,29) == 1 }
        if ok {preparedRoom.store(value.values[23].bitPattern,ordering:.relaxed);preparedDecay.store(value.values[26].bitPattern,ordering:.relaxed)}
        return ok
    }
    func request(_ tune:SpatialTune) {
        let tune=tune.normalized
        guard last != tune else{return}
        last=tune
        let ticket=revision.wrappingAdd(1,ordering:.relaxed).newValue
        queue.asyncAfter(deadline:.now()+0.08){[self] in
            guard revision.load(ordering:.relaxed)==ticket else{return}
            _ = prepare(tune)
        }
    }
    @inline(__always) func multichannel(_ input:UnsafePointer<Float>,sideFirst:Bool)->(Float,Float){
        for c in 0..<8 {channels[c]=input[sideFirst && c>=4 ? (c<6 ? c+2:c-2):c]}
        backend.process?(context,channels,8,pair,1)
        return (pair[0],pair[1])
    }
    @inline(__always) func drain(){
        for c in 0..<8 {channels[c]=0}
        backend.process?(context,channels,8,pair,1)
    }
    @inline(__always) func downmix(_ input:UnsafePointer<Float>,sideFirst:Bool)->(Float,Float){
        func clean(_ i:Int)->Float {input[i].isFinite ? max(-8,min(8,input[i])):0}
        return ((clean(0)+0.7071*(clean(2)+clean(4)+clean(6))+0.5*clean(3))*0.33,
                (clean(1)+0.7071*(clean(2)+clean(5)+clean(7))+0.5*clean(3))*0.33)
    }
    @inline(__always) func frame(_ left:Float,_ right:Float)->(Float,Float){
        backend.stereo?(context,left,right,pair)
        return (pair[0],pair[1])
    }
}
