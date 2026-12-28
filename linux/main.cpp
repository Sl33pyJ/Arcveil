#include "ui.h"
#include "controls.h"
#include "surround.h"
#include "tunings.h"
#include <csignal>
#include <sys/prctl.h>

static volatile sig_atomic_t stopping=0;
static void stop(int) {stopping=1;}
const QStringList modes={"Direct","Native","Studio","Room"};
const QStringList tips={"Original stereo with mixer gain","Preserve existing binaural cues","Virtual front speakers with fitted headphone filters","Fitted headphone filters in a deeper room"};

struct State {
    Mix mix;
    Motion motion;
    bool link=false,mute=false,expanded=false,routing=false;
    QString output,status;
    qint64 retryAt=0;
    Route *route=nullptr;
};
class Mixer:public QWidget {
    QSettings prefs;
    Look look;
    Motion total;
    Snapshot current;
    Utilities utility;
    QFutureWatcher<Utilities> utilityWatcher;
    QTimer utilityTimer;
    bool setup=false;int setupStep=0;
    void setupUI(QVBoxLayout *box);
    bool inputs=false,commandBusy=false,otherInputs=false,themeLibraryOpen=false,otherApps=false,idleApps=false;
    bool otherOutputs=false;
    QString focusedSource;
    int themeCategory=0;
    QString utilityError;
    QMap<QString,QStringList> queuedInputs;
    bool utilityDirty=false;
    void pollUtilities(){
        if(closing || utilityWatcher.isRunning())return;
        bool media=prefs.value("mediaWidget",false).toBool();
        utilityWatcher.setFuture(QtConcurrent::run([media]{return utilityScan(media);}));
    }
    void inputCommand(QStringList args){
        if(commandBusy){queuedInputs[args.value(0)+args.value(1)]=args;return;}
        commandBusy=true;
        auto job=new QFutureWatcher<bool>(this);
        connect(job,&QFutureWatcher<bool>::finished,this,[this,job]{
            commandBusy=false;utilityError=job->result()?QString():"Input control failed. The stream may have ended.";
            job->deleteLater();
            if(!queuedInputs.isEmpty()){auto args=queuedInputs.first();queuedInputs.erase(queuedInputs.begin());inputCommand(args);}
            else {pollUtilities();rebuild();}
        });
        job->setFuture(QtConcurrent::run([args]{bool ok=false;ctl(args,&ok);return ok;}));
    }
    void playerCommand(QString id,QString method){
        if(commandBusy || !id.startsWith("org.mpris.MediaPlayer2."))return;
        commandBusy=true;
        auto job=new QFutureWatcher<bool>(this);
        connect(job,&QFutureWatcher<bool>::finished,this,[this,job]{
            commandBusy=false;utilityError=job->result()?QString():"Player did not accept the command.";
            job->deleteLater();pollUtilities();rebuild();
        });
        job->setFuture(QtConcurrent::run([id,method]{
            return busCall(id,"/org/mpris/MediaPlayer2","org.mpris.MediaPlayer2.Player",method).type()!=QDBusMessage::ErrorMessage;
        }));
    }
    QJsonObject player()const{
        auto chosen=prefs.value("mediaSource").toString();QJsonObject fallback;
        for(auto v:utility.players){
            auto p=v.toObject();
            if(!chosen.isEmpty()){if(p["id"].toString()==chosen)return p;continue;}
            if(p["playing"].toBool())return p;
            if(fallback.isEmpty())fallback=p;
        }
        return fallback;
    }
    void hideSource(QString id,bool hide){
        auto ids=prefs.value("hiddenSources").toStringList();
        if(hide){if(!ids.contains(id))ids.append(id);prefs.setValue("hiddenNames/"+id,current.apps[id].name);}
        else{ids.removeAll(id);prefs.remove("hiddenNames/"+id);}
        prefs.setValue("hiddenSources",ids);rebuild();
    }
    void utilitiesUI(QVBoxLayout *box);
    void microphoneUI(QVBoxLayout *box);
    void playerUI(QVBoxLayout *box);
    QMap<QString,State> states;
    QString solo,warning;
    bool pause=false,settings=false,closing=false,pending=false;
    QSystemTrayIcon tray;
    QMenu menu;
    QIcon mark;
    QElapsedTimer clock;
    QTimer tick,refresh;
    QFutureWatcher<Snapshot> watcher;
    QScrollArea *scroll;
    QPointer<QWidget> previous;
    QPointer<QPropertyAnimation> resizeMotion;
    bool drawerChanged=false;
    QMap<QString,int> priorMode;
    void springHeight(int from,int to) {
        if(resizeMotion)delete resizeMotion.data();
        if(!look.motion || from==to){resize(width(),to);return;}
        auto a=new QPropertyAnimation(this,"size",this);resizeMotion=a;
        a->setStartValue(QSize(width(),from));a->setEndValue(QSize(width(),to));
        a->setDuration(220);
        QEasingCurve ease(QEasingCurve::OutCubic);
        a->setEasingCurve(ease);a->start(QAbstractAnimation::DeleteWhenStopped);
    }
    void hideEvent(QHideEvent *e) override {stopPreview();QWidget::hideEvent(e);}
    void showEvent(QShowEvent *e) override {
        pollUtilities();
        QWidget::showEvent(e);
        if(look.motion)springHeight(qRound(height()*.89),height());
    }
    int lastPage=-2;
    bool editing=false;
    QList<QWidget*> visuals;
    QProcess updater,preview;
    QString previewSource;
    int tuneGroup=0;
    bool plainTest=false;
    float previewAngle=0,previewGain=.12f;
    QByteArray previewBytes;
    void stopPreview(){if(preview.state()!=QProcess::NotRunning){preview.closeWriteChannel();preview.terminate();}}
    void updatePreview(QString id){
        if(preview.state()==QProcess::NotRunning || previewSource!=id)return;
        Mix m=id=="__setup__"?Mix{}:id=="__defaults__"?loadDefaults():states[id].mix;
        m.tuning=m.profile();m.customized=true;
        m.mode=plainTest?0:2;m.volume=previewGain;
        preview.write(reinterpret_cast<const char*>(&m),sizeof m);
    }
    Mix loadDefaults(){
        Mix m;m.mode=prefs.value("defaults/mode",0).toInt();
        auto values=prefs.value("defaults/tuning").toList();
        if(values.size()==29){m.customized=true;for(int i=0;i<29;i++)m.tuning[i]=values[i].toFloat();}
        return m;
    }
    void savedTuningsUI(QVBoxLayout *box,QString id);
    QSet<QString> tuningLibraries;
    QString tuningMessage;
    void tuningUI(QVBoxLayout *box,QString id);
    void selectScene(QString id,int next){
        auto &m=states[id].mix;
        if(next==m.mode)return;
        auto prefix=key(id)+"scene/";
        if(m.mode>=2){
            QVariantList data;if(m.customized)for(float x:m.tuning)data<<x;
            prefs.setValue(prefix+QString::number(m.mode),data);
        }
        m.mode=next;
        if(next>=2){
            auto values=prefs.value(prefix+QString::number(next)).toList();
            m.customized=values.size()==29;
            if(m.customized)for(int i=0;i<29;i++)m.tuning[i]=values[i].toFloat();
        }
    }

