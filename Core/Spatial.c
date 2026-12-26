/* Arcveil instance and streaming adaptation. Upstream notices in NOTICE.txt. */
#include "Spatial.h"
#include <stdatomic.h>
#include <pthread.h>
#include <stdint.h>
#include "model.h"
#include "defaults.h"

struct manager {
    double rate;
    _Atomic(struct model *) pending,retired;
    struct model *active,*fading;
    unsigned fade,fade_frames;
    _Atomic int ready;
    float *clip;
    struct sig sequence;
    uint64_t test_position;
    _Atomic float angle;
    float test_mix,test_gain;
};
static pthread_mutex_t configure_lock=PTHREAD_MUTEX_INITIALIZER;
static int head_loaded=0;

static void release_model(struct model *m){
    if(!m)return;
    for(int i=0;i<4;i++)free(m->fdn[i]);
    free(m);
}
static void reclaim(struct manager *m){
    struct model *old=atomic_exchange_explicit(&m->retired,NULL,memory_order_acq_rel);
    while(old){struct model *next=old->next_retired;release_model(old);old=next;}
}
static void retire(struct manager *m,struct model *old){
    struct model *head=atomic_load_explicit(&m->retired,memory_order_acquire);
    do{old->next_retired=head;}while(!atomic_compare_exchange_weak_explicit(&m->retired,&head,old,memory_order_release,memory_order_acquire));
}
void *av_spatial_create(const char *file,double rate){
    if(!file || !isfinite(rate) || rate<8000 || rate>384000)return NULL;
    pthread_mutex_lock(&configure_lock);
    if(!head_loaded)head_loaded=load_head(file);
    int ok=head_loaded;
    pthread_mutex_unlock(&configure_lock);
    if(!ok)return NULL;
    struct manager *m=calloc(1,sizeof *m);
    if(m){
        atomic_init(&m->pending,NULL);atomic_init(&m->retired,NULL);
        atomic_init(&m->ready,0);atomic_init(&m->angle,0);
        m->rate=rate;m->fade_frames=(unsigned)(rate*.035);m->test_mix=1;
    }
    return m;
}
static float sinc(float x){return fabsf(x)<1e-6f?1:sinf((float)M_PI*x)/((float)M_PI*x);}
static int adapt_rate(struct model *m,double rate){
    if(rate==48000)return 1;
    double ratio=rate/48000.;
    float *temp=malloc((TAPS+64)*sizeof(float));
    if(!temp)return 0;
    for(int s=0;s<SRC;s++){
        int n=m->F[s].taps;
        if(!n)continue;
        int target=(int)ceil(n*ratio);
        if(target>TAPS+64){free(temp);return 0;}
        for(int e=0;e<2;e++){
            memcpy(temp,m->F[s].h[e],n*sizeof(float));
            memset(m->F[s].h[e],0,sizeof m->F[s].h[e]);
            double cutoff=fmin(1.,ratio);
            for(int j=0;j<target;j++){
                double x=j/ratio,sum=0,weight=0;
                int radius=(int)ceil(12/cutoff);
                for(int k=(int)floor(x)-radius;k<=(int)floor(x)+radius;k++){
                    double d=(x-k)*cutoff;
                    if(fabs(d)>=12)continue;
                    double w=sinc((float)d)*(.5+.5*cos(M_PI*d/12))*cutoff;
                    weight+=w;
                    if(k>=0 && k<n)sum+=temp[k]*w;
                }
                m->F[s].h[e][j]=(float)(fabs(weight)>1e-12?sum/weight/ratio:0);
            }
        }
        m->F[s].taps=target;
    }
    free(temp);
    for(int c=0;c<8;c++){
        m->delay_s[c]=(int)llround(m->delay_s[c]*ratio);
        for(int i=0;i<3;i++)m->refl_delay[c][i]=(int)llround(m->refl_delay[c][i]*ratio);
    }
    m->tail_delay=(int)llround(m->tail_delay*ratio);
    m->lp_k=1-expf(-2*(float)M_PI*m->knobs[24]/rate);
    m->fdn_k=1-expf(-2*(float)M_PI*m->knobs[25]/rate);
    for(int i=0;i<4;i++){
        int n=(int)llround(m->fdn_len[i]*ratio);
        free(m->fdn[i]);m->fdn_len[i]=n;m->fdn_pos[i]=0;
        m->fdn[i]=calloc((size_t)n,sizeof(float));
        if(!m->fdn[i])return 0;
    }
    return 1;
}
int av_spatial_prepare(void *opaque,const float *knobs,int count){
    struct manager *manager=opaque;
    if(!manager || (knobs && count!=29))return 0;
    static const float low[29]={.5,.3,0,0,0,0,0,0,-12,20,-18,2000,20,60,110,-30,-30,-30,-6,-6,0,0,0,0,100,100,.15,0,0};
    static const float high[29]={1.5,1.5,2,2,2,2,3000,1.5,6,400,6,12000,70,120,170,30,45,45,6,6,0,0,1,2,12000,12000,1.2,20,1};
    const float *values=knobs?knobs:fitted_values;
    for(int i=0;i<29;i++)if(!isfinite(values[i]) || values[i]<low[i] || values[i]>high[i])return 0;
    struct model *m=calloc(1,sizeof *m);
    if(!m)return 0;
    memcpy(m->knobs,values,sizeof m->knobs);
    pthread_mutex_lock(&configure_lock);
    state=m;configure();state=NULL;
    pthread_mutex_unlock(&configure_lock);
    for(int i=0;i<4;i++)if(!m->fdn[i]){release_model(m);return 0;}
    if(!adapt_rate(m,manager->rate)){release_model(m);return 0;}
    reclaim(manager);
    struct model *old=atomic_exchange_explicit(&manager->pending,m,memory_order_acq_rel);
    release_model(old);
    atomic_store_explicit(&manager->ready,1,memory_order_release);
    return 1;
}
static void next_frame(struct manager *m,const float *input,int channels,float *output){
    if(!m->fading){
        struct model *next=atomic_exchange_explicit(&m->pending,NULL,memory_order_acq_rel);
        if(next){m->fading=m->active;m->active=next;m->fade=0;}
    }
    float in[8]={0};
    for(int i=0;i<channels;i++)in[i]=isfinite(input[i])?fmaxf(-8,fminf(8,input[i])):0;
    if(!m->active){output[0]=in[0];output[1]=in[1];return;}
    state=m->active;state->channels=channels;frame(in,output);
    if(m->fading){
        float before[2];state=m->fading;state->channels=channels;frame(in,before);
        float t=(float)m->fade/(float)m->fade_frames;t=t*t*(3-2*t);
        output[0]=before[0]+(output[0]-before[0])*t;
        output[1]=before[1]+(output[1]-before[1])*t;
        if(++m->fade>=m->fade_frames){retire(m,m->fading);m->fading=NULL;}
    }
}
void av_spatial_process(void *opaque,const float *input,int channels,float *output,int frames){
    struct manager *m=opaque;
    if(!m || !input || !output || frames<0 || (channels!=2 && channels!=8))return;
    for(int i=0;i<frames;i++)next_frame(m,input+i*channels,channels,output+i*2);
}
void av_spatial_stereo(void *opaque,float left,float right,float *output){
    if(!opaque){output[0]=left;output[1]=right;return;}
    float input[2]={left,right};next_frame(opaque,input,2,output);
}
int av_spatial_ready(void *opaque){return opaque?atomic_load_explicit(&((struct manager*)opaque)->ready,memory_order_acquire):0;}
void av_spatial_destroy(void *opaque){
    struct manager *m=opaque;if(!m)return;
    reclaim(m);release_model(m->active);release_model(m->fading);
    release_model(atomic_exchange(&m->pending,NULL));
    free(m->clip);free(m);
}
int av_spatial_test_init(void *opaque){
    struct manager *m=opaque;
    if(!m || m->rate!=48000)return 0;
    if(m->clip)return 1;
    int n=9600,fade_in=48,fade_out=n*2/5;
    m->clip=malloc(n*sizeof(float));if(!m->clip)return 0;
    static const float frequency[]={540,1310,2870,5900},decay[]={.040,.028,.018,.010},level[]={1,.7,.5,.35};
    uint32_t seed=0x02f6e2b1;float rumble=0,peak=0,k=1-expf(-2*(float)M_PI*80/48000);
    for(int i=0;i<n;i++){
        float t=i/48000.f;seed=seed*1664525u+1013904223u;
        float v=.9f*((float)(seed>>8)/8388608.f-1)*expf(-t/.006f);
        for(int j=0;j<4;j++)v+=level[j]*sinf(2*(float)M_PI*frequency[j]*t)*expf(-t/decay[j]);
        rumble+=k*(v-rumble);v-=rumble;
        if(i<fade_in)v*=i/(float)fade_in;
        if(i>fade_out)v*=.5f+.5f*cosf((float)M_PI*(i-fade_out)/(n-fade_out));
        m->clip[i]=v;if(fabsf(v)>peak)peak=fabsf(v);
    }
    for(int i=0;i<n;i++)m->clip[i]*=.6f/peak;
    sig_init(&m->sequence,m->clip,n,48000);
    return 1;
}
void av_spatial_test(void *opaque,float *output,int frames,int surround,float gain){
    struct manager *m=opaque;if(!m || !m->clip)return;
    float target=surround?1:0;
    gain=fmaxf(0,fminf(.5f,gain));
    for(int i=0;i<frames;i++){
        float in[8],processed[2];
        if(m->test_position>=m->sequence.total){m->test_position=0;m->sequence.next=0;}
        int hit=sig_hit_at(&m->sequence,m->test_position);
        sig_frame(&m->sequence,m->test_position++,in);
        if(hit>=0)atomic_store_explicit(&m->angle,m->sequence.hit[hit].az,memory_order_relaxed);
        next_frame(m,in,8,processed);
        float dry[2]={in[0]+.7071f*(in[2]+in[4]+in[6]),in[1]+.7071f*(in[2]+in[5]+in[7])};
        m->test_mix+=(target-m->test_mix)*.004f;m->test_gain+=(gain-m->test_gain)*.004f;
        output[2*i]=(processed[0]*m->test_mix+dry[0]*(1-m->test_mix))*m->test_gain;
        output[2*i+1]=(processed[1]*m->test_mix+dry[1]*(1-m->test_mix))*m->test_gain;
    }
}
float av_spatial_test_angle(void *opaque){return opaque?atomic_load_explicit(&((struct manager*)opaque)->angle,memory_order_relaxed):0;}
