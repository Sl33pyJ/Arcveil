#pragma once
#include <cmath>
#include <algorithm>
#include <array>
#include "kernels.h"

#include "../Core/Spatial.h"
#include "../Core/defaults.h"
#include <cstdlib>
#include <cstring>

struct Mix {
    int mode=0;
    float volume=.75f,depth=.5f,width=1;
    std::array<float,29> tuning=[]{std::array<float,29>a;std::copy(std::begin(fitted_values),std::end(fitted_values),a.begin());return a;}();
    bool customized=false;
    bool discrete=false,sideFirst=false;
    std::array<float,29> profile()const{
        auto a=tuning;
        if(!customized && mode==3){a[23]=2;a[26]=.8755888f;}
        return a;
    }
};
class Room {
    void *head=nullptr;
    Mix prior;
    bool configured=false,wasSpatial=false;
    int drainFrames=0;
    float gain,blend=0,limit=1;
    static constexpr float smooth=.002600779f;
    static void ease(float &v,float target){
        v+=smooth*(target-v);
        if(std::abs(v-target)<.00005f)v=target;
    }
public:
    explicit Room(float initial=1,const char *file=nullptr):gain(initial){
        if(!file)file=std::getenv("ARCVEIL_HEAD_DATA");
        head=av_spatial_create(file?file:"../Core/Data/kemar.head",48000);
    }
    ~Room(){av_spatial_destroy(head);}
    Room(const Room&)=delete;
    bool available()const{return head!=nullptr;}
    bool prepare(const Mix &m){
        if(m.mode<2)return true;
        if(configured && prior.mode==m.mode && prior.customized==m.customized && prior.tuning==m.tuning)return true;
        auto values=m.profile();
        bool ok=av_spatial_prepare(head,values.data(),29);
        if(ok){configured=true;prior=m;}
        return ok;
    }
    void frame(const float *input,float &l,float &r,const Mix &m,int channels=2){
        l=input[0];r=input[1];
        auto clean=[](float v){return std::isfinite(v)?std::clamp(v,-8.f,8.f):0.f;};
        l=clean(l);r=clean(r);
        float canonical[8]={0};
        if(channels==8){
            for(int c=0;c<8;c++)canonical[c]=clean(input[m.sideFirst && c>=4 ? (c<6?c+2:c-2):c]);
            l=(canonical[0]+.7071f*(canonical[2]+canonical[4]+canonical[6])+.5f*canonical[3])*.33f;
            r=(canonical[1]+.7071f*(canonical[2]+canonical[5]+canonical[7])+.5f*canonical[3])*.33f;
        }
        bool wet=m.mode>=2;
        if(wasSpatial && !wet)drainFrames=96000;
        wasSpatial=wet;
        if(wet)prepare(m);
        ease(gain,m.volume);
        ease(blend,wet && av_spatial_ready(head)?1:0);
        if(blend>0){float out[2];if(channels==8)av_spatial_process(head,canonical,8,out,1);else av_spatial_stereo(head,l,r,out);l+=(out[0]-l)*blend;r+=(out[1]-r)*blend;}
        if(blend==0 && drainFrames>0){float zero[8]={0},out[2];av_spatial_process(head,zero,8,out,1);--drainFrames;}
        l*=gain;r*=gain;
        float cap=wet?.96f:1,peak=std::max(std::abs(l),std::abs(r));
        float required=peak>cap?cap/peak:1;
        limit=wet?std::min(required,limit+smooth*.2f*(1-limit)):required;
        if(required==1 && limit>.99977f)limit=1;
        l*=limit;r*=limit;
    }
    void process(float &l,float &r,const Mix &m){float in[2]={l,r};frame(in,l,r,m);}
};