    QString updateText="Check GitHub for stable releases",available;
    bool installed=false;
    void check(bool manual=false, bool install=false){
        if(installed || closing || updater.state()!=QProcess::NotRunning)return;
        int days=QList<int>{0,1,7,14,30}.value(prefs.value("frequency",2).toInt());
        auto now=QDateTime::currentSecsSinceEpoch();
        if(!manual && (!days || now-prefs.value("checked").toLongLong()<days*86400))return;
        if(!manual && !available.isEmpty())return;
        if(install && qEnvironmentVariableIsEmpty("ARCVEIL_EXEC")){updateText="Update this source build with Git.";rebuild();return;}
        prefs.setValue("checked",now);
        auto file=QCoreApplication::applicationDirPath()+"/update.py";
        if(!QFile::exists(file) || QStandardPaths::findExecutable("python3").isEmpty()){
            updateText="Install Python 3 or use GitHub releases.";rebuild();return;
        }
        QStringList args={"-I",file};
        if(install)args<<available;
        available.clear();
        updateText=install?"Downloading and verifying…":"Checking GitHub…";
        auto env=QProcessEnvironment::systemEnvironment();
        env.remove("LD_LIBRARY_PATH");
        updater.setProcessEnvironment(env);
        updater.start("python3",args);
        if(settings)rebuild();
    }
    QSet<QString> blocked;
    int tab=0;
    QString key(QString id){return "apps/"+id+"/";}
    Mix load(QString id) {
        auto get=[&](QString k,QVariant d){return prefs.value(key(id)+k,prefs.value("defaults/"+k,d));};
        Mix m{qBound(0,get("mode",0).toInt(),3),qBound(0.f,get("volume",.75).toFloat(),1.f),
                qBound(0.f,get("depth",.5).toFloat(),1.f),qBound(.7f,get("width",1).toFloat(),1.3f)};
        m.discrete=get("discrete",false).toBool();m.sideFirst=get("sideFirst",false).toBool();
        auto values=get("tuning",QVariantList{}).toList();
        if(values.size()==29){m.customized=true;for(int i=0;i<29;i++)m.tuning[i]=values[i].toFloat();}
        return m;
    }
    Mix effective(QString id) {
        auto &a=states[id];
        Mix m=a.mix;
        if(prefs.value("spatialBypass",false).toBool() && m.mode>=2)m.mode=0;
        if(a.mute || (!solo.isEmpty() && id!=solo))m.volume=0;
        return m;
    }
    void apply(QString id) {
        auto &a=states[id]; auto k=key(id);
        prefs.setValue(k+"output",a.output);
        prefs.setValue(k+"mode",a.mix.mode);prefs.setValue(k+"volume",a.mix.volume);
        prefs.setValue(k+"width",a.mix.width);prefs.setValue(k+"depth",a.mix.depth);
        prefs.setValue(k+"discrete",a.mix.discrete);prefs.setValue(k+"sideFirst",a.mix.sideFirst);
        prefs.setValue(k+"mute",a.mute);prefs.setValue(k+"link",a.link);
        if(a.mix.customized){QVariantList v;for(float x:a.mix.tuning)v<<x;prefs.setValue(k+"tuning",v);}else{prefs.remove(k+"tuning");}
        if(a.route)a.route->change(effective(id));
        updatePreview(id);
    }
    void mixAll(){for(auto id:states.keys()) if(states[id].route)apply(id);}
    void release(QString id,const Snapshot &s) {
        auto &a=states[id];
        if(a.route){a.route->release(s);delete a.route;a.route=nullptr;}
        a.motion={};
    }
    void releaseAll() {
        auto s=scan();
        for(auto id:states.keys())release(id,s);
        solo.clear(); total={};
    }
    QString target(QString id,const Snapshot &s)const{return states[id].output.isEmpty()?s.output:states[id].output;}
    void sync(const Snapshot &s) {
        if(closing)return;
        if(!s.valid) {
            for(auto id:states.keys()) if(states[id].route && states[id].route->worker.state()==QProcess::NotRunning)release(id,s);
            if(warning.isEmpty()) {warning="Audio unavailable. Check PipeWire Pulse and the default output."; rebuild();}
            return;
        }
        bool redraw=current.apps.keys()!=s.apps.keys() || current.label!=s.label || current.outputs!=s.outputs;
        auto old=warning;
        auto previous=current;
        current=s;warning.clear();
        for(auto id:states.keys())if(states[id].link && !current.apps.contains(id) && previous.apps.contains(id)){
            auto cached=previous.apps[id];cached.inputs.clear();cached.nativeChannels=0;current.apps[id]=cached;
        }
        for(auto id:states.keys()){
            if(!s.apps.contains(id))blocked.remove(id);
            auto &a=states[id];
            if(a.route && (pause || !a.link || !s.apps.contains(id) || a.route->output!=target(id,s) || a.route->channels!=(a.mix.discrete?8:2))){
                release(id,s);redraw=true;
            }
        }
        for(auto id:current.apps.keys()){
            auto app=current.apps[id];
            if(!states.contains(id)){
                auto &a=states[id];
                a.output=prefs.value(key(id)+"output").toString();
                a.mix=load(id);a.link=prefs.value(key(id)+"link",false).toBool();
                a.mute=prefs.value(key(id)+"mute",false).toBool();
            }
            auto &a=states[id];
            if(pause || !a.link || (app.inputs.isEmpty() && !a.route))continue;
            if(blocked.contains(id) && QDateTime::currentMSecsSinceEpoch()<a.retryAt)continue;
            blocked.remove(id);
            auto destination=target(id,s);bool present=false;
            for(auto entry:s.outputs)if(entry.toObject()["name"].toString()==destination)present=true;
            if(!present){release(id,s);a.status="Connect selected output";continue;}
            bool ok;
            if(!a.route){
                a.route=new Route;
                ok=a.route->start(app,destination,effective(id));
                redraw=true;
            }else{
                ok=a.route->worker.state()==QProcess::Running && a.route->last.elapsed()<6000 && a.route->attach(app);
            }
            if(!ok){
                release(id,scan());blocked.insert(id);a.status="Retrying output…";a.retryAt=QDateTime::currentMSecsSinceEpoch()+5000;redraw=true;
            }else a.status.clear();
        }
        if(redraw || warning!=old)rebuild();
    }
    void poll() {
        if(!watcher.isRunning() && !closing)watcher.setFuture(QtConcurrent::run(scan));
    }
    void reconnect(){
        auto savedSolo=solo;stopPreview();releaseAll();solo=savedSolo;blocked.clear();
        for(auto id:states.keys()){states[id].retryAt=0;states[id].status.clear();}
        rebuild();poll();
    }
    void togglePause() {
        pause=!pause;
        if(pause){stopPreview();releaseAll(); tray.setIcon(mark);}
        blocked.clear();rebuild();poll();
    }
    void link(QString id) {
        auto &a=states[id];
        blocked.remove(id);a.link=!a.link;
        focusedSource=id;
        drawerChanged=true;if(a.link) a.expanded=true;
        else {release(id,scan());if(solo==id){solo.clear();mixAll();}}
        apply(id);rebuild();poll();
    }
    void frame() {
        if(stopping){qApp->quit();return;}
        double dt=std::min(.2,clock.restart()*.001);
        float peak=0;
        for(auto it=states.begin();it!=states.end();++it) if(auto *r=it->route){
            r->meter(); peak=std::max(peak,r->peak);it->motion.step(r->peak,dt);
        }
        bool was=total.level || total.age<.95;
        total.step(peak,dt);
        bool active=total.level || total.age<.95;
        if(isVisible() && (active||was||preview.state()!=QProcess::NotRunning))for(auto *v:visuals)v->update();
        int icon=prefs.value("icon",1).toInt();
        bool eco=prefs.value("eco",false).toBool();
        int interval=isVisible() ? (look.motion && active?17:60) : (icon && !eco && active?33:165);
        if(tick.interval()!=interval)tick.setInterval(interval);
        if(icon && (was || active) && tray.isVisible() && look.motion) {
            static qint64 last=0;
            auto now=QDateTime::currentMSecsSinceEpoch();
            if(active && now-last<(eco?160:31))return;
            last=now;
            if(!active){tray.setIcon(mark);return;}
            QPixmap image(64,40);image.fill(Qt::transparent);
            QPainter p(&image);p.scale(2,2);
            if(icon==3){
                for(int i=0;i<5;i++){double h=1+total.level*9*(1+.45*sin(i+total.phase*4));p.fillRect(QRectF(3+i*5,10-h,3,2*h),look.c[1]);}
            }else drawDNA(p,QRectF(0,0,32,20),look,total,false,icon);
            p.end();tray.setIcon(QIcon(image));
        }
    }
    QLabel *label(QBoxLayout *box,QString text,int size=12,bool bold=false) {
        auto l=new QLabel(text);l->setTextFormat(Qt::PlainText);
        l->setStyleSheet(QString("font-size:%1px;font-weight:%2;").arg(size).arg(bold?600:400));
        box->addWidget(l);return l;
    }
    QHBoxLayout *row(QBoxLayout *box) {
        auto h=new QHBoxLayout;h->setSpacing(6);box->addLayout(h);return h;
    }
    template<typename F> QPushButton *button(QBoxLayout *box,QString text,QString tip,F fun,bool on=false){
        auto b=new QPushButton(text);b->setCursor(Qt::PointingHandCursor);
        b->setAccessibleName(tip);b->setToolTip(tip);b->setProperty("active",on);
        connect(b,&QPushButton::clicked,this,fun);box->addWidget(b);return b;
    }
    void info(QBoxLayout *h,QString text) {
        if(look.help)button(h,"i",text,[this,text]{QMessageBox::information(this,"Arcveil",text);})->setFixedWidth(25);
    }
    DNA *dna(QBoxLayout *box,Motion &m,bool track=false) {
        auto v=new DNA(&look,&m,track);visuals<<v;box->addWidget(v);return v;
    }
    template<typename F> void slider(QBoxLayout *h,int val,int lo,int hi,QString name,F update,Motion *audio=nullptr){
        auto f=new Fader(&look,val,lo,hi);f->setAccessibleName(name);
        if(audio){f->audio=audio;visuals<<f;}
        h->addWidget(f,1);auto l=label(h,QString::number(val)+"%",11,true);l->setFixedWidth(37);
        if(look.glow){
            auto shadow=new QGraphicsDropShadowEffect(l);shadow->setOffset(0,1);
            shadow->setColor(fade(look.c[1],.46));shadow->setBlurRadius(7);l->setGraphicsEffect(shadow);
        }
        connect(f,&QSlider::valueChanged,this,[=](int n){l->setText(QString::number(n)+"%");update(n);});
    }
    void source(QVBoxLayout *box,QString id,bool idle=false);
    void option(QVBoxLayout *box,QString name,QString k,bool fallback,QString hint){
        auto h=row(box);label(h,name,13,true);info(h,hint);h->addStretch();
        auto b=new Switch(look.c[1]);b->setAccessibleName(name);
        b->setChecked(prefs.value(k,fallback).toBool());h->addWidget(b);
        connect(b,&QCheckBox::toggled,this,[this,k](bool v){prefs.setValue(k,v);if(k=="spatialBypass")mixAll();rebuild();});
    }
    void options(QVBoxLayout *box);
    void render();
    void rebuild(){
        if(pending)return;
        pending=true;
        QTimer::singleShot(0,this,[this]{pending=false;render();});
    }
public:
    Mixer();
    void closeEvent(QCloseEvent *e) override {
        if(tray.isVisible() && QSystemTrayIcon::isSystemTrayAvailable()){e->ignore();hide();}
        else QWidget::closeEvent(e);
    }
    void shutdown(){
        closing=true;stopPreview();preview.waitForFinished(1000);tick.stop();refresh.stop();utilityTimer.stop();utilityWatcher.waitForFinished();watcher.waitForFinished();releaseAll();prefs.sync();
    }
};
void Mixer::source(QVBoxLayout *box,QString id,bool idle){
    auto &a=states[id];auto app=current.apps[id];
    if(!a.link || idle){
        auto h=row(box);label(h,fontMetrics().elidedText(app.name,Qt::ElideRight,260),12);h->addStretch();
        if(idle)button(h,modes[a.mix.mode],"Open source controls",[this,id]{focusedSource=id;states[id].expanded=true;rebuild();});
        button(h,a.link?"−":"+",a.link?"Release stream":"Link this app",[this,id]{link(id);});
        button(h,"◌","Hide source",[this,id]{hideSource(id,true);})->setFixedWidth(27);
        return;
    }
    auto card=new QFrame;card->setObjectName("card");
    auto v=new QVBoxLayout(card);v->setContentsMargins(11,look.compact?5:10,11,look.compact?5:10);v->setSpacing(5);
    auto h=row(v);
    auto icon=QIcon::fromTheme(app.icon);
    if(!icon.isNull())label(h,"")->setPixmap(icon.pixmap(20,20));else label(h,"♫",16);
    auto identity=new QVBoxLayout;identity->setSpacing(2);h->addLayout(identity,1);
    auto name=label(identity,fontMetrics().elidedText(app.name,Qt::ElideRight,144),14,true);
    if(!a.status.isEmpty())label(identity,a.status,10);
    name->setToolTip(app.name);h->addStretch();

    if(a.link && !blocked.contains(id) && !pause){
        button(h,modes[a.mix.mode],tips[a.mix.mode],[this,id]{drawerChanged=true;states[id].expanded=!states[id].expanded;rebuild();},a.expanded);
        button(h,"S","Solo among linked apps",[this,id]{solo=solo==id?QString():id;mixAll();rebuild();},solo==id);
    }
    button(h,"↳","Choose output for "+app.name,[this,id]{states[id].routing=!states[id].routing;rebuild();},a.routing)->setFixedWidth(28);
    auto more=button(h,"•••","More options for "+app.name,[]{});more->setFixedWidth(30);
    auto actions=new QMenu(more);
    actions->addAction("Disconnect",this,[this,id]{link(id);});
    actions->addAction("Hide source",this,[this,id]{hideSource(id,true);});
    actions->addAction("About volume",this,[this]{QMessageBox::information(this,"App volume","The selected fill controls this app’s level; the light follows audio activity. Output and sound settings remain independent.");});
    more->setMenu(actions);
    if(a.link){
        if(a.routing){
        auto outputRow=row(v);auto picker=new QComboBox;picker->setAccessibleName("Output for "+app.name);
        picker->addItem("Default output",QString());
        for(auto entry:current.outputs){auto device=entry.toObject();picker->addItem(device["description"].toString(),device["name"].toString());}
        int selected=picker->findData(a.output);
        if(selected<0){picker->addItem("Output disconnected",a.output);selected=picker->count()-1;}
        picker->setCurrentIndex(selected);outputRow->addWidget(picker,1);
        if(!a.status.isEmpty()){label(outputRow,a.status,10);button(outputRow,"↻","Retry output",[this,id]{blocked.remove(id);states[id].retryAt=0;poll();});}
        connect(picker,qOverload<int>(&QComboBox::activated),this,[this,id,picker](int n){
            states[id].output=picker->itemData(n).toString();states[id].status.clear();states[id].routing=false;blocked.remove(id);focusedSource=id;apply(id);poll();rebuild();
        });
        }

        auto line=row(v);
        button(line,a.mute?"Muted":"Mute","Toggle mute",[this,id]{states[id].mute=!states[id].mute;apply(id);rebuild();},a.mute);
        slider(line,qRound(a.mix.volume*100),0,100,"Volume",[this,id](int n){states[id].mix.volume=n*.01f;apply(id);},&a.motion);


        if(a.expanded) {
            auto input=row(v);label(input,"Audio input",11,true);
            info(input,"Stereo / music captures two channels automatically. Real 7.1 creates an eight-channel destination and routes this app to it. Configure 7.1 speakers in the source; stereo material does not become discrete rear audio.");
            auto capture=new QComboBox;capture->setAccessibleName("Audio input mode");capture->addItems({"Stereo / music","Real 7.1"});capture->setCurrentIndex(a.mix.discrete?1:0);input->addWidget(capture,1);
            connect(capture,QOverload<int>::of(&QComboBox::activated),this,[this,id](int n){states[id].mix.discrete=n==1;apply(id);poll();rebuild();});
            if(a.mix.discrete){
                label(v,QString(app.nativeChannels>=8 ? "Source reports %1 channels" : "Stereo source · no discrete rear channels (%1 channels)").arg(app.nativeChannels),10)->setWordWrap(true);
                if(a.route)label(v,"Output device: "+a.route->sink,10)->setWordWrap(true);
                auto order=row(v);label(order,"Channel order",11);auto choice=new QComboBox;choice->addItems({"WAV / Windows","Side surrounds first"});choice->setCurrentIndex(a.mix.sideFirst?1:0);order->addWidget(choice,1);
                connect(choice,qOverload<int>(&QComboBox::activated),this,[this,id](int n){states[id].mix.sideFirst=n==1;apply(id);});
            }
            int from=priorMode.contains(id)?priorMode.take(id):a.mix.mode;
            auto rail=new PresetRail(look.motion?from:a.mix.mode,a.mix.mode,look.c[a.mix.mode==3?3:13+a.mix.mode]);
            v->addWidget(rail);
            auto buttons=new QHBoxLayout(rail);buttons->setSpacing(6);buttons->setContentsMargins(0,0,0,0);
            for(int i=0;i<4;i++){
                auto b=button(buttons,modes[i],tips[i],[this,id,i]{stopPreview();priorMode[id]=states[id].mix.mode;drawerChanged=true;selectScene(id,i);apply(id);rebuild();},a.mix.mode==i);
                if(a.mix.mode==i)b->setStyleSheet("color:"+look.c[i==3?3:13+i].name()+";");
            }
            label(v,tips[a.mix.mode],11);
            if(a.mix.mode>=2){
                tuningUI(v,id);
            }
        }
    }
    box->addWidget(card);
}


