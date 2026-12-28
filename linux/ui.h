#pragma once
#include <QtWidgets>
#include <QtConcurrent>
#include "audio.h"

inline QStringList parts() {
    return {"Background","Accent","Highlight","Cinema","Strand A","Strand B","Bloom","Resting","Glass","Text","Icons","Sliders","Meters","Direct","Arena","Studio"};
}
inline QJsonArray monkeyThemes(){
    static const QJsonArray collection=[]{
        QFile f(QCoreApplication::applicationDirPath()+"/monkeytype.json");
        if(!f.open(QIODevice::ReadOnly)){
            f.setFileName(QCoreApplication::applicationDirPath()+"/../Themes/monkeytype.json");
            if(!f.open(QIODevice::ReadOnly))return QJsonArray{};
        }
        return QJsonDocument::fromJson(f.readAll()).array();
    }();
    return collection;
}
inline QMap<QString,QString> themes() {
    return {{"Ember","0d0c0b ff842f ff5020 ffcd86"},{"Neon Drift","0b1026 52dfff ff58ae ffda62"},{"Arcveil","121827 63e8e3 b8a3ff ffba70"},{"Gruvbox","282828 fabd2f b8bb26 fe8019"},
      {"Catppuccin Mocha","1e1e2e cba6f7 89dceb f5c2e7"},{"Nord","2e3440 88c0d0 a3be8c ebcb8b"},
      {"Dracula","282a36 bd93f9 50fa7b ff79c6"},{"Tokyo Night","1a1b26 7aa2f7 9ece6a ff9e64"},
      {"Solarized Dark","002b36 2aa198 b58900 6c71c4"},{"Rosé Pine","191724 ebbcba c4a7e7 f6c177"}};
}
inline QJsonArray uniqueImportedThemes(){
    QSet<QString> names,colors;for(auto name:themes().keys())names.insert(name.toLower().replace('_',' '));
    QJsonArray result;for(auto value:monkeyThemes()){
        auto t=value.toObject();auto name=t["name"].toString().toLower().replace('_',' ');QStringList fields;
        for(auto key:{"bg","main","caret","sub","text","error"})fields<<t[key].toString().toLower();
        auto signature=fields.join(',');
        if(names.contains(name) || colors.contains(signature))continue;
        names.insert(name);colors.insert(signature);result.append(t);
    }return result;
}
inline bool lightTheme(QColor c){return c.red()*.2126+c.green()*.7152+c.blue()*.0722>140;}
struct Look {
    QColor c[16];
    bool glow=true,motion=true,compact=false,cards=true,meters=true,help=true;
    int alpha=233;
    void read(QSettings &s) {
        auto list=themes().value(s.value("theme","Ember").toString(),themes()["Arcveil"]).split(' ');
        int idx[]={0,1,2,3,2,1,1,-1,0,-1,-1,1,-1,1,1,2};
        for(int i=0;i<16;i++){
            QColor base(idx[i]<0?"#f3f5ff":"#"+list[idx[i]]);
            QColor custom(s.value("ink/"+parts()[i]).toString());
            c[i]=s.value("custom").toBool() && custom.isValid()?custom:base;
        }
        glow=s.value("glow",true).toBool(); motion=s.value("motion",true).toBool();
        compact=s.value("compact").toBool(); cards=s.value("cards",true).toBool();
        meters=s.value("meters",true).toBool(); help=s.value("help",true).toBool();
        alpha=255-s.value("transparency",22).toInt();
    }
};
inline QColor fade(QColor c,double a) { c.setAlphaF(qBound(0.,a,1.));return c; }
inline QColor blend(QColor a,QColor b,double x) {
    return QColor::fromRgbF(a.redF()+(b.redF()-a.redF())*x,a.greenF()+(b.greenF()-a.greenF())*x,a.blueF()+(b.blueF()-a.blueF())*x);
}
struct Motion {
    double level=0,base=0,age=2,phase=0,flash=0;
    void step(double p,double dt) {
        age+=dt;
        if(p>std::max(.014,base*1.35) && age>.155) { age=0;flash=std::min(1.,sqrt(p)*1.3); }
        base+=(p-base)*(1-exp(-dt/.22));
        level+=(p-level)*(1-exp(-dt/(p>level?.035:.14)));
        if(level<.0005) level=0;
        if(level || age<.9) phase=fmod(phase+dt*1.16,6.283185);
    }
};
inline void drawDNA(QPainter &p,QRectF rect,const Look &ui,Motion m,bool meter=false,int icon=0) {
    p.save(); p.setRenderHint(QPainter::Antialiasing);
    if(!ui.motion && !icon) { double l=m.level;m=Motion();m.level=meter?l:0; }
    double energy=std::min(1.,sqrt(m.level)*1.3);
    double beat=m.flash*exp(-m.age*3.6)*(1-exp(-m.age*48))*1.35;
    double light=std::min(1.,beat+.7*energy*energy);
    double w=(rect.width()-5)*(meter?1.:.84+.16*std::min(1.,energy+.25*beat));
    double r=rect.height()*(meter?.11+.24*energy:.195+.14*std::min(1.,energy+.3*beat));
    double cx=rect.center().x(),cy=rect.center().y(),x0=cx-w*.5;
    auto pt=[&](double t,int sign){return QPointF(x0+w*t,cy+sign*r*sin(t*(meter?w*.128:9.85)-m.phase));};
    if(ui.glow && light>.01 && !meter) {
        p.save(); p.translate(cx,cy); p.scale(rect.width()/2,rect.height()/2);
        QRadialGradient g(0,0,1);g.setColorAt(0,fade(ui.c[6],light*.84));g.setColorAt(1,fade(ui.c[6],0));
        p.setPen(Qt::NoPen);p.setBrush(g);p.drawEllipse(QPointF(),1.,1.);p.restore();
    }
    int n=std::max(7,int(rect.width()/4.6));
    p.setPen(QPen(fade(ui.c[7],meter?.20:.50),.8));
    for(int i=0;i<=n;i++)p.drawLine(pt(double(i)/n,1),pt(double(i)/n,-1));
    for(int side:{-1,1}) {
        QPainterPath path;path.moveTo(pt(0,side));
        int steps=meter?220:70;
        for(int j=1;j<=steps;j++)path.lineTo(pt(double(j)/steps,side));
        auto tint=ui.c[side<0?4:5];
        QLinearGradient g(x0,0,x0+w,0);
        for(int j=0;j<=32;j++){
            double t=j/32.,d=(m.age*1.55-.12-t)*3.6;
            double wave=m.flash*exp(-d*d);
            QColor color=blend(ui.c[7],tint,icon==2?1.:std::min(1.,.68*light+wave));
            if(meter) color=fade(ui.c[12],.16+.84*std::clamp((m.level-t)*45+.5,0.,1.));
            g.setColorAt(t,color);
        }
        if(ui.glow && !meter) for(int j=3;j>0;j--){
            p.setPen(QPen(fade(tint,light*.18),2+j*1.8,Qt::SolidLine,Qt::RoundCap));p.drawPath(path);
        }
        p.setPen(QPen(g,meter?1.32:2.,Qt::SolidLine,Qt::RoundCap));p.drawPath(path);
    }
    p.restore();
}
struct DNA:QWidget {
    Look *look; Motion *signal; bool track;
    DNA(Look *l,Motion *m,bool t=false):look(l),signal(m),track(t){
        setMinimumWidth(t?100:64); setFixedHeight(t?17:45);
    }
    void paintEvent(QPaintEvent*) override {QPainter p(this); drawDNA(p,rect(),*look,*signal,track);}
};
struct Fader:QSlider {
    Look *look; Motion *audio=nullptr;
    Fader(Look *l,int value,int low=0,int high=100):QSlider(Qt::Horizontal),look(l) {
        setRange(low,high);setValue(value);setFixedHeight(24);setMinimumWidth(75);
    }
    void paintEvent(QPaintEvent*) override {
        QPainter p(this);p.setRenderHint(QPainter::Antialiasing);
        double x=7+(width()-14.)*(value()-minimum())/(maximum()-minimum());
        auto c=look->c[11];
        p.setPen(QPen(fade(look->c[9],.15),2));p.drawLine(7,12,width()-7,12);
        double beat=audio && look->meters && look->motion ? std::min(1.,sqrt(audio->level)*.85+.74*audio->flash*exp(-audio->age*8)):0.;
        p.save();
        p.setClipRect(QRectF(0,0,x,24));
        QLinearGradient fill(7,12,x,12);
        fill.setColorAt(0,audio && c==look->c[1]?(c==QColor("#ff842f")?look->c[2]:QColor("#3678ff")):c);
        fill.setColorAt(1,blend(c,Qt::white,.16*beat));
        if(look->glow && x>7)for(int j=6;j>0;j--){
            p.setPen(QPen(fade(c,.042+.105*beat),2+j*(1.3+beat),Qt::SolidLine,Qt::RoundCap));p.drawLine(QPointF(7,12),QPointF(x,12));
        }
        p.setPen(QPen(fill,2.2+beat*1.5));if(x>7)p.drawLine(QPointF(7,12),QPointF(x,12));
        p.restore();p.setBrush(Qt::white);p.setPen(QPen(c,1));p.drawEllipse(QPointF(x,12),5.,5.);
        if(hasFocus()){p.setBrush(Qt::NoBrush);p.setPen(QPen(fade(look->c[9],.75),1));p.drawRoundedRect(rect().adjusted(1,1,-1,-1),5,5);}
    }
    void adjust(QMouseEvent *e){setValue(minimum()+qRound((maximum()-minimum())*std::clamp((e->x()-7.)/(width()-14),0.,1.)));}
    void mousePressEvent(QMouseEvent *e) override {if(e->button()==Qt::LeftButton){setFocus();adjust(e);}}
    void mouseMoveEvent(QMouseEvent *e) override {if(e->buttons()&Qt::LeftButton)adjust(e);}
};

