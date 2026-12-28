import SwiftUI

struct MonkeyPalette:Decodable,Identifiable {
    let name:String,bg:String,main:String,caret:String,sub:String,subAlt:String,text:String,error:String
    var id:String { name }
    var colors:[Part:String] {
        [.base:bg,.glass:bg,.text:text,.icons:text,.accent:main,.second:caret,
         .strandA:caret,.strandB:main,.glow:main,.idle:sub,.slider:main,.meter:main,
         .direct:main,.arena:main,.studio:caret,.cinema:error]
    }
    var code:String { Part.allCases.compactMap { key in colors[key].map { key.rawValue+"="+$0 } }.joined(separator:",") }
    static let all:[MonkeyPalette] = {
        let local=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("Themes/monkeytype.json")
        let path=Bundle.main.url(forResource:"monkeytype",withExtension:"json") ?? local
        guard let data=try? Data(contentsOf:path),let result=try? JSONDecoder().decode([MonkeyPalette].self,from:data) else { return [] }
        return result
    }()
}
struct ThemeEntry:Identifiable {
    let id:String,name:String
    let builtin:Palette?
    let imported:MonkeyPalette?
    var ink:Ink { builtin.map{Ink($0)} ?? Ink(.ember,imported?.code ?? "") }
    static let all:[ThemeEntry] = {
        let entries = Palette.allCases.map { ThemeEntry(id:"native:"+$0.rawValue,name:$0.rawValue,builtin:$0,imported:nil) }
        + MonkeyPalette.all.map { ThemeEntry(id:$0.name,name:$0.name.replacingOccurrences(of:"_",with:" "),builtin:nil,imported:$0) }
        var names=Set<String>(),colors=Set<String>()
        return entries.filter { item in
            let name=item.name.lowercased().replacingOccurrences(of:"_",with:" ")
            let signature=Part.allCases.map{String(item.ink.rgb($0))}.joined(separator:",")
            guard !names.contains(name),!colors.contains(signature) else{return false}
            names.insert(name);colors.insert(signature);return true
        }
    }()
}
struct ThemeLibrary:View {
    @Binding var preset:Palette
    @Binding var code:String
    @Binding var custom:Bool
    @AppStorage("monkeyTheme") var chosen = ""
    @State var open = false
    @State private var category=0
    @State private var query = ""
    @Environment(\.ink) var palette
    @Environment(\.arcMotion) var animate
    @Environment(\.accessibilityReduceMotion) var reduced
    var matches:[ThemeEntry] {
        ThemeEntry.all.filter { (category==0 || $0.ink.isLight == (category==2)) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }
    }
    var selectedName:String {
        custom ? (chosen.isEmpty ? "Custom":chosen.replacingOccurrences(of:"_",with:" ")):preset.rawValue
    }
    func selected(_ item:ThemeEntry)->Bool {
        if let native=item.builtin { return !custom && preset == native }
        return custom && chosen == item.id
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            Button {
                withAnimation(animate && !reduced ? .easeOut(duration:0.18):nil) { open.toggle() }
            } label: {
                HStack(spacing:7) {
                    HStack(spacing:-3) {
                        ForEach([palette.accent,palette.second,palette[.cinema]],id:\.self) { color in
                            Circle().fill(color).frame(width:9,height:9)
                        }
                    }
                    Text("Theme library")
                    Spacer()
                    Text(selectedName).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                    Image(systemName:open ? "chevron.up":"chevron.down").font(.caption)
                }.font(.callout.weight(.medium)).padding(9).contentShape(Rectangle())
            }.buttonStyle(Bloom(color:palette.accent)).accessibilityLabel("Theme library, "+selectedName)
            if open {
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search \(ThemeEntry.all.count) themes",text:$query).textFieldStyle(.plain).accessibilityLabel("Search themes")
                    if !query.isEmpty { Button { query="" } label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain) }
                }.padding(9).background(palette[.text].opacity(0.055),in:Capsule())
                Picker("Theme brightness",selection:$category){Text("All").tag(0);Text("Dark").tag(1);Text("Light").tag(2)}.pickerStyle(.segmented)
                Text("\(matches.count) themes").font(.caption2).foregroundStyle(.secondary)
                ScrollView {
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:5) {
                        ForEach(matches) { item in
                            let ink=item.ink
                            Button {
                                if let native=item.builtin {
                                    preset=native;custom=false;chosen=""
                                }else if let theme=item.imported {
                                    preset = .ember;code=theme.code;custom=true;chosen=theme.name
                                }

                            } label: {
                                HStack(spacing:5) {
                                    Circle().fill(ink.accent).frame(width:8,height:8)
                                    Text(item.name).font(.system(size:10,weight:.medium)).lineLimit(1)
                                    Spacer(minLength:0)
                                    if selected(item) { Image(systemName:"checkmark").font(.system(size:9,weight:.bold)) }
                                }.foregroundStyle(ink[.text]).padding(9).frame(maxWidth:.infinity)
                                .background(ink.base,in:RoundedRectangle(cornerRadius:8))
                                .contentShape(Rectangle())
                            }.buttonStyle(Bloom(color:ink.accent))
                        }
                    }
                    if matches.isEmpty { Text("No matching themes").font(.caption).foregroundStyle(.secondary).padding(10) }
                }.frame(height:190).scrollIndicators(.visible)
            }
        }
    }
}