void Mixer::utilitiesUI(QVBoxLayout *box){
    auto defaults=row(box);label(defaults,"Default devices",14,true);
    info(defaults,"Sets system defaults for apps that follow them. Apps with an explicit device keep their own choice. Discrete surround keeps its virtual capture endpoint.");
    auto devicePicker=[this,box](QString title,QJsonArray devices,QString selected,QString command){
        auto r=row(box);label(r,title);auto cb=new QComboBox;cb->setAccessibleName(title);r->addWidget(cb,1);
        for(auto value:devices){auto d=value.toObject();cb->addItem(d["description"].toString(d["name"].toString()),d["name"].toString());}
        cb->setCurrentIndex(cb->findData(selected));cb->setEnabled(cb->count()>0);
        connect(cb,QOverload<int>::of(&QComboBox::activated),this,[this,cb,command](int i){
            auto name=cb->itemData(i).toString();ctl({command,name});
            auto actual=QString::fromUtf8(ctl({command=="set-default-sink"?"get-default-sink":"get-default-source"}));
            if(actual!=name)QMessageBox::information(this,"Default device","Could not change the default device. Reconnect it and try again.");
            pollUtilities();poll();
        });
    };
    devicePicker("Audio output",current.outputs,current.output,"set-default-sink");
    devicePicker("Microphone",utility.microphones,utility.defaultInput,"set-default-source");

    option(box,"Music player","mediaWidget",false,"Show playback controls for the selected MPRIS player.");
    if(prefs.value("mediaWidget",false).toBool()){
        auto r=row(box);label(r,"Music source");auto cb=new QComboBox;
        cb->addItem("Automatic · supported players","");
        for(auto v:utility.players){auto p=v.toObject();cb->addItem(p["name"].toString(),p["id"].toString());}
        auto selected=prefs.value("mediaSource").toString();
        if(!selected.isEmpty() && cb->findData(selected)<0)cb->addItem(selected.mid(23)+" (offline)",selected);
        cb->setCurrentIndex(qMax(0,cb->findData(selected)));r->addWidget(cb,1);
        connect(cb,QOverload<int>::of(&QComboBox::activated),this,[this,cb](int i){prefs.setValue("mediaSource",cb->itemData(i));pollUtilities();rebuild();});
        label(box,"Apple Music or YouTube Music in a browser requires that browser to expose MPRIS. Controls target one player service. Tabs may share it.",11)->setWordWrap(true);
    }
    option(box,"Show output sources","showOutputSources",true,"Hide all output cards, including sources that start later. Audio routing stays active.");
    auto r=row(box);label(r,"Source visibility",14,true);
    info(r,"Hidden cards keep their audio routing and settings. Restore them here.");
    button(r,"Show all","Restore all hidden sources",[this]{prefs.remove("hiddenSources");prefs.remove("hiddenNames");prefs.setValue("showOutputSources",true);rebuild();});
    button(r,"Hide all","Hide all output cards",[this]{for(auto id:current.apps.keys())hideSource(id,true);});
    auto ids=current.apps.keys();
    for(auto id:prefs.value("hiddenSources").toStringList())if(!ids.contains(id))ids.append(id);
    for(auto id:ids){
        auto rowBox=row(box);auto name=current.apps.contains(id)?current.apps[id].name:prefs.value("hiddenNames/"+id,id).toString();
        label(rowBox,fontMetrics().elidedText(name,Qt::ElideRight,230));rowBox->addStretch();
        bool hidden=prefs.value("hiddenSources").toStringList().contains(id);
        button(rowBox,hidden?"Show":"Hide",hidden?"Show source":"Hide source",[this,id,hidden]{hideSource(id,!hidden);});
    }
}

