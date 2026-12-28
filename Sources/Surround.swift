import SwiftUI
import AVFoundation
import AudioToolbox
import Synchronization

final class PreviewRender:@unchecked Sendable {
    let head:HeadRenderer
    let plain=Atomic<Bool>(false)
    let gain=Atomic<UInt32>(Float(0.12).bitPattern)
    let scratch=UnsafeMutablePointer<Float>.allocate(capacity:16384)
    init(_ head:HeadRenderer){self.head=head;scratch.initialize(repeating:0,count:16384)}
    deinit{scratch.deallocate()}
    func render(_ count:Int,_ buffers:UnsafeMutablePointer<AudioBufferList>)->OSStatus{
        let list=UnsafeMutableAudioBufferListPointer(buffers)
        guard count<=8192,list.count==2 else {
            for b in list {if let data=b.mData{memset(data,0,Int(b.mDataByteSize))}}
            return noErr
        }
        HeadBackend.shared.test?(head.context,scratch,Int32(count),plain.load(ordering:.relaxed) ? 0:1,Float(bitPattern:gain.load(ordering:.relaxed)))
        for channel in 0..<2 {
            guard let out=list[channel].mData?.assumingMemoryBound(to:Float.self) else{continue}
            for i in 0..<count {out[i]=scratch[i*2+channel]}
        }
        return noErr
    }
}
@MainActor final class SurroundTest:ObservableObject {
    static let shared=SurroundTest()
    @Published var playing=false
    @Published var busy=false
    @Published var angle:Double=0
    @Published var error=""
    private var engine:AVAudioEngine?
    private var render:PreviewRender?
    private var timer:Timer?
    private var token=UUID()
    func start(_ tune:SpatialTune,level:Double=0.12){
        if playing {stop();return}
        guard !busy else{return}
        busy=true;error=""
        let request=UUID();token=request
        DispatchQueue.global(qos:.userInitiated).async {
            let head=HeadRenderer(rate:48000,tune:tune)
            let ok=head.ready && HeadBackend.shared.testInit?(head.context)==1
            Task { @MainActor in
                guard self.token==request else{return}
                self.busy=false
                guard ok else{self.error="The bundled headphone renderer could not start.";return}
                let state=PreviewRender(head),engine=AVAudioEngine()
                state.gain.store(Float(max(0,min(0.3,level))).bitPattern,ordering:.relaxed)
                guard let destination=Outputs.devices().first(where:{$0.id==Outputs.playback() && !$0.virtual}),let unit=engine.outputNode.audioUnit else{self.error="Connect headphones or speakers for the test.";return}
                var device=destination.id
                guard AudioUnitSetProperty(unit,kAudioOutputUnitProperty_CurrentDevice,kAudioUnitScope_Global,0,&device,4)==noErr else{self.error="Could not select the listening output for the test.";return}
                let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
                let source=AVAudioSourceNode(format:format){_,_,count,buffers in state.render(Int(count),buffers)}
                engine.attach(source);engine.connect(source,to:engine.mainMixerNode,format:format)
                do{try engine.start()}catch{self.error=error.localizedDescription;return}
                self.render=state;self.engine=engine;self.playing=true
                self.timer=Timer.scheduledTimer(withTimeInterval:0.05,repeats:true){[weak controller=self] _ in
                    Task { @MainActor in
                        guard let controller,let state=controller.render else{return}
                        controller.angle=Double(HeadBackend.shared.angle?(state.head.context) ?? 0)
                    }
                }
            }
        }
    }
    func update(_ tune:SpatialTune){render?.head.request(tune)}
    func compare(_ plain:Bool){render?.plain.store(plain,ordering:.relaxed)}
    func level(_ value:Double){render?.gain.store(Float(value).bitPattern,ordering:.relaxed)}
    func stop(){
        token=UUID();busy=false;timer?.invalidate();timer=nil
        engine?.stop();engine=nil;render=nil;playing=false
    }
}
struct SurroundOrbit:View {
    let tune:SpatialTune,angle:Double
    @Environment(\.ink) var palette
    var angles:[Double] {
        let v=tune.normalized.values
        return [0,Double(v[12]),Double(v[13]),Double(v[14]),360-Double(v[14]),360-Double(v[13]),360-Double(v[12])]
    }
    var active:Int {
        let base=[0.0,30,90,150,210,270,330]
        return base.enumerated().min{abs($0.element-angle)<abs($1.element-angle)}?.offset ?? 0
    }
    var body:some View {
        GeometryReader { geo in
            let center=CGPoint(x:geo.size.width/2,y:geo.size.height/2),radius=min(geo.size.width,geo.size.height)/2-12
            ZStack {
                Canvas { context,_ in
                    context.stroke(Path(ellipseIn:CGRect(x:center.x-radius,y:center.y-radius,width:radius*2,height:radius*2)),with:.color(palette[.text].opacity(0.10)),style:StrokeStyle(lineWidth:1,dash:[3,5]))
                    for (i,a) in angles.enumerated(){
                        let radians=a*Double.pi/180
                        let p=CGPoint(x:center.x+sin(radians)*radius,y:center.y-cos(radians)*radius)
                        var line=Path();line.move(to:center);line.addLine(to:p)
                        context.stroke(line,with:.color(palette.accent.opacity(i==active ? 0.32:0.09)),lineWidth:1)
                        context.fill(Path(ellipseIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8)),with:.color(i==active ? palette.accent:palette[.text].opacity(0.25)))
                    }
                }
                Image(systemName:"headphones").foregroundStyle(palette[.text].opacity(0.8)).position(center)
            }
        }.frame(height:104).accessibilityLabel("Virtual speaker positions")
    }
}
struct SurroundTuner:View {
    @Binding var tune:SpatialTune
    var multichannel=false
    var reference:SpatialTune = .fitted
    @State private var group=0
    @State private var plain=false
    @State private var level=0.12
    @ObservedObject private var test=SurroundTest.shared
    @Environment(\.ink) var palette
    var body:some View {
        VStack(spacing:9){
            HStack {
                Text("Headphone room").font(.callout.weight(.semibold))
                Info("Headphone room","Measured ear filters position virtual speakers. Stereo apps provide the front pair only. The test uses seven discrete surround speakers. Keep already binaural game audio on Native to preserve its existing positioning.")
                Spacer()
                Button(test.playing ? "Stop test":test.busy ? "Preparing…":"Listen"){if !test.playing{plain=false;level=0.12};test.start(tune)}.buttonStyle(Bloom(color:palette.accent)).disabled(test.busy)
            }
            if test.playing {
                SurroundOrbit(tune:tune,angle:test.angle)
                HStack {
                    Button("Surround"){plain=false;test.compare(false)}.buttonStyle(Bloom(color:palette.accent)).foregroundStyle(plain ? palette[.text]:palette.accent)
                    Button("Plain"){plain=true;test.compare(true)}.buttonStyle(Bloom(color:palette.accent)).foregroundStyle(plain ? palette.accent:palette[.text])
                    Spacer()
                    Text("Test level").font(.caption).foregroundStyle(.secondary)
                    Fader(value:$level,range:0...0.3,tint:palette.accent).frame(width:70).accessibilityLabel("Test level")
                }.onChange(of:level){test.level(level)}
            }
            HStack(spacing:3){
                ForEach(SpatialKnob.groups.indices,id:\.self){i in
                    Button{group=i}label:{
                        Text(SpatialKnob.groups[i]).font(.system(size:10,weight:.medium)).frame(maxWidth:.infinity).padding(.vertical,6)
                            .foregroundStyle(group==i ? palette.accent:palette[.text].opacity(0.7))
                            .background(palette.accent.opacity(group==i ? 0.12:0),in:Capsule()).contentShape(Rectangle())
                    }.buttonStyle(Bloom(color:palette.accent))
                }
            }.background(palette[.text].opacity(0.035),in:Capsule())
            ForEach(SpatialKnob.controls[group]){knob in
                HStack(spacing:5){
                    Text(knob.name).font(.caption).frame(width:52,alignment:.leading)
                    Info(knob.name,knob.detail)
                    Fader(value:Binding(get:{Double(tune.normalized.values[knob.index])},set:{tune.set(knob.index,$0)}),range:knob.range,tint:palette.accent,step:knob.unit=="°" ? 1:0.01,percentage:false)
                        .accessibilityLabel(knob.name)
                    Text(String(format:knob.unit=="°" ? "%.0f%@":"%.2f%@",Double(tune.normalized.values[knob.index]),knob.unit))
                        .monospacedDigit().font(.caption).frame(width:55,alignment:.trailing)
                    Button {tune.reset([knob.index],to:reference)} label:{Image(systemName:"arrow.counterclockwise").font(.system(size:10)).frame(width:22,height:22)}
                        .buttonStyle(Bloom(color:palette.accent)).help("Restore only this value")
                        .accessibilityLabel("Reset \(knob.name) to default")
                }
            }
            HStack {
                Text(multichannel ? "Discrete 7.1 · headphone rendering":"Stereo capture · virtual front pair").font(.system(size:10)).foregroundStyle(.secondary)
                Spacer()
                Button("Reset \(SpatialKnob.groups[group])"){tune.reset(SpatialKnob.controls[group].map(\.index),to:reference)}.font(.caption).buttonStyle(Bloom(color:palette.accent))
            }
            if !test.error.isEmpty {Text(test.error).font(.caption).foregroundStyle(.orange)}
        }.onChange(of:tune){test.update(tune)}
    }
}
