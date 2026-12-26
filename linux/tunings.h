#pragma once
#include <QtCore>
#include "dsp.h"

inline bool validTuning(const QJsonObject &p){
    if(p.keys()!=QStringList({"mode","name","values"}))return false;
    auto name=p["name"].toString();auto mode=p["mode"].toDouble(-1);auto values=p["values"].toArray();
    if(name.isEmpty() || name.size()>48 || name!=name.trimmed() || (mode!=2 && mode!=3) || values.size()!=29)return false;
    for(auto c:name)if(c.category()==QChar::Other_Control)return false;
    static const float low[29]={.5,.3,0,0,0,0,0,0,-12,20,-18,2000,20,60,110,-30,-30,-30,-6,-6,0,0,0,0,100,100,.15,0,0};
    static const float high[29]={1.5,1.5,2,2,2,2,3000,1.5,6,400,6,12000,70,120,170,30,45,45,6,6,0,0,1,2,12000,12000,1.2,20,1};
    for(int i=0;i<29;i++){double n=values[i].toDouble(qQNaN());float f=n;if(!std::isfinite(n) || !std::isfinite(f) || f<low[i] || f>high[i])return false;}
    return true;
}
inline bool decodeTunings(const QByteArray &data,QJsonArray &out){
    if(data.size()>131072)return false;
    QJsonParseError error;auto doc=QJsonDocument::fromJson(data,&error);auto root=doc.object();
    if(error.error!=QJsonParseError::NoError || root.keys()!=QStringList({"presets","schema"}) || root["schema"].toDouble()!=1 || !root["presets"].isArray())return false;
    auto list=root["presets"].toArray();if(list.size()>64)return false;QSet<QString> names;
    for(auto item:list){if(!item.isObject() || !validTuning(item.toObject()))return false;auto name=item.toObject()["name"].toString().toLower();if(names.contains(name))return false;names.insert(name);}
    out=list;return true;
}
inline QByteArray encodeTunings(const QJsonArray &items){return QJsonDocument(QJsonObject{{"schema",1},{"presets",items}}).toJson(QJsonDocument::Compact);}