void Mixer::microphoneUI(QVBoxLayout *box){
    auto controls=[this,box](QJsonObject o,bool stream){
        QString id=QString::number(o["index"].toInt());
        auto card=new QFrame;card->setObjectName("card");
        auto v=new QVBoxLayout(card);v->setContentsMargins(11,8,11,8);v->setSpacing(2);
        auto r=row(v);
        auto name=stream?o["properties"].toObject()["application.name"].toString("Recording app"):o["description"].toString(o["name"].toString());
        label(r,fontMetrics().elidedText(name,Qt::ElideRight,245),13,true)->setToolTip(name);
        r->addStretch();
        QString kind=stream?"source-output":"source";
        if(stream){
            button(r,"⌄","Choose microphone",[this,id,o]{
                QMenu menu;
                for(auto value:utility.microphones){
                    auto device=value.toObject();
                    auto action=menu.addAction(device["description"].toString());
                    action->setCheckable(true);action->setChecked(device["index"]==o["source"]);
                    connect(action,&QAction::triggered,this,[this,id,device]{inputCommand({"move-source-output",id,QString::number(device["index"].toInt())});});
                }
                menu.exec(QCursor::pos());
            });
        }
        button(r,o["mute"].toBool()?"⊘":"Mic","Mute input",[this,id,kind,o]{inputCommand({"set-"+kind+"-mute",id,o["mute"].toBool()?"0":"1"});},o["mute"].toBool())->setFixedWidth(37);
        auto gain=row(v);
        slider(gain,qBound(0,inputLevel(o),100),0,100,"Microphone level",[this,id,kind](int n){
            inputCommand({"set-"+kind+"-volume",id,QString::number(n)+"%"});
        });
        box->addWidget(card);
    };
    QJsonObject primary;
    for(auto value:utility.microphones){
        auto o=value.toObject();
        if(o["name"].toString()==utility.defaultInput){primary=o;break;}
    }
    if(primary.isEmpty()&&!utility.microphones.isEmpty())primary=utility.microphones.first().toObject();
    if(!primary.isEmpty())controls(primary,false);
    else label(box,"No microphone connected",12);
    auto detail=row(box);
    info(detail,"Device gain affects every app sharing that microphone. App recording sliders affect only that stream. Use the arrow beside an app to choose its microphone.");
    detail->addStretch();
    if(utility.microphones.size()>1)
        button(detail,otherInputs?"Fewer inputs":"Other inputs · "+QString::number(utility.microphones.size()-1),"Show other microphones",[this]{otherInputs=!otherInputs;rebuild();});
    if(otherInputs)for(auto value:utility.microphones){
        if(value.toObject()["index"]!=primary["index"])controls(value.toObject(),false);
    }
    if(!utility.recordings.isEmpty()){
        label(box,"Recording apps",11);
        for(auto value:utility.recordings)controls(value.toObject(),true);
    }
    if(!utilityError.isEmpty())label(box,utilityError,11)->setWordWrap(true);
}
void Mixer::playerUI(QVBoxLayout *box){
    auto p=player();
    auto card=new MusicCard(&look,p["playing"].toBool());
    auto v=new QVBoxLayout(card);auto r=row(v);
    auto title=p.isEmpty()?"No supported player active":p["title"].toString();
    label(r,"♫",16,true)->setStyleSheet("color:"+look.c[1].name());
    auto song=label(r,fontMetrics().elidedText(title,Qt::ElideRight,175),13,true);song->setToolTip(title);
    if(look.glow && p["playing"].toBool()){
        auto glow=new QGraphicsDropShadowEffect(song);glow->setOffset(0,0);glow->setBlurRadius(7);glow->setColor(fade(look.c[1],.35));song->setGraphicsEffect(glow);
    }
    r->addStretch();
    if(!p.isEmpty()){
        auto id=p["id"].toString();bool playing=p["playing"].toBool();
        button(r,"|‹","Previous track",[this,id]{playerCommand(id,"Previous");})->setEnabled(p["previous"].toBool()&&!commandBusy);
        button(r,playing?"Ⅱ":"▶",playing?"Pause music":"Play music",[this,id,playing]{playerCommand(id,playing?"Pause":"Play");},playing)->setEnabled(p[playing?"pause":"play"].toBool()&&!commandBusy);
        button(r,"›|","Next track",[this,id]{playerCommand(id,"Next");})->setEnabled(p["next"].toBool()&&!commandBusy);
        label(v,p["artist"].toString()+" · "+p["name"].toString(),11);
    }else label(v,"Choose a player in Audio settings",11);
    if(!utilityError.isEmpty())label(v,utilityError,11)->setWordWrap(true);
    box->addWidget(card);
}


