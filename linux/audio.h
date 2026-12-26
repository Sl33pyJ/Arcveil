#pragma once
#include <QtCore>
#include <pulse/simple.h>
#include <pulse/error.h>
#include <fcntl.h>
#include <unistd.h>
#include "dsp.h"

// Isolate each blocking sound-server connection from both Qt and other apps.
// stdin carries only controls, stdout carries readiness and peak readings.
inline int bridge(const char *source,const char *output,const char *head_file,int channels=2) {
    pa_sample_spec spec{PA_SAMPLE_FLOAT32NE,48000,uint8_t(channels)},outputSpec{PA_SAMPLE_FLOAT32NE,48000,2};
    if(channels!=2 && channels!=8)return 7;
    pa_channel_map mapping;pa_channel_map_parse(&mapping,channels==8?"front-left,front-right,front-center,lfe,rear-left,rear-right,side-left,side-right":"front-left,front-right");
    pa_buffer_attr attr{8192,4096,UINT32_MAX,1024,1024};
    int error=0;
    auto *in=pa_simple_new(nullptr,"Arcveil DSP",PA_STREAM_RECORD,source,"Monitor",&spec,&mapping,&attr,&error);
    if(!in) return 2;
    auto *out=pa_simple_new(nullptr,"Arcveil DSP",PA_STREAM_PLAYBACK,output,"Arcveil",&outputSpec,nullptr,&attr,&error);
    if(!out) return 3;
    Mix mix;
    size_t received=0;
    while(received<sizeof mix){auto n=read(0,reinterpret_cast<char*>(&mix)+received,sizeof mix-received);if(n<=0)return 8;received+=size_t(n);}
    fcntl(0,F_SETFL,O_NONBLOCK);
    fcntl(1,F_SETFL,O_NONBLOCK);
    Room dsp(0,head_file);
    if(!dsp.available() || !dsp.prepare(mix))return 6;
    float input[2048],samples[512],largest=0;
    int tick=0;
    if(write(1,"ready\n",6)!=6) return 4;
    for(;;) {
        Mix next;
        ssize_t n;
        while((n=read(0,&next,sizeof next))==sizeof next) mix=next;
        if(n==0) return 0;
        if(pa_simple_read(in,input,256*channels*sizeof(float),&error)<0) break;
        for(int i=0;i<512;i+=2) {
            dsp.frame(input+i/2*channels,samples[i],samples[i+1],mix,channels);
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
    QString key,name,icon,identity,binary;
    int nativeChannels=0;
    QMap<QString,QString> inputs; // stream index to current sink
};
struct Snapshot {
    QString output,label;
    QJsonArray outputs;
    QMap<QString,AppAudio> apps;
    bool valid=false;
};

inline QMap<QString,AppAudio> openDesktopApps(){
    QSet<QString> processes;
    for(auto pid:QDir("/proc").entryList(QDir::Dirs|QDir::NoDotAndDotDot)){
        bool numeric=false;pid.toUInt(&numeric);if(!numeric)continue;
        QFileInfo info("/proc/"+pid);
        if(info.ownerId()!=getuid())continue;
        auto exe=QFileInfo("/proc/"+pid+"/exe").symLinkTarget();
        if(!exe.isEmpty())processes.insert(QFileInfo(exe).fileName());
        QFile comm("/proc/"+pid+"/comm");
        if(comm.open(QIODevice::ReadOnly))processes.insert(QString::fromUtf8(comm.read(256)).trimmed());
        QFile command("/proc/"+pid+"/cmdline");
        if(command.open(QIODevice::ReadOnly)){
            auto argv0=command.read(4096).split(char(0)).value(0);
            if(!argv0.isEmpty())processes.insert(QFileInfo(QString::fromUtf8(argv0)).fileName());
        }
    }
    static const QList<AppAudio> desktop=[]{
        QList<AppAudio> list;QSet<QString> seen;
        for(auto path:QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)){
            QDirIterator entries(path,{"*.desktop"},QDir::Files,QDirIterator::Subdirectories);
            while(entries.hasNext()){
                auto file=entries.next();auto id=QDir(path).relativeFilePath(file);
                id.chop(8);id.replace('/','-');
                if(seen.contains(id))continue;
                seen.insert(id);
                QSettings entry(file,QSettings::IniFormat);entry.beginGroup("Desktop Entry");
                if(entry.value("Hidden").toBool() || entry.value("NoDisplay").toBool() ||
                   entry.value("Type").toString()!="Application")continue;
                auto args=QProcess::splitCommand(entry.value("Exec").toString());
                if(args.isEmpty())continue;
                QString binary=QFileInfo(args.first()).fileName();
                if(binary=="env"){for(auto arg:args.mid(1))if(!arg.contains('=') && !arg.startsWith('-')){binary=QFileInfo(arg).fileName();break;}}
                auto location=QStandardPaths::findExecutable(binary);
                auto canonical=QFileInfo(location).canonicalFilePath();
                if(!canonical.isEmpty())binary=QFileInfo(canonical).fileName();
                if(binary=="flatpak"){
                    QString command;
                    for(auto arg:args)if(arg.startsWith("--command="))command=arg.mid(10);
                    if(command.isEmpty())continue;
                    binary=QFileInfo(command).fileName();
                }
                if(binary=="snap"){
                    int run=args.indexOf("run");if(run<0 || run+1>=args.size())continue;binary=args[run+1];
                }
                if(binary=="sh" || binary=="bash")continue;
                AppAudio app;
                app.identity=id;app.name=entry.value("Name",id).toString();app.icon=entry.value("Icon").toString();app.binary=binary;
                app.key=QCryptographicHash::hash(id.toUtf8(),QCryptographicHash::Sha256).toHex().left(24);
                if(id!="Arcveil" && binary!="arcveil")list.append(app);
            }
        }
        return list;
    }();
    QMap<QString,AppAudio> result;
    for(auto app:desktop)if(processes.contains(app.binary))result[app.key]=app;
    return result;
}
inline Snapshot scan() {
    Snapshot s;
    auto ready=openDesktopApps();
    s.output=QString::fromUtf8(ctl({"get-default-sink"}));
    QMap<int,QString> sinks;
    for(auto entry:QJsonDocument::fromJson(ctl({"-f","json","list","sinks"})).array()) {
        auto obj=entry.toObject();
        auto name=obj["name"].toString();
        sinks[obj["index"].toInt()]=name;
        if(name==s.output) s.label=obj["description"].toString();
        if(!name.startsWith("arcveil_"))s.outputs.append(obj);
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
        for(const auto &candidate:ready){
            if(candidate.identity==id || (!bin.isEmpty() && candidate.binary==bin)){id=candidate.identity;break;}
        }
        if(id.isEmpty()) id=bin+"|"+name;
        QString key=QCryptographicHash::hash(id.toUtf8(),QCryptographicHash::Sha256).toHex().left(24);
        auto &app=s.apps[key];
        app.key=key; app.name=name;app.identity=id;
        app.icon=props["application.icon_name"].toString(bin);
        app.nativeChannels=std::max(app.nativeChannels,obj["channel_map"].toString().split(',').size());
        app.inputs[QString::number(obj["index"].toInt())]=sinks.value(obj["sink"].toInt());
    }
    for(auto it=ready.begin();it!=ready.end();++it)if(!s.apps.contains(it.key()))s.apps[it.key()]=it.value();
    return s;
}

struct Route {
    QString module,sink,output,key;
    int channels=2;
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
        key=app.key; output=dest;channels=m.discrete?8:2;
        sink="arcveil_"+QString::number(getpid())+"_"+key;
        module=QString::fromUtf8(ctl({"load-module","module-null-sink","sink_name="+sink,
            "sink_properties=device.description=Arcveil-"+key.left(5),"rate=48000","channels="+QString::number(channels),"channel_map="+(channels==8?QString("front-left,front-right,front-center,lfe,rear-left,rear-right,side-left,side-right"):QString("front-left,front-right")),"format=float32le"}));
        if(module.isEmpty()) return false;
        worker.start(QCoreApplication::applicationFilePath(),{"--stream",sink+".monitor",output,qEnvironmentVariable("ARCVEIL_HEAD_DATA"),QString::number(channels)});
        if(!worker.waitForStarted(2500))return false;
        change(m);worker.waitForBytesWritten(1000);
        if(!worker.waitForReadyRead(15000) || worker.readLine()!="ready\n") return false;
        last.start();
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
