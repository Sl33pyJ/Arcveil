#pragma once
#include "ui.h"
struct HeadKnob {int index;QString name;double low,high;QString unit;};
inline const QList<QList<HeadKnob>>& headKnobs(){
    static const QList<QList<HeadKnob>> groups={{{12,"Front",20,70,"°"},{13,"Sides",60,120,"°"},{14,"Rear",110,170,"°"}},
        {{15,"Front",-30,30,"°"},{16,"Sides",-30,45,"°"},{17,"Rear",-30,45,"°"}},
        {{1,"Ear level",.3,1.5,"×"},{0,"Ear timing",.5,1.5,"×"}},
        {{23,"Room",0,2,"×"},{26,"Decay",.15,1.2," s"}},
        {{8,"Bass",-12,6," dB"},{10,"Treble",-18,6," dB"},{18,"Sides",-6,6," dB"},{19,"Rear",-6,6," dB"}}};
    return groups;
}
inline QString knobHelp(int index){
    switch(index){
    case 12:return "Angle of the front virtual speaker pair.";
    case 13:return "Side speaker angle; needs side channels in live input.";
    case 14:return "Rear speaker angle; needs rear channels in live input.";
    case 15:return "Front speaker elevation; also changes the ear-filter tone.";
    case 16:return "Side speaker elevation for multichannel input.";
    case 17:return "Rear speaker elevation for multichannel input.";
    case 1:return "Relative level at the nearer ear.";
    case 0:return "Timing difference between ears.";
    case 23:return "Diffuse reverb amount for this source. Zero removes the tail; above 1 strengthens the wet tail without changing dry gain.";
    case 26:return "Tail duration, most audible after a sound stops. Has no effect when Room is zero.";
    case 8:return "Low-frequency shelf gain.";
    case 10:return "High-frequency shelf gain.";
    case 18:return "Level of the side speakers in multichannel input.";
    case 19:return "Level of the rear speakers in multichannel input.";
    default:return "Headphone rendering parameter.";
    }
}
inline int headphonePreview(const char *file){
    void *head=av_spatial_create(file,48000);
    if(!head || !av_spatial_prepare(head,nullptr,0) || !av_spatial_test_init(head))return 2;
    pa_sample_spec spec{PA_SAMPLE_FLOAT32NE,48000,2};
    pa_buffer_attr attr{8192,4096,UINT32_MAX,1024,1024};int error=0;
    auto stream=pa_simple_new(nullptr,"Arcveil Test",PA_STREAM_PLAYBACK,nullptr,"Headphone test",&spec,nullptr,&attr,&error);
    if(!stream){av_spatial_destroy(head);return 3;}
    fcntl(0,F_SETFL,O_NONBLOCK);fcntl(1,F_SETFL,O_NONBLOCK);
    Mix mix;mix.mode=2;mix.volume=.12f;auto prior=mix.profile();
    float output[1024];int tick=0;
    for(;;){
        Mix next;ssize_t n;
        while((n=read(0,&next,sizeof next))==sizeof next)mix=next;
        if(n==0)break;
        auto values=mix.profile();
        if(values!=prior){av_spatial_prepare(head,values.data(),29);prior=values;}
        av_spatial_test(head,output,512,mix.mode!=0,mix.volume);
        if(pa_simple_write(stream,output,sizeof output,&error)<0)break;
        if(++tick==4){float angle=av_spatial_test_angle(head);(void)write(1,&angle,sizeof angle);tick=0;}
    }
    pa_simple_free(stream);av_spatial_destroy(head);return 0;
}
class SpeakerOrbit:public QWidget{
    Look *look;std::array<float,29> tune;float *angle;
public:
    SpeakerOrbit(Look *style,std::array<float,29> values,float *position):look(style),tune(values),angle(position){setFixedHeight(104);}
    void paintEvent(QPaintEvent*)override{
        QPainter p(this);p.setRenderHint(QPainter::Antialiasing);
        QPointF center(width()/2.,height()/2.);double radius=height()/2.-10;
        p.setPen(QPen(fade(look->c[9],.12),1,Qt::DashLine));p.setBrush(Qt::NoBrush);p.drawEllipse(center,radius,radius);
        const double base[]={0,30,90,150,210,270,330};
        double positions[]={0,tune[12],tune[13],tune[14],360-tune[14],360-tune[13],360-tune[12]};
        int active=0;for(int i=1;i<7;i++)if(std::abs(*angle-base[i])<std::abs(*angle-base[active]))active=i;
        for(int i=0;i<7;i++){
            double a=positions[i]*3.141592653589793/180;
            QPointF point=center+QPointF(sin(a)*radius,-cos(a)*radius);
            p.setPen(QPen(fade(look->c[1],active==i?.32:.09),1));p.drawLine(center,point);
            p.setPen(Qt::NoPen);p.setBrush(active==i?look->c[1]:fade(look->c[9],.25));p.drawEllipse(point,4,4);
        }
        p.setPen(look->c[9]);p.drawText(QRectF(center.x()-12,center.y()-12,24,24),Qt::AlignCenter,"◉");
    }
};
