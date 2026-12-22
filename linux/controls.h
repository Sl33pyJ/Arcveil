#pragma once
#include <QtDBus>
#include "audio.h"

inline QDBusMessage busCall(QString service,QString path,QString interface,QString method,QList<QVariant> arguments={}) {
    auto message=QDBusMessage::createMethodCall(service,path,interface,method);
    message.setArguments(arguments);
    return QDBusConnection::sessionBus().call(message,QDBus::Block,350);
}
inline QJsonArray mediaPlayers() {
    QJsonArray list;
    auto reply=busCall("org.freedesktop.DBus","/org/freedesktop/DBus","org.freedesktop.DBus","ListNames");
    if(reply.type()==QDBusMessage::ErrorMessage || reply.arguments().isEmpty())return list;
    for(auto service:qdbus_cast<QStringList>(reply.arguments()[0])) {
        if(!service.startsWith("org.mpris.MediaPlayer2."))continue;
        auto get=[&](QString iface) {
            auto r=busCall(service,"/org/mpris/MediaPlayer2","org.freedesktop.DBus.Properties","GetAll",{iface});
            return r.type()!=QDBusMessage::ErrorMessage && !r.arguments().isEmpty()?qdbus_cast<QVariantMap>(r.arguments()[0]):QVariantMap{};
        };
        auto props=get("org.mpris.MediaPlayer2.Player"),root=get("org.mpris.MediaPlayer2");
        auto metadata=qdbus_cast<QVariantMap>(props.value("Metadata"));
        if(props.isEmpty())continue;
        QJsonObject p;
        p["desktop"]=root.value("DesktopEntry").toString();p["id"]=service;p["name"]=root.value("Identity",service.mid(23)).toString();
        p["title"]=metadata.value("xesam:title",p["name"].toString()).toString();
        p["artist"]=metadata.value("xesam:artist").toStringList().join(", ");
        p["playing"]=props.value("PlaybackStatus").toString()=="Playing";
        for(auto pair:QList<QPair<QString,QString>>{{"play","CanPlay"},{"pause","CanPause"},{"next","CanGoNext"},{"previous","CanGoPrevious"}})
            p[pair.first]=props.value(pair.second).toBool() && props.value("CanControl").toBool();
        list.append(p);
    }
    return list;
}
struct Utilities {
    QJsonArray microphones,recordings,players;
    QString defaultInput;
    QByteArray signature() const {
        return QJsonDocument(QJsonArray{microphones,recordings,players,defaultInput}).toJson(QJsonDocument::Compact);
    }
};
inline Utilities utilityScan(bool media=true) {
    Utilities result;
    result.defaultInput=QString::fromUtf8(ctl({"get-default-source"}));
    for(auto value:QJsonDocument::fromJson(ctl({"-f","json","list","sources"})).array()){
        auto o=value.toObject();
        auto monitor=o.value("monitor_of_sink");
        if(o["name"].toString().contains(".monitor") || (monitor.isDouble() && monitor.toDouble()!=4294967295.0))continue;
        result.microphones.append(o);
    }
    for(auto value:QJsonDocument::fromJson(ctl({"-f","json","list","source-outputs"})).array()){
        auto o=value.toObject(); auto props=o["properties"].toObject();
        if(props["application.name"].toString().isEmpty() && props["application.process.binary"].toString().isEmpty())continue;
        if(props["application.name"].toString()=="Arcveil DSP" || props["application.process.binary"].toString()=="arcveil")continue;
        result.recordings.append(o);
    }
    if(media)result.players=mediaPlayers();
    return result;
}
inline int inputLevel(QJsonObject o) {
    auto channels=o["volume"].toObject();double sum=0;
    for(auto c:channels)sum+=c.toObject()["value"].toDouble()/65536.;
    return channels.isEmpty()?0:qRound(sum/channels.size()*100);
}

class MusicCard:public QFrame {
    Look *look;
    bool playing;
    QTimer glowTimer;
public:
    MusicCard(Look *style,bool active):look(style),playing(active){
        setObjectName("card");
        connect(&glowTimer,&QTimer::timeout,this,[this]{update();});
    }
protected:
    void showEvent(QShowEvent *e)override{
        QFrame::showEvent(e);
        if(playing && look->glow && look->motion)glowTimer.start(33);
    }
    void hideEvent(QHideEvent *e)override{glowTimer.stop();QFrame::hideEvent(e);}
    void paintEvent(QPaintEvent *e)override{
        QFrame::paintEvent(e);
        double wave=look->motion?.5+.5*std::sin(QDateTime::currentMSecsSinceEpoch()*.0011):.5;
        QPainter p(this);p.setRenderHint(QPainter::Antialiasing);
        QLinearGradient g(0,0,width(),height());
        g.setColorAt(0,fade(look->c[1],playing && look->glow?.09+wave*.035:.035));
        g.setColorAt(.5,fade(look->c[1],.025));
        g.setColorAt(1,fade(look->c[2],playing && look->glow?.045+wave*.025:.02));
        p.setPen(Qt::NoPen);p.setBrush(g);p.drawRoundedRect(rect(),14,14);
    }
};
