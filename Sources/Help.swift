import SwiftUI

struct Tip {
    let title: String
    let detail: String
}

extension EnvironmentValues {
    @Entry var showTip: Binding<Tip?> = .constant(nil)
}

struct Info: View {
    @AppStorage("showInfo") var enabled = true
    @Environment(\.showTip) var show
    @Environment(\.ink) var palette
    let tip: Tip
    init(_ title:String,_ detail:String) { tip = Tip(title:title,detail:detail) }
    var body: some View {
        if enabled {
            Button { show.wrappedValue = tip } label: {
                Image(systemName:"info.circle").font(.system(size:12,weight:.medium))
                    .foregroundStyle(palette[.icons].opacity(0.76)).frame(width:22,height:22).contentShape(Rectangle())
            }.buttonStyle(Bloom(color:palette.accent)).help(tip.detail).accessibilityLabel("About " + tip.title)
        }
    }
}

struct SettingSwitch: View {
    let title: String
    @Binding var value: Bool
    let detail: String
    @Environment(\.ink) var palette
    init(_ title:String,_ value:Binding<Bool>,_ detail:String) {
        self.title = title
        _value = value
        self.detail = detail
    }
    var body: some View {
        HStack(spacing:4) {
            Text(title)
            Info(title,detail)
            Toggle(isOn:$value) { EmptyView() }.toggleStyle(CompactSwitch(tint:palette.accent)).accessibilityLabel(title)
        }
    }
}

struct MenuOptions: View {
    @AppStorage("menuSymbol") var symbol = "dna"
    @AppStorage("liveIcon") var live = false
    @AppStorage("fullColorIcon") var fullColor = false
    @AppStorage("barMeter") var bars = false
    @Environment(\.ink) var palette
    @AppStorage("ecoIcon") var eco = false
    @AppStorage("meters") var meters = true
    @Environment(\.accessibilityReduceMotion) var reduced
    let names = ["Helix","Voice","Waveform","Headphones","Speakers","Sliders"]
    let icons = ["dna","waveform.and.person.filled","waveform","headphones","hifispeaker.2","slider.horizontal.3"]
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:4) {
                Text("Idle icon")
                Info("Menu bar icon","Choose how Arcveil looks when the meter is off or your linked apps are quiet.")
                Spacer(minLength:0)
                ForEach(icons.indices,id:\.self) { i in
                    if i == 0 {
                        Button { symbol = "dna" } label: {
                            Helix(color:.white,secondary:.white,signal:StrandSignal(),glow:false,moves:false)
                                .frame(width:30,height:18).padding(.vertical,5)
                                .background(palette.accent.opacity(symbol == "dna" ? 0.2:0),in:Capsule())
                                .contentShape(Rectangle())
                        }.buttonStyle(Bloom(color:palette.accent)).accessibilityLabel("Helix").help("Helix")
                    } else {
                        IconAction(glyph:icons[i],label:names[i],active:symbol == icons[i]) { symbol = icons[i] }
                    }
                }
            }
            SettingSwitch("Live audio icon",$live,"Pulse sends waves of theme color along white strands as the music changes. Helix keeps the menu icon colorful during playback. Bars shows recent levels. Turn this off to use only your idle icon.")
            if live {
                HStack(spacing:4) {
                    ForEach(["Pulse","Helix","Bars"],id:\.self) { style in
                        let selected = style == (bars ? "Bars" : fullColor ? "Helix":"Pulse")
                        Button {
                            bars = style == "Bars"
                            if !bars { fullColor = style == "Helix" }
                        } label: {
                            HStack(spacing:4) {
                                if style == "Bars" {
                                    Image(systemName:"waveform").frame(width:26)
                                } else {
                                    Helix(color:style == "Pulse" ? .white:palette.accent,
                                               secondary:style == "Pulse" ? .white:palette.second,
                                               signal:StrandSignal(),glow:false,moves:false)
                                        .frame(width:32,height:18)
                                }
                                Text(style)
                            }.font(.callout.weight(.medium)).frame(maxWidth:.infinity).padding(.vertical,5)
                                .foregroundStyle(selected ? palette.accent : palette[.text])
                                .background(palette.accent.opacity(selected ? 0.18:0),in:Capsule())
                                .contentShape(Rectangle())
                        }.buttonStyle(Bloom(color:palette.accent)).accessibilityAddTraits(selected ? .isSelected:[])
                    }
                }.padding(3).background(.black.opacity(0.18),in:Capsule())
                Label(reduced ? "Reduce Motion is on, so your icon stays still." : "Live animation uses extra power. Energy saver reduces the refresh rate.",systemImage:"leaf")
                    .font(.callout).fixedSize(horizontal:false,vertical:true)
                    .padding(10).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:10))
                SettingSwitch("Energy saver",$eco,"Limits the icon to 6 updates per second. Pulse and Helix normally run at up to 60, and Bars runs at 15. Audio quality stays the same.")
            }
            Divider()
            SettingSwitch("Reactive volume glow",$meters,"Let each app’s sound brighten its filled volume track. Turn on Glow effects and Animations in Style.")
            Divider()
            Label("Quick controls",systemImage:"cursorarrow.click.2").font(.headline)
            Text("Right-click or Control-click Arcveil in the menu bar to open Settings, pause mixing, clear a solo or switch to compact mode.").font(.callout).fixedSize(horizontal:false,vertical:true)
        }
    }
}
