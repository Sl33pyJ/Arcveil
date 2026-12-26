import Foundation
import CoreAudio
@main struct BufferLayouts {
 static func list(_ count:Int)->UnsafeMutablePointer<AudioBufferList>{
    let p=UnsafeMutableRawPointer.allocate(byteCount:MemoryLayout<AudioBufferList>.size+max(0,count-1)*MemoryLayout<AudioBuffer>.size,alignment:MemoryLayout<AudioBufferList>.alignment).assumingMemoryBound(to:AudioBufferList.self)
    p.pointee.mNumberBuffers=UInt32(count);return p
 }
 static func main(){
    let engine=Space(rate:48000,mix:Mix(mode:0,volume:1)),bridge=RouteBuffers(engine:engine,channels:2,sideFirst:false)
    let input=list(1),output=list(2),empty=list(0)
    let source=UnsafeMutablePointer<Float>.allocate(capacity:16),left=UnsafeMutablePointer<Float>.allocate(capacity:8),right=UnsafeMutablePointer<Float>.allocate(capacity:8)
    defer{source.deallocate();left.deallocate();right.deallocate();input.deallocate();output.deallocate();empty.deallocate()}
    for i in 0..<8{source[2*i]=Float(i)*0.01;source[2*i+1] = -Float(i)*0.02}
    UnsafeMutableAudioBufferListPointer(input)[0]=AudioBuffer(mNumberChannels:2,mDataByteSize:64,mData:source)
    let buffers=UnsafeMutableAudioBufferListPointer(output)
    buffers[0]=AudioBuffer(mNumberChannels:1,mDataByteSize:32,mData:left);buffers[1]=AudioBuffer(mNumberChannels:1,mDataByteSize:32,mData:right)
    bridge.render(input,output)
    for i in 0..<8{precondition(left[i]==source[2*i] && right[i]==source[2*i+1])}
    output.pointee.mNumberBuffers=1
    bridge.render(input,output)
    for i in 0..<8{precondition(left[i]==(source[2*i]+source[2*i+1])*0.5)}
    output.pointee.mNumberBuffers=2
    bridge.render(empty,output)
    precondition(!engine.incompatible.load(ordering:.relaxed))
    for i in 0..<8{precondition(left[i]==0 && right[i]==0)}
    print("PASS planar and mono headphone output and transient empty callbacks")
 }
}
