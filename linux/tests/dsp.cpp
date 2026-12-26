#include "../dsp.h"
#include <cassert>
#include <cstdio>
int main() {
    Room a,b;
    Mix flat{0,1,.5f,1}, film{3,1,.8f,1.15f};
    float energy=0;
    for(int i=0;i<24000;i++) {
        float l=i==12000?.5f:0,r=0;
        float x=l,y=r;
        a.process(x,y,film);
        if(i>12250) energy+=fabs(x)+fabs(y);
        b.process(l,r,flat);
        assert(l==(i==12000?.5f:0) && r==0);
    }
    assert(energy>.01);
    for(int i=0;i<9600;i++){
        float l=9,r=-7;
        a.process(l,r,film);
        assert(fabs(l)<=.96001 && fabs(r)<=.96001);
    }
    for(int i=0;i<14400;i++) {
        float l=.3f,r=.2f;
        a.process(l,r,flat);
        if(i>14000) assert(l==.3f && r==.2f);
    }
    for(int i=0;i<10000;i++){
        float l=.2f,r=.3f;
        b.process(l,r,Mix{1,1,.9f,.7f});
        assert(l==.2f && r==.3f);
    }
    puts("PASS independent stereo, room tail, protection, Direct reset, Native");
}
