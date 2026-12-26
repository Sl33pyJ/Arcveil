#include "../tunings.h"
#include "../ui.h"
#include <cassert>
#include <cstdio>
int main(int argc,char **argv){
 QCoreApplication app(argc,argv);assert(uniqueImportedThemes().size()==184);int light=0;for(auto v:uniqueImportedThemes())if(lightTheme(QColor(v.toObject()["bg"].toString())))light++;assert(light==63);
 QFile fixture("../Tests/Fixtures/tuning-library.json");assert(fixture.open(QIODevice::ReadOnly));QJsonArray portable;assert(decodeTunings(fixture.readAll(),portable));assert(portable[0].toObject()["name"]=="Portable room");
 Mix m;QJsonArray v;for(float x:m.profile())v.append(x);
 QJsonObject p{{"name","Quiet room"},{"mode",3},{"values",v}};QJsonArray result;
 auto data=encodeTunings(QJsonArray{p});assert(decodeTunings(data,result) && result.size()==1);
 assert(!decodeTunings(encodeTunings(QJsonArray{p,p}),result));
 p["name"]="bad\nname";assert(!validTuning(p));p["name"]="Quiet room";
 v[23]=100;p["values"]=v;assert(!validTuning(p));
 assert(!decodeTunings("{\"schema\":2,\"presets\":[]}",result));
 assert(!decodeTunings("{\"schema\":1,\"presets\":[],\"volume\":1}",result));
 assert(!decodeTunings(QByteArray(131073,' '),result));
 puts("PASS portable tuning validation and invalid import rejection");
}
