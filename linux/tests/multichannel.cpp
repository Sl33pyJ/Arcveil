#include "../audio.h"
#include <cassert>
#include <atomic>
#include <thread>
#include <cstdio>
int main(int argc,char **argv){
 if(argc==6)return bridge(argv[2],argv[3],argv[4],atoi(argv[5]));
 QCoreApplication app(argc,argv);qputenv("ARCVEIL_HEAD_DATA","../Core/Data/kemar.head");
 auto snapshot=scan();assert(snapshot.valid && snapshot.output=="TestOutput");
 AppAudio source;source.key="eightchannelcheck";source.name="Eight channel check";
 Mix mix;mix.mode=2;mix.volume=.12f;mix.discrete=true;
 Route route;assert(route.start(source,snapshot.output,mix));assert(route.channels==8);
 route.worker.waitForBytesWritten(1000);
 pa_sample_spec inSpec{PA_SAMPLE_FLOAT32NE,48000,8},outSpec{PA_SAMPLE_FLOAT32NE,48000,2};pa_channel_map map;
 pa_channel_map_parse(&map,"front-left,front-right,front-center,lfe,rear-left,rear-right,side-left,side-right");
 pa_buffer_attr attr{8192,4096,UINT32_MAX,1024,1024};int error=0;
 auto sender=pa_simple_new(nullptr,"Discrete Eight Channel Test",PA_STREAM_PLAYBACK,route.sink.toUtf8(),"Known eight-channel source",&inSpec,&map,&attr,&error);assert(sender);
 auto capture=pa_simple_new(nullptr,"Output Check",PA_STREAM_RECORD,"TestOutput.monitor","Rendered stereo",&outSpec,nullptr,&attr,&error);assert(capture);
 std::atomic<int> channel{-1};std::atomic<bool> running{true};
 std::thread producer([&]{float in[1024];uint32_t seed=2871;while(running){int active=channel.load();for(int i=0;i<128;i++){seed=1664525u*seed+1013904223u;float noise=(float(seed>>8)/0xffffff-.5f)*.04f;for(int c=0;c<8;c++)in[i*8+c]=c==active?noise:0;}int e;if(pa_simple_write(sender,in,sizeof in,&e)<0)break;}});
 double balances[8];
 for(int c=0;c<8;c++){
  channel=c;QThread::msleep(c==0?4000:400);assert(pa_simple_flush(capture,&error)==0);
  double left=0,right=0;float out[512];
  for(int n=0;n<40;n++){assert(pa_simple_read(capture,out,sizeof out,&error)==0);for(int i=0;i<256;i++){left+=out[2*i]*out[2*i];right+=out[2*i+1]*out[2*i+1];}}
  assert(left>1e-10 && right>1e-10);balances[c]=left/right;printf("channel %d ear energy %.8f %.8f\n",c,left,right);fflush(stdout);
 }
 running=false;producer.join();pa_simple_free(sender);pa_simple_free(capture);
 for(auto pair:std::array<std::pair<int,int>,3>{{{0,1},{4,5},{6,7}}})assert(balances[pair.first]>balances[pair.second]);
 assert(std::abs(balances[0]-balances[4])>.01);
 route.release(scan());assert(!ctl({"list","short","sinks"}).contains("arcveil_"));
 puts("PASS live eight-channel sink, rear and side input, binaural direction differences and cleanup");
}
