#include "../Upstream/surround_model.h"
#include "../defaults.h"
int main(int argc,char **argv){
    if(argc!=2 || !load_head(argv[1]))return 2;
    for(int k=0;k<29;k++)K[k].v=fitted_values[k];
    configure();
    for(int i=0;i<20000;i++){
        float in[8]={0},out[2];
        if(i==0)in[0]=.2f;
        if(i==3000)in[5]=.17f;
        if(i==6000)in[2]=.12f;
        if(i<6000)in[7]=.07f*sinf(i*.08f);
        frame(in,out);fwrite(out,sizeof(float),2,stdout);
    }
}
