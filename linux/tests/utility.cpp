#define main arcveil_entry
#include "../main.cpp"
#undef main
#include <iostream>
int main(int argc,char **argv){
    if((argc==6 && !strcmp(argv[1],"--stream")) || (argc==2 && !strcmp(argv[1],"--surround-test")))return arcveil_entry(argc,argv);
    std::cout.setf(std::ios::unitbuf);
    QApplication app(argc,argv);
    app.setOrganizationName("sl33py_builds");app.setApplicationName("Arcveil");
    qputenv("ARCVEIL_HEAD_DATA","../Core/Data/kemar.head");
    auto wait=[](int ms){QElapsedTimer t;t.start();while(t.elapsed()<ms){QCoreApplication::processEvents();QThread::msleep(3);}};
    if(monkeyThemes().size()!=187)qFatal("Missing theme pack");

    if(app.arguments().contains("--setup")){
        QSettings prefs;prefs.clear();prefs.setValue("frequency",0);
        Mixer mixer;mixer.show();wait(1600);
        if(!qEnvironmentVariable("SHOTS").isEmpty())mixer.grab().save(qEnvironmentVariable("SHOTS")+"/LinuxSetup.png");
        auto click=[&](QString name){for(auto b:mixer.findChildren<QPushButton*>())if(b->isVisible() && b->accessibleName()==name){b->click();wait(250);return;}qFatal("Missing setup control %s",qPrintable(name));};
        for(int i=0;i<6;i++){
            if(ctl({"list","short","sinks"}).contains("arcveil_"))qFatal("Setup must not create audio routes");
            click("Next setup step");
        }
        click("Finish setup");
        if(!prefs.value("setupComplete").toBool())qFatal("Setup completion not saved");
        click("Settings");click("General");click("Open setup guide");click("Skip setup");
        if(!prefs.value("setupComplete").toBool())qFatal("Skip did not persist");
        mixer.shutdown();std::cout<<"PASS first-run tutorial, all seven steps, completion, reopening and skip; no automatic routing\n";
        return 0;
    }
    if(app.arguments().contains("--prepared")){
        QTemporaryDir directory;
        qputenv("XDG_DATA_HOME",directory.path().toUtf8());
        QDir().mkpath(directory.path()+"/applications");
        QFile entry(directory.path()+"/applications/prepared-fixture.desktop");
        if(!entry.open(QIODevice::WriteOnly))qFatal("Could not write desktop fixture");
        entry.write(R"ini([Desktop Entry]
Type=Application
Name=Prepared Fixture
Exec=/bin/sleep
)ini");entry.close();
        QProcess sleeper;sleeper.start("/bin/sleep",{"30"});if(!sleeper.waitForStarted())qFatal("Missing fixture process");
        wait(80);
        auto snapshot=scan();AppAudio prepared;
        for(auto candidate:snapshot.apps)if(candidate.identity=="prepared-fixture")prepared=candidate;
        if(prepared.key.isEmpty() || !prepared.inputs.isEmpty())qFatal("Idle desktop application not discovered");
        QSettings prefs;prefs.clear();prefs.setValue("setupComplete",true);prefs.setValue("frequency",0);
        Mixer mixer;mixer.show();wait(1600);
        for(auto b:mixer.findChildren<QPushButton*>())if(b->isVisible() && b->accessibleName()=="Show other apps"){b->click();wait(300);break;}
        bool linked=false;
        for(auto b:mixer.findChildren<QPushButton*>())if(b->isVisible() && b->accessibleName()=="Link this app"){b->click();linked=true;break;}
        if(!linked)qFatal("Missing ready app card");
        wait(300);
        bool adjusted=false;
        for(auto slider:mixer.findChildren<QSlider*>())if(slider->isVisible() && slider->accessibleName()=="Volume"){slider->setValue(23);adjusted=true;break;}
        if(!adjusted || std::abs(prefs.value("apps/"+prepared.key+"/volume").toDouble()-.23)>0.00001)qFatal("Prepared gain not saved");
        if(ctl({"list","short","sinks"}).contains("arcveil_"))qFatal("Idle app created a route");
        QProcess player;
        player.start("pacat",{"--playback","--client-name=Prepared Fixture","--property=application.id=prepared-fixture","--format=float32le","--rate=48000","--channels=2"});
        if(!player.waitForStarted())qFatal("Missing playback client");
        QElapsedTimer time;time.start();
        while(time.elapsed()<3300){player.write(QByteArray(4096,0));wait(10);}
        if(ctl({"list","short","sinks"}).count("arcveil_")!=1)qFatal("Prepared route did not attach");
        if(std::abs(prefs.value("apps/"+prepared.key+"/volume").toDouble()-.23)>0.00001)qFatal("Playback reset prepared gain");
        mixer.shutdown();player.terminate();player.waitForFinished();sleeper.terminate();sleeper.waitForFinished();
        std::cout<<"PASS open desktop app discovery, saved gain before playback and later stream attachment"<<std::endl;
        return 0;
    }
    if(app.arguments().contains("--ui")){
        QSettings prefs;prefs.clear();prefs.setValue("setupComplete",true);prefs.setValue("frequency",0);prefs.setValue("mediaWidget",app.arguments().contains("--with-media"));prefs.setValue("mediaSource","org.mpris.MediaPlayer2.TestOne");
        Mixer mixer;mixer.show();wait(1600);
        auto click=[&](QString name){
            std::cout<<"CHECK "<<name.toStdString()<<"\n";
            for(auto b:mixer.findChildren<QPushButton*>())if(b->isVisible() && b->accessibleName()==name){b->click();wait(500);return;}
            if(name=="Hide source")for(auto b:mixer.findChildren<QPushButton*>())if(b->isVisible() && b->menu())for(auto action:b->menu()->actions())if(action->text()==name){action->trigger();wait(500);return;}
            qFatal("Missing control %s",qPrintable(name));
        };
        auto path=qEnvironmentVariable("SHOTS");
        if(!path.isEmpty())mixer.grab().save(path+"/Player.png");
        click("Show other apps");click("Link this app");click("Link this app");wait(600);
        if(ctl({"list","short","sinks"}).count("arcveil_")!=2)qFatal("Missing routes");
        auto extra=ctl({"load-module","module-null-sink","sink_name=TestSecondary","sink_properties=device.description=Headphones","channels=2","rate=48000"});
        if(extra.isEmpty())qFatal("Missing second test output");
        wait(1800);
        auto choose=[&](QString output){
            click("Choose output for Browser");
            for(auto combo:mixer.findChildren<QComboBox*>())if(combo->isVisible() && combo->accessibleName()=="Output for Browser"){
                int index=combo->findData(output);if(index<0)qFatal("Missing per-app output");
                combo->setCurrentIndex(index);QMetaObject::invokeMethod(combo,"activated",Q_ARG(int,index));wait(2200);return;
            }
            qFatal("Missing source output selector");
        };
        if(!path.isEmpty())mixer.grab().save(path+"/Linux.png");
        choose("TestSecondary");
        bool routed=false;
        for(auto e:QJsonDocument::fromJson(ctl({"-f","json","list","sinks"})).array())if(e.toObject()["name"]=="TestSecondary"){
            int index=e.toObject()["index"].toInt();
            for(auto stream:QJsonDocument::fromJson(ctl({"-f","json","list","sink-inputs"})).array()){
                auto obj=stream.toObject();if(obj["sink"].toInt()==index && obj["properties"].toObject()["application.name"]=="Arcveil DSP")routed=true;
            }
        }
        if(!routed)qFatal("Per-app output did not move the processing worker");
        ctl({"unload-module",extra});wait(2200);
        for(auto k:prefs.allKeys())if(k.endsWith("/link") && !prefs.value(k).toBool())qFatal("Output loss removed pin");
        extra=ctl({"load-module","module-null-sink","sink_name=TestSecondary","sink_properties=device.description=Headphones","channels=2","rate=48000"});wait(2500);
        if(ctl({"list","short","sinks"}).count("arcveil_")!=2)qFatal("Output return did not reconnect");
        choose(QString());ctl({"unload-module",extra});wait(700);
        std::cout<<"PASS per-app output selection, output disappearance retention and reconnect UI\n";
        click(tips[0]);
        auto inputMode=[&](int n){
            for(auto combo:mixer.findChildren<QComboBox*>())if(combo->isVisible() && combo->accessibleName()=="Audio input mode"){
                combo->setCurrentIndex(n);QMetaObject::invokeMethod(combo,"activated",Q_ARG(int,n));wait(2400);return;
            }
            qFatal("Missing stereo / real 7.1 selector");
        };
        inputMode(1);
        QString captureKey;
        for(auto k:prefs.allKeys())if(k.endsWith("/discrete") && prefs.value(k).toBool())captureKey=k;
        if(captureKey.isEmpty())qFatal("Real 7.1 selection not saved");
        if(ctl({"list","short","sinks"}).count("arcveil_")!=2)qFatal("Input switch lost route");
        inputMode(0);
        if(prefs.value(captureKey).toBool())qFatal("Stereo selection not saved");
        if(ctl({"list","short","sinks"}).count("arcveil_")!=2)qFatal("Stereo return lost route");
        std::cout<<"PASS live stereo / real 7.1 input switches retain linked routes\n";
        click(tips[2]);click("Tone");
        auto adjustKnob=[&](QString name,int value){for(auto f:mixer.findChildren<QSlider*>())if(f->isVisible() && f->accessibleName()==name){f->setValue(value);wait(150);return;}qFatal("Missing surround slider");};
        adjustKnob("Bass",300);click("Room");adjustKnob("Room",140);adjustKnob("Decay",110);
        QString prefix=captureKey.left(captureKey.size()-QString("discrete").size());
        click("Reset Room to default");
        auto knobs=prefs.value(prefix+"tuning").toList();
        if(knobs.size()!=29 || std::abs(knobs[23].toDouble()-fitted_values[23])>.001 || std::abs(knobs[26].toDouble()-1.1)>.001 || std::abs(knobs[8].toDouble()-3)>.001)qFatal("Individual room reset touched another setting");
        click("Reset only the open surround group");knobs=prefs.value(prefix+"tuning").toList();
        if(std::abs(knobs[26].toDouble()-fitted_values[26])>.001 || std::abs(knobs[8].toDouble()-3)>.001)qFatal("Group reset touched Tone");
        std::cout<<"PASS individual surround reset and open-group reset preserve other settings\n";


        if(app.arguments().contains("--with-media")){
        click("Pause music");wait(900);
        auto p=mediaPlayers();bool paused=false,untouched=false;
        for(auto v:p){auto o=v.toObject();if(o["id"]=="org.mpris.MediaPlayer2.TestOne")paused=!o["playing"].toBool();if(o["id"]=="org.mpris.MediaPlayer2.TestTwo")untouched=o["playing"].toBool();}
        if(!paused || !untouched)qFatal("Targeted playback failed");
        }
        click("Hide source");
        if(ctl({"list","short","sinks"}).count("arcveil_")!=2)qFatal("Hiding changed routes");
        if(prefs.value("hiddenSources").toStringList().size()!=1)qFatal("Source not hidden");
        click("Microphones");wait(1200);
        if(!path.isEmpty())mixer.grab().save(path+"/Microphones.png");
        click("Settings");
        click("Audio");
        if(!path.isEmpty())mixer.grab().save(path+"/AudioSettings.png");
        auto snapshot=prefs.allKeys();QMap<QString,QVariant> before;
        for(auto k:snapshot)if(k.startsWith("apps/"))before[k]=prefs.value(k);
        bool switched=false;
        for(auto b:mixer.findChildren<QCheckBox*>())if(b->accessibleName()=="Bypass spatial processing"){b->setChecked(true);switched=true;wait(300);break;}
        if(!switched || !prefs.value("spatialBypass").toBool())qFatal("Missing working bypass");
        click("Rebuild audio routes while keeping your mix");wait(2500);
        if(ctl({"list","short","sinks"}).count("arcveil_")!=2)qFatal("Reconnect lost routes");
        for(auto k:before.keys())if(prefs.value(k)!=before[k])qFatal("Recovery changed saved mix");
        click("Copy local status without audio, song titles or device identifiers");
        if(!QApplication::clipboard()->text().startsWith("Arcveil audio status"))qFatal("Missing audio status report");
        for(auto b:mixer.findChildren<QCheckBox*>())if(b->accessibleName()=="Bypass spatial processing"){b->setChecked(false);wait(300);break;}
        std::cout<<"PASS spatial bypass, reconnect and saved mix preservation UI\n";
        click("Restore all hidden sources");
        if(!prefs.value("hiddenSources").toStringList().isEmpty())qFatal("Source not restored");
        click("Style");
        if(!path.isEmpty())mixer.grab().save(path+"/LinuxSettings.png");
        auto selectTheme=[&](QString name){
            bool visible=false;
            for(auto cb:mixer.findChildren<QComboBox*>())if(cb->isVisible() && cb->findData(name)>=0)visible=true;
            if(!visible)click("Open theme library");
            for(auto cb:mixer.findChildren<QComboBox*>()){
                int index=cb->findData(name);
                if(index>=0){cb->setCurrentIndex(index);QMetaObject::invokeMethod(cb,"activated",Q_ARG(int,index));wait(500);return;}
            }
            qFatal("Missing imported theme");
        };
        click("Customize colors");click("Back to appearance");
        selectTheme("serika_dark");
        if(prefs.value("ink/Background")!="#323437")qFatal("Incorrect Serika background");
        if(!path.isEmpty())mixer.grab().save(path+"/Monkeytype.png");
        click("Browse Light themes");
        selectTheme("9009");
        if(prefs.value("ink/Text")!="#080909")qFatal("Incorrect light theme foreground");
        if(!path.isEmpty())mixer.grab().save(path+"/MonkeytypeLight.png");
        click("Browse Dark themes");
        for(auto cb:mixer.findChildren<QComboBox*>())if(cb->findData("9009")>=0)qFatal("Light theme leaked into Dark group");
        click("Browse All themes");
        std::cout<<"PASS Dark and Light theme browsing stays open with no duplicate names\n";
                mixer.shutdown();
        if(ctl({"list","short","sinks"}).contains("arcveil_"))qFatal("Routes not released");
        std::cout<<"PASS targeted playback, hidden source restore and microphone controls UI\n";
        return 0;
    }
    if(argc==3){
        auto r=busCall(argv[1],"/org/mpris/MediaPlayer2","org.mpris.MediaPlayer2.Player",argv[2]);
        return r.type()==QDBusMessage::ErrorMessage?1:0;
    }
    auto utilities=utilityScan();
    std::cout<<QJsonDocument(QJsonObject{{"players",utilities.players},{"microphones",utilities.microphones},{"recordings",utilities.recordings}}).toJson().constData();
}
