#include "../Spatial.h"
#include "../defaults.h"
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
int main(int argc,char **argv){
    if(argc<2)return 2;
    void *m=av_spatial_create(argv[1],48000);
    if(!m || !av_spatial_prepare(m,NULL,0))return 3;
    if(argc==3 && !strcmp(argv[2],"--reference")){
        for(int i=0;i<20000;i++){
            float in[8]={0},out[2];
            if(i==0)in[0]=.2f;
            if(i==3000)in[5]=.17f;
            if(i==6000)in[2]=.12f;
            if(i<6000)in[7]=.07f*sinf(i*.08f);
            av_spatial_process(m,in,8,out,1);fwrite(out,sizeof(float),2,stdout);
        }
        av_spatial_destroy(m);return 0;
    }
    void *quiet=av_spatial_create(argv[1],48000);av_spatial_prepare(quiet,NULL,0);
    float input[512]={0},out[512],silent[512]={0},silence[512];
    input[0]=.4f;
    av_spatial_process(m,input,2,out,256);
    av_spatial_process(quiet,silent,2,silence,256);
    int changed=0;for(int i=0;i<512;i++){if(out[i]!=input[i])changed=1;if(silence[i]!=0)return 4;}
    if(!changed)return 5;
    float knobs[29];memcpy(knobs,fitted_values,sizeof knobs);
    knobs[0]=NAN;if(av_spatial_prepare(m,knobs,29))return 6;
    av_spatial_destroy(m);av_spatial_destroy(quiet);
    double rates[]={44100,48000,96000,192000};
    for(int r=0;r<4;r++){
        m=av_spatial_create(argv[1],rates[r]);if(!m || !av_spatial_prepare(m,NULL,0))return 7;
        for(int n=0;n<40;n++){
            for(int i=0;i<512;i++)input[i]=.04f*sinf((n*512+i)*.15f);
            if(n%7==0){
                memcpy(knobs,fitted_values,sizeof knobs);knobs[12]=30+n;knobs[23]=n*.04f;
                if(!av_spatial_prepare(m,knobs,29))return 8;
            }
            av_spatial_process(m,input,2,out,256);
            for(int i=0;i<512;i++)if(!isfinite(out[i]) || fabsf(out[i])>4)return 9;
        }
        av_spatial_destroy(m);
    }
    m=av_spatial_create(argv[1],48000);av_spatial_prepare(m,NULL,0);
    if(!av_spatial_test_init(m))return 10;
    float firstAngle=av_spatial_test_angle(m);int moved=0;
    for(int i=0;i<1000;i++){
        av_spatial_test(m,out,256,i%2,.12f);
        if(av_spatial_test_angle(m)!=firstAngle)moved=1;
        for(int j=0;j<512;j++)if(!isfinite(out[j]) || fabsf(out[j])>1)return 11;
    }
    if(!moved)return 12;
    av_spatial_destroy(m);
    puts("PASS independent instances, live reconfiguration, four sample rates and rotating 7.1 preview");
}
