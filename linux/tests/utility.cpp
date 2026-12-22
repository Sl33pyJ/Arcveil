#define main arcveil_entry
#include "../main.cpp"
#undef main
#include <iostream>
int main(int argc,char **argv){
    if(argc==4 && !strcmp(argv[1],"--stream"))return arcveil_entry(argc,argv);
    QApplication app(argc,argv);
    app.setOrganizationName("sl33py_builds");app.setApplicationName("Arcveil");
    auto wait=[](int ms){QElapsedTimer t;t.start();while(t.elapsed()<ms){QCoreApplication::processEvents();QThread::msleep(3);}};
    if(monkeyThemes().size()!=187)qFatal("Missing theme pack");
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
            click("Open theme library");
            for(auto cb:mixer.findChildren<QComboBox*>()){
                int index=cb->findData(name);
                if(index>=0){cb->setCurrentIndex(index);QMetaObject::invokeMethod(cb,"activated",Q_ARG(int,index));wait(500);return;}
            }
            qFatal("Missing imported theme");
        };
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
