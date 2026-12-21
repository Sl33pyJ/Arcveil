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
    let tip: Tip
    init(_ title:String,_ detail:String) { tip = Tip(title:title,detail:detail) }
    var body: some View {
        if enabled {
            Button { show.wrappedValue = tip } label: {
                Image(systemName:"info.circle").font(.system(size:12,weight:.medium))
                    .foregroundStyle(.white.opacity(0.7)).frame(width:18,height:18).contentShape(Rectangle())
            }.buttonStyle(.plain).help(tip.detail).accessibilityLabel("About " + tip.title)
        }
    }
}

struct SettingSwitch: View {
    let title: String
    @Binding var value: Bool
    let detail: String
    @AppStorage("palette") var palette = Palette.arc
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
    @AppStorage("menuSymbol") var symbol = "waveform.and.person.filled"
    @AppStorage("liveIcon") var live = false
    @AppStorage("ecoIcon") var eco = false
    @AppStorage("meters") var meters = true
    @AppStorage("supportButton") var support = true
    @Environment(\.accessibilityReduceMotion) var reduced
    let names = ["Voice","Waveform","Headphones","Speakers","Sliders"]
    let icons = ["waveform.and.person.filled","waveform","headphones","hifispeaker.2","slider.horizontal.3"]
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:4) {
                Text("Menu bar icon")
                Info("Menu bar icon","Choose how Arcveil looks when the meter is off or your linked apps are quiet.")
                Spacer(minLength:0)
                ForEach(icons.indices,id:\.self) { i in
                    IconAction(glyph:icons[i],label:names[i],active:symbol == icons[i]) { symbol = icons[i] }
                }
            }
            SettingSwitch("Live audio icon",$live,"The five bars show recent volume from linked apps. Louder audio makes taller bars. Your usual icon returns in silence.")
            if live {
                Label(reduced ? "Reduce Motion is on, so your icon stays still." : "Moving bars use a little more CPU and battery while apps are linked. Choose Energy saver for fewer updates.",systemImage:"leaf")
                    .font(.callout).fixedSize(horizontal:false,vertical:true)
                    .padding(10).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:10))
                SettingSwitch("Energy saver",$eco,"Updates the menu bar up to 6 times a second instead of 15. Audio quality stays the same.")
            }
            Divider()
            SettingSwitch("Source level meters",$meters,"Show a thin volume indicator underneath each linked app in the mixer.")
            SettingSwitch("Coffee shortcut",$support,"Show the cup in the header. It opens the creator’s Ko-fi page in your browser.")
            Divider()
            Label("Quick controls",systemImage:"cursorarrow.click.2").font(.headline)
            Text("Right-click or Control-click Arcveil in the menu bar to open Settings, pause mixing, clear a solo or switch to compact mode.").font(.callout).fixedSize(horizontal:false,vertical:true)
        }
    }
}