void Mixer::savedTuningsUI(QVBoxLayout *box,QString id){
    button(box,tuningLibraries.contains(id)?"⌄ Saved tunings":"› Saved tunings","Save and share sound only; volume and routing stay unchanged",[this,id]{if(tuningLibraries.contains(id))tuningLibraries.remove(id);else tuningLibraries.insert(id);rebuild();});
    if(!tuningLibraries.contains(id))return;
    QJsonArray library;decodeTunings(prefs.value("soundTunings").toByteArray(),library);
    auto r=row(box);auto name=new QLineEdit;name->setPlaceholderText("Tuning name");name->setMaxLength(48);name->setAccessibleName("Saved tuning name");r->addWidget(name,1);
    button(r,"Save","Matching names replace the saved tuning",[this,id,name,library]()mutable{
        auto m=id=="__defaults__"?loadDefaults():states[id].mix;
        QJsonArray values;for(float x:m.profile())values.append(x);
        QJsonObject item{{"name",name->text().trimmed()},{"mode",m.mode},{"values",values}};
        if(!validTuning(item)){tuningMessage="Choose Studio or Room and a tuning name.";rebuild();return;}
        int found=-1;for(int i=0;i<library.size();i++)if(library[i].toObject()["name"].toString().compare(item["name"].toString(),Qt::CaseInsensitive)==0)found=i;
        if(found>=0)library.replace(found,item);else if(library.size()<64)library.append(item);else{tuningMessage="Library limit: 64 tunings";rebuild();return;}
        prefs.setValue("soundTunings",encodeTunings(library));tuningMessage="Saved";rebuild();
    });
    for(auto entry:library){auto item=entry.toObject();auto line=row(box);
        button(line,item["name"].toString(),"Apply sound without changing volume, mute or routing",[this,id,item]{
            auto values=item["values"].toArray();QVariantList data;for(auto v:values)data<<v.toDouble();
            if(id=="__defaults__"){prefs.setValue("defaults/mode",item["mode"].toInt());prefs.setValue("defaults/tuning",data);}
            else{selectScene(id,item["mode"].toInt());auto &m=states[id].mix;m.customized=true;for(int i=0;i<29;i++)m.tuning[i]=values[i].toDouble();apply(id);}
            tuningMessage="Applied · volume and routing unchanged";rebuild();
        });
        line->addStretch();button(line,"×","Delete saved tuning",[this,item,library]()mutable{for(int i=0;i<library.size();i++)if(library[i]==item){library.removeAt(i);break;}prefs.setValue("soundTunings",encodeTunings(library));rebuild();});
    }
    auto share=row(box);
    button(share,"Copy library","Copy portable tuning JSON",[this,library]{QApplication::clipboard()->setText(QString::fromUtf8(encodeTunings(library)));tuningMessage="Library copied";rebuild();});
    button(share,"Paste library","Import without replacing existing names",[this,library]()mutable{
        QJsonArray incoming;auto data=QApplication::clipboard()->text().toUtf8();
        if(!decodeTunings(data,incoming)){tuningMessage="Not a valid Arcveil tuning library. Nothing changed.";rebuild();return;}
        QSet<QString> names;for(auto item:library)names.insert(item.toObject()["name"].toString().toLower());
        int added=0;for(auto item:incoming)if(!names.contains(item.toObject()["name"].toString().toLower())){library.append(item);added++;}
        if(library.size()>64){tuningMessage="Library limit: 64 tunings. Nothing changed.";rebuild();return;}
        prefs.setValue("soundTunings",encodeTunings(library));tuningMessage=QString("Imported %1 tunings · existing names kept").arg(added);rebuild();
    });
    if(!tuningMessage.isEmpty())label(box,tuningMessage,11)->setWordWrap(true);
}
void Mixer::tuningUI(QVBoxLayout *box,QString id){
    savedTuningsUI(box,id);
    auto mix=id=="__defaults__"?loadDefaults():states[id].mix;
    auto values=mix.profile();
    auto header=row(box);label(header,"Headphone room",13,true);
    info(header,"Measured ear filters place virtual speakers. Stereo capture supplies only the front pair. The generated test uses seven discrete surround speakers. Keep already binaural game output on Native.");
    header->addStretch();
    button(header,preview.state()==QProcess::NotRunning?"Listen":"Stop test","Play surround test",[this,id]{
        if(preview.state()!=QProcess::NotRunning){stopPreview();return;}
        previewSource=id;previewAngle=0;previewBytes.clear();plainTest=false;
        preview.start(QCoreApplication::applicationFilePath(),{"--surround-test"});
    });
    if(preview.state()!=QProcess::NotRunning && previewSource==id){
        auto orbit=new SpeakerOrbit(&look,values,&previewAngle);box->addWidget(orbit);visuals<<orbit;
        auto compare=row(box);
        button(compare,"Surround","Compare surround",[this,id]{plainTest=false;updatePreview(id);},!plainTest);
        button(compare,"Plain","Compare plain stereo",[this,id]{plainTest=true;updatePreview(id);},plainTest);
        auto level=row(box);label(level,"Test level",11)->setFixedWidth(55);
        slider(level,qRound(previewGain*100),0,30,"Test level",[this,id](int n){previewGain=n*.01f;updatePreview(id);});
    }
    auto groups=row(box);QStringList names={"Position","Height","Ears","Room","Tone"};
    for(int i=0;i<5;i++)button(groups,names[i],names[i],[this,i]{tuneGroup=i;rebuild();},tuneGroup==i);
    auto set=[this,id](int index,float value){
        if(id=="__defaults__"){
            Mix m=loadDefaults();m.tuning=m.profile();m.customized=true;m.tuning[index]=value;
            QVariantList data;for(float x:m.tuning)data<<x;prefs.setValue("defaults/tuning",data);
        }else{
            auto &m=states[id].mix;m.tuning=m.profile();m.customized=true;m.tuning[index]=value;apply(id);
        }
        updatePreview(id);
    };
    for(auto knob:headKnobs()[tuneGroup]){
        auto r=row(box);label(r,knob.name,11)->setFixedWidth(45);info(r,knobHelp(knob.index));
        double scale=knob.unit=="°"?1:100;
        auto f=new Fader(&look,qRound(values[knob.index]*scale),qRound(knob.low*scale),qRound(knob.high*scale));
        f->setAccessibleName(knob.name);r->addWidget(f,1);
        auto number=label(r,QString::number(values[knob.index],'f',scale==1?0:2)+knob.unit,11);number->setFixedWidth(53);
        connect(f,&QSlider::valueChanged,this,[=](int n){set(knob.index,float(n/scale));number->setText(QString::number(n/scale,'f',scale==1?0:2)+knob.unit);});
        button(r,"↺","Reset "+knob.name+" to default",[this,id,knob,set]{Mix reference;reference.mode=id=="__defaults__"?loadDefaults().mode:states[id].mix.mode;set(knob.index,reference.profile()[knob.index]);rebuild();})->setFixedWidth(22);
    }
    auto footer=row(box);label(footer,mix.discrete?"Discrete 7.1 · headphone rendering":"Stereo capture · virtual front pair",10);footer->addStretch();
    button(footer,"Reset "+QStringList{"Position","Height","Ears","Room","Tone"}[tuneGroup],"Reset only the open surround group",[this,id,set]{
        Mix reference;reference.mode=id=="__defaults__"?loadDefaults().mode:states[id].mix.mode;
        auto values=reference.profile();for(auto knob:headKnobs()[tuneGroup])set(knob.index,values[knob.index]);
        updatePreview(id);rebuild();
    });
}

