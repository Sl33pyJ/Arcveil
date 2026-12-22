#pragma once
#include <cmath>
#include <algorithm>
#include <array>
#include "kernels.h"

struct Mix { int mode=0; float volume=.75f,depth=.5f,width=1; };

// The stream format is fixed at stereo float32 / 48 kHz. The server resamples devices.
class Room {
    float gain,room=0,spread=1,cross=0,limit=1;
    struct Ear {
        float bass=0,upper=0,shade=0;
        std::array<float,4096> ring{};
        void push(int pos,float x) {
            static const auto pole=[](double hz){return float(1-exp(-6.283185307*hz/48000));};
            static const float lo=pole(230),hi=pole(6200),sh=pole(1350);
            bass+=lo*(x-bass);
            upper+=hi*(x-upper);
            ring[pos]=ring[pos+2048]=upper-bass;
            shade+=sh*(ring[(pos-14)&2047]-shade);
        }
    } left,right;
    int pos=0;
    static constexpr float smooth=0.002600779f;
    static void ease(float &v,float target) {
        v+=smooth*(target-v);
        if(std::abs(v-target)<.00005f) v=target;
    }
public:
    explicit Room(float initial=1):gain(initial){}
    void process(float &l,float &r,const Mix &m) {
        auto clean=[](float v){return std::isfinite(v)?std::clamp(v,-8.f,8.f):0.f;};
        l=clean(l); r=clean(r);
        ease(gain,m.volume);
        bool wet=m.mode>=2;
        if(wet || room || cross || spread!=1) {
            float depth=wet?m.depth:0;
            ease(room,depth*(m.mode==3?.23f:.14f));
            ease(cross,.19f*depth);
            ease(spread,wet?m.width+(m.mode==3?.12f:0):1);
            if(!wet && !room && !cross && spread==1) {
                left={}; right={}; pos=0;
            } else {
                left.push(pos,l); right.push(pos,r);
                float diff=((l-left.bass)-(r-right.bass))*.5f*(spread-1)+cross*(right.shade-left.shade);
                float a=0,b=0;
                constexpr int delay[]={370,830,581};
                constexpr float scale[]={1,.65f,.46f};
                for(int wall=0;wall<3;wall++) {
                    int start=pos+2048-delay[wall]-139;
                    float x=0,y=0;
                    for(int i=0;i<140;i++) {
                        float u=left.ring[start+i],v=right.ring[start+i];
                        x+=u*ir[wall][0][i]+v*ir[wall][1][i];
                        y+=v*ir[wall][0][i]+u*ir[wall][1][i];
                    }
                    a+=x*scale[wall]; b+=y*scale[wall];
                }
                l+=diff+room*a; r+=-diff+room*b;
                pos=(pos+1)&2047;
            }
        }
        l*=gain; r*=gain;
        float cap=wet?.96f:1,peak=std::max(std::abs(l),std::abs(r));
        float required=peak>cap?cap/peak:1;
        limit=wet?std::min(required,limit+smooth*.2f*(1-limit)):required;
        if(required==1 && limit>.99977f) limit=1;
        l*=limit; r*=limit;
    }
};