class Switch final: public QCheckBox {
    QColor accent;
public:
    Switch(QColor color):accent(color){setFixedSize(34,22);setCursor(Qt::PointingHandCursor);}
    bool hitButton(const QPoint &pos) const override {return rect().contains(pos);}
    void paintEvent(QPaintEvent *) override {
        QPainter p(this);p.setRenderHint(QPainter::Antialiasing);
        p.setPen(hasFocus()?QPen(Qt::white,1):QPen(Qt::NoPen));
        p.setBrush(isChecked()?accent:QColor("#686873"));
        p.drawRoundedRect(QRectF(1,2,32,18),9,9);
        p.setPen(Qt::NoPen);p.setBrush(Qt::white);
        p.drawEllipse(QPointF(isChecked()?24:10,11),7,7);
    }
};

// A retained outgoing frame avoids rebuilding the mixer on every iris tick.
struct IrisLayer : QWidget {
    QPixmap still;
    double radiusFraction=0;
    bool reverse;
    IrisLayer(QWidget *parent,QPixmap pix,bool back,double start,int span): QWidget(parent),still(pix),reverse(back) {
        setAttribute(Qt::WA_TransparentForMouseEvents);
        radiusFraction=start;
        setGeometry(0,0,parent->width(),span);
        show();
        auto a=new QVariantAnimation(this);
        a->setStartValue(radiusFraction); a->setEndValue(back?0.:1.);
        a->setDuration(qMax(80,qRound(425*std::abs(start-(back?0.:1.)))));
        QEasingCurve ease(QEasingCurve::BezierSpline);
        ease.addCubicBezierSegment({.32,.03},{.19,1},{1,1});
        a->setEasingCurve(ease);
        connect(a,&QVariantAnimation::valueChanged,this,[this](QVariant v){radiusFraction=v.toDouble();update();});
        connect(a,&QVariantAnimation::finished,this,&QObject::deleteLater);
        a->start();
    }
    void paintEvent(QPaintEvent*) override {
        QPainter p(this);p.setRenderHint(QPainter::Antialiasing);
        const QPointF origin(width()-29,28);
        double r=radiusFraction*(hypot(width(),height())+2);
        QPainterPath path;
        if(!reverse)path.addRect(rect());
        path.addEllipse(origin,r,r);
        p.setClipPath(path);
        p.drawPixmap(0,0,still);
    }
};
struct PresetRail : QWidget {
    double left,right;
    QColor accent;
    PresetRail(int from,int to,QColor color):left(from),right(from),accent(color) {
        if(from==to)return;
        auto a=new QVariantAnimation(this);
        a->setDuration(350);a->setStartValue(0.);a->setEndValue(1.);
        connect(a,&QVariantAnimation::valueChanged,this,[this,from,to](QVariant v){
            double t=v.toDouble(), fast=1-pow(1-t,4), slow=1-pow(1-t,2.7);
            left=from+(to-from)*(to>from?slow:fast);
            right=from+(to-from)*(to>from?fast:slow);
            update();
        });
        a->start(QAbstractAnimation::DeleteWhenStopped);
    }
    void paintEvent(QPaintEvent*) override {
        QPainter p(this);p.setRenderHint(QPainter::Antialiasing);
        double step=(width()+6.)/4;
        p.setPen(fade(accent,.4));p.setBrush(fade(accent,.16));
        p.drawRoundedRect(QRectF(step*left+.5,.5,step*(1+right-left)-7,height()-1),9,9);
    }
};