void Mixer::options(QVBoxLayout *box){
    auto h=row(box);
    QStringList tabs={"Style","Audio","Menu","General"};
    for(int i=0;i<4;i++)button(h,tabs[i],tabs[i],[this,i]{stopPreview();tab=i;rebuild();},tab==i);
    auto choice=[&](QString title,QString k,QStringList names,int fallback){
        auto r=row(box);label(r,title);r->addStretch();
        auto cb=new QComboBox;cb->addItems(names);cb->setCurrentIndex(prefs.value(k,fallback).toInt());r->addWidget(cb);
        connect(cb,QOverload<int>::of(&QComboBox::activated),this,[this,k](int i){prefs.setValue(k,i);rebuild();});
    };
    if(tab==0){
        auto header=row(box);label(header,"Appearance",14,true);info(header,"Choose a theme or customize individual colors.");header->addStretch();
        button(header,editing?"‹ Back":"Custom",editing?"Back to appearance":"Customize colors",[this]{editing=!editing;rebuild();},editing);
        if(!editing){
        auto library=row(box);
        QString currentTheme=prefs.value("custom").toBool()?prefs.value("monkeyTheme","Custom").toString():prefs.value("theme","Ember").toString();
        currentTheme.replace('_',' ');
        button(library,"Theme library · "+currentTheme+(themeLibraryOpen?"  ⌃":"  ⌄"),"Open theme library",[this]{themeLibraryOpen=!themeLibraryOpen;rebuild();});
        if(themeLibraryOpen){
        auto themesBox=new QComboBox;themesBox->setEditable(true);themesBox->setInsertPolicy(QComboBox::NoInsert);themesBox->setMaxVisibleItems(12);
        auto brightness=row(box);
        QStringList groups={"All","Dark","Light"};for(int i=0;i<groups.size();i++)button(brightness,groups[i],"Browse "+groups[i]+" themes",[this,i]{themeCategory=i;rebuild();},themeCategory==i);
        themesBox->setToolTip("Search themes");
        const QStringList nativeOrder={"Neon Drift","Arcveil","Gruvbox","Catppuccin Mocha","Nord","Dracula","Tokyo Night","Solarized Dark","Rosé Pine","Ember"};
        for(auto name:nativeOrder){
            auto c=themes()[name].split(' ');
            if(themeCategory && lightTheme(QColor("#"+c[0]))!=(themeCategory==2))continue;
            QPixmap image(24,16);image.fill(QColor("#"+c[0]));
            QPainter p(&image);p.setBrush(QColor("#"+c[1]));p.setPen(Qt::NoPen);p.drawEllipse(8,3,10,10);p.end();
            themesBox->addItem(QIcon(image),name,"native:"+name);
        }
        for(auto value:uniqueImportedThemes()){
            auto t=value.toObject();if(themeCategory && lightTheme(QColor(t["bg"].toString()))!=(themeCategory==2))continue;QPixmap image(24,16);image.fill(QColor(t["bg"].toString()));
            QPainter p(&image);p.setBrush(QColor(t["main"].toString()));p.setPen(Qt::NoPen);p.drawEllipse(8,3,10,10);p.end();
            auto name=t["name"].toString();auto display=name;display.replace('_',' ');
            themesBox->addItem(QIcon(image),display,name);
        }
        QString selected=prefs.value("custom").toBool()?prefs.value("monkeyTheme").toString():"native:"+prefs.value("theme","Ember").toString();
        themesBox->setCurrentIndex(qMax(0,themesBox->findData(selected)));
        themesBox->completer()->setFilterMode(Qt::MatchContains);themesBox->completer()->setCaseSensitivity(Qt::CaseInsensitive);
        box->addWidget(themesBox);
        connect(themesBox,QOverload<int>::of(&QComboBox::activated),this,[this,themesBox](int index){
            auto chosen=themesBox->itemData(index).toString();if(chosen.isEmpty())return;
            if(chosen.startsWith("native:")){
                prefs.setValue("theme",chosen.mid(7));prefs.remove("monkeyTheme");prefs.setValue("custom",false);rebuild();return;
            }
            for(auto value:monkeyThemes()){
                auto t=value.toObject();if(t["name"].toString()!=chosen)continue;
                QMap<QString,QString> colors={{"Background","bg"},{"Glass","bg"},{"Text","text"},{"Icons","text"},
                  {"Accent","main"},{"Highlight","caret"},{"Strand A","caret"},{"Strand B","main"},{"Bloom","main"},
                  {"Resting","sub"},{"Sliders","main"},{"Meters","main"},{"Direct","main"},{"Arena","main"},{"Studio","caret"},{"Cinema","error"}};
                for(auto it=colors.begin();it!=colors.end();++it)prefs.setValue("ink/"+it.key(),t[it.value()].toString());
                prefs.setValue("theme","Ember");prefs.setValue("custom",true);prefs.setValue("monkeyTheme",chosen);rebuild();break;
            }
        });
        }
        auto surfaces=row(box);
        for(bool cards:{true,false})button(surfaces,cards?"Glass cards":"Single surface","Choose layout",[this,cards]{prefs.setValue("cards",cards);rebuild();},look.cards==cards);
        info(surfaces,"Glass cards separate each source. Single surface removes the extra background.");
        }else{
        auto colors=row(box);
        auto select=new QComboBox;select->addItems(parts());colors->addWidget(select,1);
        button(colors,"Custom…","Pick a color",[this,select]{
            int i=select->currentIndex();
            auto color=QColorDialog::getColor(look.c[i],this,parts()[i],QColorDialog::DontUseNativeDialog);
            if(color.isValid()){prefs.setValue("ink/"+parts()[i],color.name());prefs.setValue("custom",true);rebuild();}
        });
        button(colors,"Reset","Clear custom colors",[this]{prefs.remove("ink");prefs.setValue("custom",false);rebuild();});
        option(box,"Use custom colors","custom",false,"Override individual colors on the selected theme.");
        }
        auto line=row(box);label(line,"Transparency");
        slider(line,prefs.value("transparency",22).toInt(),0,75,"Transparency",[this](int n){
            prefs.setValue("transparency",n);setWindowOpacity(1-n*.006);
        });
        option(box,"Compact mixer","compact",false,"Keep the output in the header and tighten rows.");
        option(box,"Glow effects","glow",true,"Add bloom around active strands and sliders.");
        option(box,"Animations","motion",true,"Turn off rotation and live tray motion.");
    } else if(tab==1){
        option(box,"Bypass spatial processing","spatialBypass",false,"Compare the original signal while keeping volume, mute and output. Saved sound settings stay unchanged.");
        auto status=row(box);
        button(status,"Reconnect audio","Rebuild audio routes while keeping your mix",[this]{reconnect();});
        button(status,"Copy audio report","Copy local status without audio, song titles or device identifiers",[this]{
            QStringList lines={"Arcveil audio status","System: Linux","Mixing: "+QString(pause?"paused":"running"),"Spatial bypass: "+QString(prefs.value("spatialBypass",false).toBool()?"on":"off")};
            for(auto id:states.keys())if(states[id].link)lines<<current.apps[id].name+": "+modes[states[id].mix.mode]+" · "+(states[id].route?QString(states[id].mix.discrete?"8":"2")+" channels · 48000 Hz":"not connected");
            QApplication::clipboard()->setText(lines.join("\n"));
        });
        utilitiesUI(box);
        label(box,"New source defaults",15,true);
        label(box,"Existing apps keep their own settings.");
        choice("Listening mode","defaults/mode",modes,0);
        auto defaults=loadDefaults();
        if(defaults.mode>=2)tuningUI(box,"__defaults__");else savedTuningsUI(box,"__defaults__");
        label(box,"Native preserves binaural positioning already supplied by an app. Studio and Room render a stereo source as a pair of virtual speakers.",11)->setWordWrap(true);
    } else if(tab==2){
        choice("Tray icon","icon",{"Static","Pulse","Helix","Bars"},1);
        label(box,"Live icons use extra power. Energy saver reduces tray refreshes. Some desktops need a tray extension.")->setWordWrap(true);
        option(box,"Energy saver","eco",false,"Limit tray updates to six per second.");
        option(box,"Reactive volume glow","meters",true,"Brighten the filled track with each app’s sound. Requires glow and animations.");
        label(box,"Right-click the icon for quick controls. The mixer stays available as a window on desktops without a tray.")->setWordWrap(true);
    } else {
        button(box,"Setup guide","Open setup guide",[this]{setupStep=0;setup=true;rebuild();});
        option(box,"Show info buttons","help",true,"Show explanations beside controls.");
        auto login=new QCheckBox("Launch at login");box->addWidget(login);
        QString file=QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)+"/autostart/arcveil.desktop";
        login->setChecked(QFile::exists(file));
        connect(login,&QCheckBox::clicked,this,[this,file,login](bool on){
            bool ok=false;
            if(!on)ok=QFile::remove(file);
            else {
                QDir().mkpath(QFileInfo(file).path());
                QSaveFile f(file);
                QString exe=qEnvironmentVariable("ARCVEIL_EXEC",QCoreApplication::applicationFilePath());
                if(!exe.contains(QRegularExpression("[^a-zA-Z0-9_./ +()-]")) && f.open(QIODevice::WriteOnly)){
                    f.write(("[Desktop Entry]\nType=Application\nName=Arcveil\nExec=\""+exe+"\"\n").toUtf8());
                    ok=f.commit();
                }
            }
            if(!ok){login->setChecked(!on);QMessageBox::warning(this,"Arcveil","Could not change startup. Check the install path and permissions.");}
        });
        label(box,"Arcveil   ·   0.13.0",16,true);
        choice("Check for updates","frequency",{"Manually","Daily","Weekly","Every two weeks","Monthly"},2);
        label(box,updateText)->setWordWrap(true);
        if(!installed && updater.state()==QProcess::NotRunning){
            if(available.isEmpty())button(box,"Check now","Look for a stable GitHub release",[this]{check(true);});
            else button(box,"Install "+available,"Verify and update on disk",[this]{check(true,true);});
        }
        label(box,"sl33py_builds   /   GPL-3.0-only");
        label(box,"Press + to link. S isolates a linked app. Pause returns all streams to their previous outputs. Ctrl+Q quits.")->setWordWrap(true);
        button(box,"Quit Arcveil","Release all audio and quit",[]{qApp->quit();});
        button(box,"GitHub and releases","Open project",[this]{QDesktopServices::openUrl(QUrl("https://github.com/Sl33pyJ/Arcveil/releases"));});
    }
}

void Mixer::setupUI(QVBoxLayout *box){
    const QStringList titles={"Welcome to Arcveil","Choose your devices","Check Linux audio","Your first source","Try the surround test","Stereo or real 7.1?","Make it yours"};
    label(box,QString("Setup · %1 of 7").arg(setupStep+1),11);
    label(box,titles[setupStep],17,true);
    auto paragraph=[this,box](QString text){label(box,text,12)->setWordWrap(true);};
    if(setupStep==0){
        paragraph("A separate volume, output and sound for each app. Run Arcveil as your desktop user. Start with stereo; no virtual driver or administrator access is needed.");
        paragraph("This guide does not connect sources or change your audio server automatically. Optional integrations can be skipped.");
    }else if(setupStep==1){
        paragraph("Choose your headphones or speakers in the desktop sound settings. Arcveil's Output menu also sets the default output. Per-app branch controls choose independent destinations.");
        paragraph("Settings → Audio → Default devices chooses the microphone and output. Start with a comfortable volume. Device microphone gain affects all apps using that input.");
        paragraph("Current output: "+(current.label.isEmpty()?QString("not available"):current.label));
    }else if(setupStep==2){
        paragraph(current.valid?"Audio server connected through the PulseAudio interface.":"No usable audio output detected. Start PipeWire with pipewire-pulse, or PulseAudio, and select a physical output.");
        paragraph("Native ALSA, JACK or PipeWire clients outside the Pulse interface may not appear. Arcveil's window works even if your desktop has no tray. Glass depends on desktop compositing.");
        button(box,"Check again","Refresh audio connection",[this]{poll();pollUtilities();});
        paragraph("On Bazzite use Desktop Mode. On GNOME a tray extension is optional; the mixer window remains usable.");
    }else if(setupStep==3){
        paragraph("Play audio, expand Other apps and press + beside its source. Each source keeps its own volume and output. Studio renders virtual front speakers; Native preserves an existing binaural mix.");
        paragraph("S solos linked apps. More contains Hide and Disconnect. Hiding keeps processing active. Pause releases streams to their previous destinations, which may be louder.");
    }else if(setupStep==4){
        paragraph("Use headphones and a comfortable device volume. The optional rotating knock checks the renderer, not a live source.");
        button(box,preview.state()==QProcess::NotRunning?"Play surround test":"Stop test","Play surround test",[this]{
            if(preview.state()!=QProcess::NotRunning){stopPreview();return;}
            previewSource="__setup__";previewAngle=0;previewBytes.clear();plainTest=false;previewGain=.06f;
            preview.start(QCoreApplication::applicationFilePath(),{"--surround-test"});
        });
        if(preview.state()!=QProcess::NotRunning){
            auto orbit=new SpeakerOrbit(&look,Mix{}.profile(),&previewAngle);box->addWidget(orbit);visuals<<orbit;
            auto compare=row(box);button(compare,"Surround","Surround comparison",[this]{plainTest=false;updatePreview("__setup__");},!plainTest);
            button(compare,"Plain","Plain comparison",[this]{plainTest=true;updatePreview("__setup__");},plainTest);
        }
        paragraph("Direct: original signal with volume. Native: preserve existing binaural cues. Studio: virtual front speakers. Room: deeper ambience. Real 7.1 needs separate source channels.");
        auto details=new QGroupBox("Surround controls");auto rows=new QVBoxLayout(details);box->addWidget(details);
        for(int i=0;i<5;i++)for(auto knob:headKnobs()[i]){auto r=row(rows);label(r,QStringList{"Position","Height","Ears","Room","Tone"}[i]+" · "+knob.name,11);info(r,knobHelp(knob.index));}
        paragraph("Use an individual reset arrow for one value, or Reset followed by the group name for only that open group. Other groups and routing stay unchanged.");
    }else if(setupStep==5){
        paragraph("Choose Stereo / music for ordinary playback. For Real 7.1, Arcveil creates an eight-channel app sink and routes the source into it. Select 7.1 speakers in the source and restart playback if required.");
        paragraph("Check the source-reported channel count. Server remixing of a stereo song is not real rear information. The Listen test is generated separately and does not prove that the source sends 7.1.");
        paragraph("Use one headphone renderer: Native for already-binaural output, or disable the source's headphone processing before sending discrete speakers.");
    }else{
        paragraph("Room and Decay are per source. Room at zero removes its diffuse tail; Decay is easiest to hear after a short sound stops. Studio and Room keep separate tunings.");
        paragraph("Settings controls themes, reduced effects, default devices, source visibility, MPRIS music controls and updates. This guide is always available in General.");
        paragraph("If a forced exit leaves audio missing, move the affected app back to a real output with your desktop mixer. Audio → Reconnect audio rebuilds linked routes without erasing your mix.");
    }
    auto actions=row(box);
    auto back=button(actions,"Back","Previous setup step",[this]{stopPreview();setupStep=qMax(0,setupStep-1);rebuild();});back->setEnabled(setupStep>0);
    actions->addStretch();
    auto finish=[this]{stopPreview();prefs.setValue("setupComplete",true);setup=false;settings=false;rebuild();};
    button(actions,"Skip setup","Skip setup",finish);
    button(actions,setupStep==6?"Open mixer":"Next",setupStep==6?"Finish setup":"Next setup step",[this,finish]{if(setupStep==6)finish();else{stopPreview();setupStep++;rebuild();}});
}

