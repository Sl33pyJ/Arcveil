#ifndef ARCVEIL_SPATIAL_H
#define ARCVEIL_SPATIAL_H
#ifdef __cplusplus
extern "C" {
#endif
/* Interleaved float input. 8-channel order FL FR FC LFE BL BR SL SR.
   Configure on a non-audio thread. Each manager has one render thread. */
void *av_spatial_create(const char *head_file,double sample_rate);
int av_spatial_prepare(void *manager,const float *knobs,int count);
void av_spatial_process(void *manager,const float *input,int channels,float *output,int frames);
void av_spatial_stereo(void *manager,float left,float right,float *output);
void av_spatial_destroy(void *manager);
int av_spatial_ready(void *manager);
int av_spatial_test_init(void *manager);
void av_spatial_test(void *manager,float *output,int frames,int surround,float gain);
float av_spatial_test_angle(void *manager);
#ifdef __cplusplus
}
#endif
#endif
