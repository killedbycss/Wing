import SwiftUI

enum Paint {
    static let names = ["День","Ночь","Новый год"]
    static let windows = ["Day","Night","Winter"].map { name -> NSImage in
        if let url=Bundle.main.url(forResource:name,withExtension:"icns"),let icon=NSImage(contentsOf:url){return icon}
        if let icon=NSImage(contentsOfFile:".build/fit/"+name+"/Wing.icns"){return icon}
        return NSImage(contentsOfFile:"Assets/"+name+".png") ?? NSImage(size:NSSize(width:48,height:48))
    }
    static func icon(_ pref:String?)->Int {
        let value=(pref ?? "").lowercased()
        return value.contains("dark") ? 1:0
    }
    static var autoIcon:Int {icon(prefs.string(forKey:"AppleIconAppearanceTheme"))}
}
struct Porthole:View {
    let theme:Int
    var body:some View {
        Image(nsImage:Paint.windows[theme]).resizable().interpolation(.high).scaledToFit().scaleEffect(1.22).clipShape(RoundedRectangle(cornerRadius:11,style:.continuous))
    }
}
struct Snow:View {
    @Environment(\.controlActiveState) var activeState
    @Environment(\.accessibilityReduceMotion) var still
    var body:some View {
        TimelineView(.animation(minimumInterval:1/24,paused:still || activeState == .inactive)){ clock in
            Canvas { ctx,size in
                let t=still ? 0:clock.date.timeIntervalSinceReferenceDate
                for i in 0..<34 {
                    let k=Double(i)
                    let x=(k*137).truncatingRemainder(dividingBy:size.width)+sin(t*0.64+k)*10
                    let y=(t*(7+k.truncatingRemainder(dividingBy:8))+k*47).truncatingRemainder(dividingBy:size.height+20)-10
                    var c=ctx;c.translateBy(x:x,y:y);c.rotate(by:.radians(k+t*0.2))
                    let symbol=Text("❄").font(.system(size:Double(8+i%6))).foregroundColor(Color.secondary.opacity(0.28))
                    c.draw(symbol,at:.zero)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true).clipped()
    }
}
struct GesturePage:View {
    @ObservedObject var lesson:Lesson
    @AppStorage("reverse") var reverse=true
    @AppStorage("disableQuick") var disableQuick=false
    @AppStorage("hotKey") var hotKey=0
    @AppStorage("trigger") var trigger=0
    @AppStorage("tapGap") var gap=0.34
    @AppStorage("externalPad") var external=false
    @AppStorage("sensitivity") var sensitivity=24.0
    @Binding var haptic:Bool
    @AppStorage("confirmLeft") var left=false
    @State private var calibrate=false
    var demo:()->Void
    var body:some View {
        HStack(spacing:0){
            VStack(alignment:.leading,spacing:10){
                Text("Вызов").font(.headline)
                Picker("",selection:$trigger){
                    Text("⌘ ⌘").tag(0);Text("⌃ ⌃").tag(1);Text("⌥⌘").tag(3);Text("Меню").tag(2)
                }.labelsHidden().pickerStyle(.segmented)
                if trigger==3 {
                    Picker("Клавиша",selection:$hotKey){
                        Text("⌥⌘W").tag(0);Text("⌥⌘J").tag(1);Text("⌥⌘K").tag(2)
                    }
                } else if trigger<2 {
                Text("Интервал · "+String(Int((gap*1000).rounded()))+" мс").foregroundStyle(.secondary)
                Slider(value:$gap,in:0.2...0.6,step:0.02)
                }
                if trigger==0 {
                    Toggle("Исправлять сразу",isOn:Binding(get:{!disableQuick},set:{disableQuick = !$0}))
                        .help("При явной ошибке ⌘⌘ исправит набранную фразу без меню")
                }
                Divider()
                Text("Порог прокрутки · "+String(Int(sensitivity)))
                Slider(value:$sensitivity,in:10...60,step:2)
                Toggle("Обратная прокрутка",isOn:$reverse)
                Toggle("Тактильный отклик",isOn:$haptic)
                HStack{
                    Button("Тренировка"){lesson.exercise=0;demo()}
                    Menu {
                        ForEach(0..<3){i in Button(["Перевод","Файлы","Встречи"][i]){lesson.exercise=i;demo()}}
                        Divider()
                        Button("Калибровка…"){calibrate=true}
                    } label:{Image(systemName:"ellipsis")}.fixedSize().accessibilityLabel("Упражнения и калибровка")
                }.sheet(isPresented:$calibrate){CalibrateView()}
            }.padding(26).frame(width:280)
            VStack(spacing:17){
                Picker("",selection:$external){Text("MacBook").tag(false);Text("Magic Trackpad").tag(true)}.labelsHidden().pickerStyle(.segmented).frame(width:240)
                DeviceView(model:lesson,stage:lesson.direction==0 ? (left ? 2:3):1,hero:false).frame(width:304,height:284)
                Picker("Подтвердить",selection:$left){
                    Text("← Влево").tag(true);Text("Вправо →").tag(false)
                }.pickerStyle(.segmented).frame(width:302).help("Противоположный свайп отменяет действие")
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(Color.primary.opacity(0.035))
        }
    }
}