void Mixer::render(){
    look.read(prefs);tray.setIcon(mark);
    int page=settings?tab:-1;
    bool switching=lastPage!=page;
    bool iris=(lastPage==-1)!=(page==-1);
    int priorHeight=height();
    double start=settings?0.:1.;
    int span=priorHeight;
    if(auto layer=dynamic_cast<IrisLayer*>(previous.data());layer && iris){
        start=layer->radiusFraction;
        span=qMax(span,layer->height());
        layer->hide();
    }
    QPixmap old;
    if(lastPage!=-2 && switching && isVisible() && look.motion)old=scroll->grab();
    if(previous)delete previous.data();
    lastPage=page;
    setWindowOpacity(1-prefs.value("transparency",22).toInt()*.006);
    visuals.clear();
    int offset=scroll->verticalScrollBar()->value();
    auto body=new QWidget;
    auto box=new QVBoxLayout(body);box->setSpacing(look.compact?6:11);
    box->setContentsMargins(15,13,15,12);
    auto h=row(box);QPixmap badge(60,60);badge.fill(Qt::transparent);
    { QPainter icon(&badge);icon.setRenderHint(QPainter::Antialiasing);icon.setPen(Qt::NoPen);
      icon.setBrush(QColor(0,0,0,85));icon.drawRoundedRect(badge.rect(),17,17);
      icon.translate(30,30);icon.rotate(-40);auto still=look;still.motion=false;
      drawDNA(icon,QRectF(-31,-19,62,38),still,Motion{}); }
    badge.setDevicePixelRatio(2);label(h,"")->setPixmap(badge);
    label(h,settings?"Settings":"Arcveil",19,true);

    h->addStretch();
    if(!settings && !available.isEmpty())button(h,"Update","Open updates",[this]{settings=true;tab=3;rebuild();});
    auto coffee=button(h,"☕","Support sl33py_builds",[]{QDesktopServices::openUrl(QUrl("https://ko-fi.com/sl33pyt0ast"));});
    coffee->setStyleSheet("color:"+look.c[10].name());
    button(h,pause?"▶":"Ⅱ","Pause or resume all routing",[this]{togglePause();},pause);
    button(h,settings?"‹":"⚙","Settings",[this]{stopPreview();settings=!settings;if(!settings)editing=false;rebuild();});
    if(!warning.isEmpty())label(box,warning)->setWordWrap(true);
    if(setup)setupUI(box);
    else if(settings)options(box);
    else {
        if(!inputs){
            auto card=new QFrame;card->setObjectName("output");auto group=new QVBoxLayout(card);group->setSpacing(6);
            auto heading=row(group);auto text=new QVBoxLayout;heading->addLayout(text,1);
            label(text,"Output",10)->setStyleSheet("color:"+look.c[1].name());
            auto deviceName=row(text);
            label(deviceName,fontMetrics().elidedText(current.label.isEmpty()?"System default":current.label,Qt::ElideRight,220),13,true);
            button(deviceName,otherOutputs?"⌃":"⌄","Choose output",[this]{otherOutputs=!otherOutputs;rebuild();})->setFixedWidth(27);
            if(!look.compact)dna(heading,total)->setFixedWidth(90);
            auto volumeRow=[&](QJsonObject d,bool alternative){
                auto name=d["name"].toString(),description=d["description"].toString();
                if(alternative){auto choose=row(group);button(choose,description,"Use "+description,[this,name]{ctl({"set-default-sink",name});otherOutputs=false;poll();});}
                auto device=row(group);label(device,"♫",11)->setFixedWidth(18);
                auto volume=d["volume"].toObject();double sum=0;for(auto v:volume)sum+=v.toObject()["value"].toDouble();int value=volume.isEmpty()?0:qRound(sum/volume.size()/65536*100);
                slider(device,qMin(value,100),0,100,description+" volume",[name](int n){ctl({"set-sink-volume",name,QString::number(n)+"%"});});
            };
            for(auto entry:current.outputs){auto d=entry.toObject();if(d["name"]==current.output)volumeRow(d,false);}
            if(otherOutputs){for(auto entry:current.outputs){auto d=entry.toObject();if(d["name"]!=current.output)volumeRow(d,true);}}
            box->addWidget(card);
        }
        if(!inputs && prefs.value("mediaWidget",false).toBool())playerUI(box);
        auto title=row(box);
        label(title,inputs?"Microphones":"Apps",13,true)->setStyleSheet("font-weight:bold;color:"+look.c[1].name()+";font-size:10px;");
        info(title,"Link a playing app with +. Select its mode button to open its controls.");
        title->addStretch();
        button(title,"♫","Output sources",[this]{inputs=false;rebuild();},!inputs);
        button(title,"Mic","Microphones",[this]{inputs=true;pollUtilities();rebuild();},inputs);
        if(inputs)label(title,QString::number(utility.recordings.size())+" recording",11);
        else if(!solo.isEmpty())button(title,"Clear solo","Restore linked sources",[this]{solo.clear();mixAll();rebuild();});
        if(inputs)microphoneUI(box);
        else if(!prefs.value("showOutputSources",true).toBool()){
            button(box,"Sources hidden · manage visibility","Manage visibility",[this]{settings=true;tab=1;rebuild();});
        }else if(current.apps.isEmpty()){
            label(box,"Play a song or video",15,true);
            label(box,"Active playback streams will appear here.");
        }
        if(!inputs && prefs.value("showOutputSources",true).toBool()){
            QStringList pinned,others,idle;auto hidden=prefs.value("hiddenSources").toStringList();
            for(auto id:current.apps.keys())if(!hidden.contains(id)){if(states[id].link)pinned<<id;else others<<id;}
            std::sort(pinned.begin(),pinned.end(),[this](QString a,QString b){
                if((a==focusedSource)!=(b==focusedSource))return a==focusedSource;
                if(current.apps[a].inputs.isEmpty()!=current.apps[b].inputs.isEmpty())return !current.apps[a].inputs.isEmpty();
                return current.apps[a].name.localeAwareCompare(current.apps[b].name)<0;
            });
            for(auto id:pinned){if(current.apps[id].inputs.isEmpty() && id!=focusedSource)idle<<id;else source(box,id);}
            if(!idle.isEmpty()){
                button(box,QString("Idle apps · %1 %2").arg(idle.size()).arg(idleApps?"▴":"▾"),"Show idle apps",[this]{idleApps=!idleApps;rebuild();});
                if(idleApps)for(auto id:idle)source(box,id,true);
            }
            if(!others.isEmpty()){
                button(box,QString("Other apps · %1 %2").arg(others.size()).arg(otherApps?"▴":"▾"),"Show other apps",[this]{otherApps=!otherApps;rebuild();});
                if(otherApps)for(auto id:others)source(box,id);
            }
        }
    }
    box->addStretch();
    setStyleSheet(QString(R"(
    QWidget {color:%1;font-family:"DejaVu Sans";font-size:12px;}
    QScrollArea,QScrollArea>QWidget>QWidget {background:transparent;border:none;}
    QScrollArea {background:qlineargradient(x1:0,y1:0,x2:1,y2:1,stop:0 %2,stop:0.65 %3,stop:1 %4);}
    QPushButton,QComboBox {padding:6px 9px;border-radius:9px;border:1px solid transparent;background:rgba(255,255,255,15);}
    QPushButton:hover,QPushButton:focus,QPushButton[active=true] {border-color:rgba(255,255,255,28);color:%5;background:rgba(255,255,255,26);}
    QComboBox QAbstractItemView,QMenu,QDialog,QLineEdit {background:%3;color:%1;}
    QFrame#card {background:%6;border:1px solid rgba(255,255,255,12);border-radius:18px;}
    QFrame#output {background:qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 %2,stop:1 %4);border:1px solid rgba(255,255,255,12);border-radius:18px;}
    QScrollBar:vertical {width:6px;background:transparent;} QScrollBar::handle:vertical {background:%5;}
    )").arg(look.c[9].name(),blend(look.c[0],look.c[1],.13).name(),look.c[0].name(),
        blend(look.c[0],look.c[2],.14).name(),look.c[1].name(),look.cards?blend(look.c[8],Qt::white,.06).name():"transparent"));
    body->setMinimumHeight(body->sizeHint().height());
    scroll->setWidget(body);
    auto bounds=screen()->availableGeometry();
    int chrome=qMax(0,frameGeometry().height()-height());
    int goal=qMin(bounds.height()-qMax(46,chrome)-12,body->sizeHint().height()+4);
    if(isVisible() && switching && iris && look.motion){
        if(resizeMotion)delete resizeMotion.data();
        auto a=new QPropertyAnimation(this,"size",this);resizeMotion=a;
        a->setDuration(qMax(80,qRound(245*std::abs(start-(settings?1.:0.)))));
        a->setStartValue(size());a->setEndValue(QSize(width(),goal));
        a->setEasingCurve(QEasingCurve::InOutCubic);
        a->start(QAbstractAnimation::DeleteWhenStopped);
    }else if(isVisible() && drawerChanged && !switching) springHeight(priorHeight,goal);
    else { if(resizeMotion)delete resizeMotion.data(); resize(width(),goal); }
    drawerChanged=false;
    if(isVisible() && frameGeometry().bottom()>bounds.bottom()-5)
        move(x(),qMax(bounds.top()+5,bounds.bottom()-frameGeometry().height()-5));
    scroll->verticalScrollBar()->setValue(switching?0:offset);
    if(!old.isNull() && iris){
        previous=new IrisLayer(scroll,old,!settings,start,qMax(span,goal));
    }else if(!old.isNull()){
        auto snapshot=new QLabel(scroll);previous=snapshot;
        previous->setAttribute(Qt::WA_TransparentForMouseEvents);
        snapshot->setPixmap(old);previous->resize(old.size()/old.devicePixelRatio());
        auto fade=new QGraphicsOpacityEffect(previous);previous->setGraphicsEffect(fade);
        auto animation=new QPropertyAnimation(fade,"opacity",previous);
        animation->setDuration(240);animation->setEasingCurve(QEasingCurve::InOutCubic);
        animation->setStartValue(1.0);animation->setEndValue(0.0);
        connect(animation,&QPropertyAnimation::finished,previous.data(),&QObject::deleteLater);
        previous->show();animation->start();
    }
}

