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
struct ThemeLibrary:View {
    @Binding var preset:Palette
    @Binding var code:String
    @Binding var custom:Bool
    @AppStorage("monkeyTheme") var chosen = ""
    @State private var open = false
    @State private var query = ""
    @State private var lightOnly = false
    @Environment(\.ink) var palette
    var matches:[MonkeyPalette] {
        MonkeyPalette.all.filter { (query.isEmpty || $0.name.replacingOccurrences(of:"_",with:" ").localizedCaseInsensitiveContains(query)) && (!lightOnly || isLight($0.bg)) }
    }
    func isLight(_ hex:String)->Bool {
        guard let n=Ink.parse(hex) else { return false }
        return Double(n>>16)*0.2126+Double((n>>8)&255)*0.7152+Double(n&255)*0.0722>140
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            Button {
                withAnimation(.easeOut(duration:0.18)) { open.toggle() }
            } label: {
                HStack {
                    Image(systemName:"paintpalette")
                    Text("Theme library")
                    Spacer()
                    Text(custom && !chosen.isEmpty ? chosen.replacingOccurrences(of:"_",with:" "):String(MonkeyPalette.all.count)).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                    Image(systemName:open ? "chevron.up":"chevron.down").font(.caption)
                }.font(.callout.weight(.medium)).padding(9).contentShape(Rectangle())
            }.buttonStyle(Bloom(color:palette.accent))
            if open {
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search themes",text:$query).textFieldStyle(.plain)
                    if !query.isEmpty { Button { query="" } label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain) }
                }.padding(9).background(palette[.text].opacity(0.055),in:Capsule())
                ScrollView {
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:5) {
                        ForEach(matches) { theme in
                            let ink=Ink(.ember,theme.code)
                            Button {
                                preset = .ember;code=theme.code;custom=true;chosen=theme.name
                            } label: {
                                HStack(spacing:5) {
                                    Circle().fill(ink.accent).frame(width:8,height:8)
                                    Text(theme.name.replacingOccurrences(of:"_",with:" ")).font(.system(size:10,weight:.medium)).lineLimit(1)
                                    Spacer(minLength:0)
                                    if custom && chosen == theme.name { Image(systemName:"checkmark").font(.system(size:9,weight:.bold)) }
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
