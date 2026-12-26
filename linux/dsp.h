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
    std::array<float,29> profile()const{
        auto a=tuning;
        if(!customized && mode==3){a[23]=2;a[26]=.8755888f;}
        return a;
    }
};
class Room {
    void *head=nullptr;
    Mix prior;
    bool configured=false;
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
    void process(float &l,float &r,const Mix &m){
        auto clean=[](float v){return std::isfinite(v)?std::clamp(v,-8.f,8.f):0.f;};
        l=clean(l);r=clean(r);
        bool wet=m.mode>=2;
        if(wet && (!configured || prior.mode!=m.mode || prior.customized!=m.customized || prior.tuning!=m.tuning)){
            auto values=m.profile();
            configured=av_spatial_prepare(head,values.data(),29);
            prior=m;
        }
        ease(gain,m.volume);
        ease(blend,wet && av_spatial_ready(head)?1:0);
        if(blend>0){float out[2];av_spatial_stereo(head,l,r,out);l+=(out[0]-l)*blend;r+=(out[1]-r)*blend;}
        l*=gain;r*=gain;
        float cap=wet?.96f:1,peak=std::max(std::abs(l),std::abs(r));
        float required=peak>cap?cap/peak:1;
        limit=wet?std::min(required,limit+smooth*.2f*(1-limit)):required;
        if(required==1 && limit>.99977f)limit=1;
        l*=limit;r*=limit;
    }
};