Mixer::Mixer() {
    setup=!prefs.value("setupComplete",false).toBool();
    setWindowTitle("Arcveil");
    QCoreApplication::setAttribute(Qt::AA_DontUseNativeMenuBar);
    mark=QIcon(QCoreApplication::applicationDirPath()+"/Mark.png");
    if(!QFile::exists(QCoreApplication::applicationDirPath()+"/Mark.png"))mark=QIcon("../Art/Mark.png");
    setWindowIcon(mark);
    setMinimumWidth(390);resize(390,360);
    auto root=new QVBoxLayout(this);root->setContentsMargins(0,0,0,0);
    scroll=new QScrollArea;scroll->setWidgetResizable(true);scroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);root->addWidget(scroll);
    tray.setIcon(mark);tray.setToolTip("Arcveil");tray.setContextMenu(&menu);
    auto open=[this](bool prefs){settings=prefs;if(!prefs){tab=0;editing=false;inputs=false;}rebuild();showNormal();raise();activateWindow();};
    menu.addAction("Mixer",this,[open]{open(false);});
    menu.addAction("Settings",this,[open]{open(true);});
    menu.addAction("Pause / resume",this,[this]{togglePause();});
    auto bypass=menu.addAction("Bypass spatial processing");bypass->setCheckable(true);bypass->setChecked(prefs.value("spatialBypass",false).toBool());
    connect(&menu,&QMenu::aboutToShow,this,[this,bypass]{bypass->setChecked(prefs.value("spatialBypass",false).toBool());});
    connect(bypass,&QAction::triggered,this,[this](bool on){prefs.setValue("spatialBypass",on);mixAll();rebuild();});
    menu.addAction("Reconnect audio",this,[this]{reconnect();});
    menu.addAction("Clear solo",this,[this]{solo.clear();mixAll();rebuild();});
    menu.addAction("Compact mixer",this,[this]{prefs.setValue("compact",!look.compact);rebuild();});
    menu.addAction("Quit",qApp,&QApplication::quit);
    connect(&tray,&QSystemTrayIcon::activated,this,[this,open](auto why){
        if(why==QSystemTrayIcon::Trigger){if(isVisible())hide();else open(false);}
    });
    if(QSystemTrayIcon::isSystemTrayAvailable())tray.show();
    new QShortcut(QKeySequence::Quit,this,[] {qApp->quit();});
    connect(&preview,&QProcess::started,this,[this]{updatePreview(previewSource);rebuild();});
    connect(&preview,QOverload<int,QProcess::ExitStatus>::of(&QProcess::finished),this,[this](int,QProcess::ExitStatus){if(!closing)rebuild();});
    connect(&preview,&QProcess::readyReadStandardOutput,this,[this]{
        previewBytes+=preview.readAllStandardOutput();
        while(previewBytes.size()>=4){memcpy(&previewAngle,previewBytes.constData(),4);previewBytes.remove(0,4);}
    });
    connect(&watcher,&QFutureWatcher<Snapshot>::finished,this,[this]{sync(watcher.result());});
    connect(&refresh,&QTimer::timeout,this,[this]{poll();});
    connect(&tick,&QTimer::timeout,this,[this]{frame();});
    connect(qApp,&QCoreApplication::aboutToQuit,this,[this]{shutdown();});
    connect(&updater,QOverload<int,QProcess::ExitStatus>::of(&QProcess::finished),this,[this](int code,QProcess::ExitStatus status){
        auto result=QString::fromUtf8(updater.readAllStandardOutput()).trimmed();
        if(code || status!=QProcess::NormalExit)updateText="Update failed. "+result.left(150);
        else if(result.startsWith("v")){available=result;updateText="Available on GitHub · "+result;tray.setToolTip("Arcveil · "+result+" available");}
        else {updateText=result;installed=result.startsWith("Installed ");}
        if(!closing && (settings || !available.isEmpty()))rebuild();
    });
    auto schedule=new QTimer(this);
    connect(schedule,&QTimer::timeout,this,[this]{check();});schedule->start(3600000);
    QTimer::singleShot(3000,this,[this]{check();});
    connect(&utilityWatcher,&QFutureWatcher<Utilities>::finished,this,[this]{
        if(closing)return;
        auto next=utilityWatcher.result();bool changed=next.signature()!=utility.signature();utility=next;
        utilityDirty=utilityDirty || changed;
        if(utilityDirty && isVisible() && QApplication::mouseButtons()==Qt::NoButton){utilityDirty=false;rebuild();}
    });
    connect(&utilityTimer,&QTimer::timeout,this,[this]{if(isVisible())pollUtilities();});
    utilityTimer.start(2000);pollUtilities();
    render();clock.start();tick.start(60);refresh.start(1500);poll();
}

int main(int argc,char **argv){
    if(argc==2 && !strcmp(argv[1],"--surround-test"))return headphonePreview(getenv("ARCVEIL_HEAD_DATA"));
    if(argc==6 && !strcmp(argv[1],"--stream")){
        prctl(PR_SET_PDEATHSIG,SIGTERM);
        return bridge(argv[2],argv[3],argv[4],atoi(argv[5]));
    }
    QApplication::setAttribute(Qt::AA_EnableHighDpiScaling);
    QApplication app(argc,argv);
    app.setApplicationName("Arcveil");app.setOrganizationName("sl33py_builds");
    auto head=QCoreApplication::applicationDirPath()+"/kemar.head";
    if(!QFile::exists(head))head=QCoreApplication::applicationDirPath()+"/../Core/Data/kemar.head";
    qputenv("ARCVEIL_HEAD_DATA",head.toUtf8());
    QLockFile lock(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation)+"/arcveil.lock");
    if(!lock.tryLock(50)){QMessageBox::information(nullptr,"Arcveil","Arcveil is already running. Check the tray.");return 1;}
    signal(SIGTERM,stop);signal(SIGINT,stop);
    Mixer w;w.show();
    return app.exec();
}
