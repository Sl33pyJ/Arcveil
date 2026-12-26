#define main arcveil_entry
#include "../main.cpp"
#undef main
#include <iostream>
int main(int argc,char **argv){
    if((argc==5 && !strcmp(argv[1],"--stream")) || (argc==2 && !strcmp(argv[1],"--surround-test")))return arcveil_entry(argc,argv);
    QApplication app(argc,argv);
    app.setOrganizationName("sl33py_builds");app.setApplicationName("Arcveil");
    qputenv("ARCVEIL_HEAD_DATA","../Core/Data/kemar.head");
    auto wait=[](int ms){QElapsedTimer t;t.start();while(t.elapsed()<ms){QCoreApplication::processEvents();QThread::msleep(3);}};
    if(monkeyThemes().size()!=187)qFatal("Missing theme pack");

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
        QSettings prefs;prefs.clear();prefs.setValue("frequency",0);
        Mixer mixer;mixer.show();wait(1600);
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
        QSettings prefs;prefs.clear();prefs.setValue("frequency",0);prefs.setValue("mediaWidget",app.arguments().contains("--with-media"));prefs.setValue("mediaSource","org.mpris.MediaPlayer2.TestOne");
        Mixer mixer;mixer.show();wait(1600);
        auto click=[&](QString name){
            for(auto b:mixer.findChildren<QPushButton*>())if(b->isVisible() && b->accessibleName()==name){b->click();wait(500);return;}
            qFatal("Missing control %s",qPrintable(name));
        };
        auto path=qEnvironmentVariable("SHOTS");
        if(!path.isEmpty())mixer.grab().save(path+"/Player.png");
        click("Link this app");click("Link this app");wait(600);
        if(ctl({"list","short","sinks"}).count("arcveil_")!=2)qFatal("Missing routes");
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
        click("Restore all hidden sources");
        if(!prefs.value("hiddenSources").toStringList().isEmpty())qFatal("Source not restored");
        click("Style");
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
        selectTheme("9009");
        if(prefs.value("ink/Text")!="#080909")qFatal("Incorrect light theme foreground");
        if(!path.isEmpty())mixer.grab().save(path+"/MonkeytypeLight.png");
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
