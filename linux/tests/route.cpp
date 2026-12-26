#include "../audio.h"
#include <cassert>
int main(int argc,char **argv) {
    if(argc==5) return bridge(argv[2],argv[3],argv[4]);
    QCoreApplication app(argc,argv);
    qputenv("ARCVEIL_HEAD_DATA","../Core/Data/kemar.head");
    auto s=scan();
    assert(s.valid && s.apps.size()==2);
    Route a,b;
    auto first=s.apps.first(),second=s.apps.last();
    assert(a.start(first,s.output,Mix{0,1,.5,1}));
    assert(b.start(second,s.output,Mix{2,1,.6,1}));
    auto live=scan();
    assert(live.apps[first.key].inputs.first()==a.sink);
    assert(live.apps[second.key].inputs.first()==b.sink);
    for(int i=0;i<3;i++) {
        for(int t=0;t<(i==0?130:55);t++) {app.processEvents();a.meter();b.meter();QThread::msleep(25);}
        app.processEvents(); a.meter(); b.meter();
        printf("peaks %.4f %.4f\n",a.peak,b.peak); fflush(stdout);
        if(i==0) { assert(a.peak>.04 && b.peak>.04); a.change({0,0,.5,1}); }
        if(i==1) { b.change({3,1,.8,1}); }
        if(i==2) { assert(a.peak<.001 && b.peak>.04); }
        a.peak=b.peak=0;
    }
    a.release(live); b.release(live);
    auto end=scan();
    assert(end.apps[first.key].inputs==first.inputs && end.apps[second.key].inputs==second.inputs);
    assert(!ctl({"list","short","sinks"}).contains("arcveil_"));
    puts("PASS routing and cleanup");
}
