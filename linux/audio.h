#pragma once
#include <QtCore>
#include <pulse/simple.h>
#include <pulse/error.h>
#include <fcntl.h>
#include <unistd.h>
#include "dsp.h"

// Isolate each blocking sound-server connection from both Qt and other apps.
// stdin carries only controls, stdout carries readiness and peak readings.
inline int bridge(const char *source,const char *output) {
    pa_sample_spec spec{PA_SAMPLE_FLOAT32NE,48000,2};
    pa_buffer_attr attr{8192,4096,UINT32_MAX,1024,1024};
    int error=0;
    auto *in=pa_simple_new(nullptr,"Arcveil DSP",PA_STREAM_RECORD,source,"Monitor",&spec,nullptr,&attr,&error);
    if(!in) return 2;
    auto *out=pa_simple_new(nullptr,"Arcveil DSP",PA_STREAM_PLAYBACK,output,"Arcveil",&spec,nullptr,&attr,&error);
    if(!out) return 3;
    fcntl(0,F_SETFL,O_NONBLOCK);
    fcntl(1,F_SETFL,O_NONBLOCK);
    Mix mix;
    Room dsp(0);
    float samples[512],largest=0;
    int tick=0;
    if(write(1,"ready\n",6)!=6) return 4;
    for(;;) {
        Mix next;
        ssize_t n;
        while((n=read(0,&next,sizeof next))==sizeof next) mix=next;
        if(n==0) return 0;
        if(pa_simple_read(in,samples,sizeof samples,&error)<0) break;
        for(int i=0;i<512;i+=2) {
            dsp.process(samples[i],samples[i+1],mix);
            largest=std::max({largest,std::abs(samples[i]),std::abs(samples[i+1])});
        }
        if(pa_simple_write(out,samples,sizeof samples,&error)<0) break;
        if(++tick==4) {
            auto sent=write(1,&largest,sizeof largest);
            if(sent<0 && errno!=EAGAIN) break;
            tick=0; largest=0;
        }
    }
    return 5;
}

inline QByteArray ctl(QStringList args,bool *success=nullptr) {
    QProcess p;
    p.start("pactl",args);
    bool ok=p.waitForFinished(2400) && p.exitStatus()==QProcess::NormalExit && !p.exitCode();
    if(success) *success=ok;
    if(!ok) { p.kill(); p.waitForFinished(250); return {}; }
    return p.readAllStandardOutput().trimmed();
}

struct AppAudio {
    QString key,name,icon,identity;
    QMap<QString,QString> inputs; // stream index to current sink
};
struct Snapshot {
    QString output,label;
    QMap<QString,AppAudio> apps;
    bool valid=false;
};
inline Snapshot scan() {
    Snapshot s;
    s.output=QString::fromUtf8(ctl({"get-default-sink"}));
    QMap<int,QString> sinks;
    for(auto entry:QJsonDocument::fromJson(ctl({"-f","json","list","sinks"})).array()) {
        auto obj=entry.toObject();
        auto name=obj["name"].toString();
        sinks[obj["index"].toInt()]=name;
        if(name==s.output) s.label=obj["description"].toString();
    }
    auto data=QJsonDocument::fromJson(ctl({"-f","json","list","sink-inputs"}));
    if(!data.isArray() || s.label.isEmpty() || s.output.startsWith("arcveil_")) return s;
    s.valid=true;
    for(auto entry:data.array()) {
        auto obj=entry.toObject(), props=obj["properties"].toObject();
        QString name=props["application.name"].toString(),bin=props["application.process.binary"].toString();
        if(name=="Arcveil DSP" || bin=="arcveil" || props["media.role"]=="event") continue;
        if(name.isEmpty()) name=bin;
        if(name.isEmpty()) continue;
        QString id=props["application.id"].toString();
        if(id.isEmpty()) id=bin+"|"+name;
        QString key=QCryptographicHash::hash(id.toUtf8(),QCryptographicHash::Sha256).toHex().left(24);
        auto &app=s.apps[key];
        app.key=key; app.name=name;app.identity=id;
        app.icon=props["application.icon_name"].toString(bin);
        app.inputs[QString::number(obj["index"].toInt())]=sinks.value(obj["sink"].toInt());
    }
    return s;
}

struct Route {
    QString module,sink,output,key;
    QMap<QString,QString> original;
    QProcess worker;
    QByteArray bytes;
    float peak=0;
    QElapsedTimer last;
    void change(Mix m) {
        worker.write(reinterpret_cast<const char*>(&m),sizeof m);
    }
    bool attach(const AppAudio &app) {
        for(auto id:app.inputs.keys()) {
            auto now=app.inputs[id];
            if(now==sink) continue;
            if(now.isEmpty() || now.startsWith("arcveil_")) return false;
            original[id]=now;
            bool ok;
            ctl({"move-sink-input",id,sink},&ok);
            if(!ok) return false;
        }
        return true;
    }
    bool start(const AppAudio &app,QString dest,Mix m) {
        key=app.key; output=dest;
        sink="arcveil_"+QString::number(getpid())+"_"+key;
        module=QString::fromUtf8(ctl({"load-module","module-null-sink","sink_name="+sink,
            "sink_properties=device.description=Arcveil-"+key.left(5),"rate=48000","channels=2","format=float32le"}));
        if(module.isEmpty()) return false;
        worker.start(QCoreApplication::applicationFilePath(),{"--stream",sink+".monitor",output});
        if(!worker.waitForReadyRead(3500) || worker.readLine()!="ready\n") return false;
        last.start();
        change(m);
        return attach(app);
    }
    void meter() {
        bytes+=worker.readAllStandardOutput();
        peak*=.82f;
        while(bytes.size()>=4) {
            float p;
            memcpy(&p,bytes.constData(),4);
            bytes.remove(0,4); peak=std::max(p,peak); last.restart();
        }
        if(peak<.0005f) peak=0;
    }
    void release(const Snapshot &s) {
        if(module.isEmpty()) return;
        auto current=s.apps.value(key).inputs;
        for(auto id:current.keys()) if(current[id]==sink) {
            bool ok;
            ctl({"move-sink-input",id,original.value(id,output)},&ok);
            if(!ok && s.valid) ctl({"move-sink-input",id,s.output});
        }
        worker.kill(); worker.waitForFinished(500);
        // Never unload a reused numeric module ID after a sound-server restart.
        for(auto e:QJsonDocument::fromJson(ctl({"-f","json","list","sinks"})).array()) {
            auto obj=e.toObject();
            if(obj["owner_module"].toVariant().toString()==module && obj["name"].toString()==sink)
                ctl({"unload-module",module});
        }
        module.clear();
    }
};
