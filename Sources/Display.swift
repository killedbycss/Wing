import SwiftUI

struct NoticeExtra {
    var title:String
    var run:()->Void
}
final class NoticeClock:ObservableObject {@Published var progress=1.0}
struct Countdown:View {
    @ObservedObject var clock:NoticeClock
    @Environment(\.accessibilityReduceMotion) var reduce
    var body:some View {
        Circle().trim(from:0,to:clock.progress).stroke(.white.opacity(0.75),lineWidth:1.5)
            .rotationEffect(.degrees(-90)).animation(reduce ? nil:.linear(duration:0.12),value:clock.progress)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
struct DisplayOptions:View {
    @Environment(\.dismiss) var dismiss
    @AppStorage("largeMenu") var large=false
    @AppStorage("wingLeft") var left=false
    @AppStorage("noticeCorner") var corner=0
    var body:some View {
        VStack(alignment:.leading,spacing:20){
            HStack{Text("Меню и подсказки").font(.title2.bold());Spacer();Button("Готово"){dismiss()}.keyboardShortcut(.defaultAction)}
            Toggle("Крупное меню у курсора",isOn:$large)
            Toggle("Открывать крыло слева",isOn:$left)
            Divider()
            Text("Где показывать подсказки").font(.headline)
            ZStack{
                RoundedRectangle(cornerRadius:14).fill(Color.primary.opacity(0.08))
                ForEach(0..<4){i in
                    Button {corner=i;Notice.show("Пример подсказки",detail:"Wing",symbol:"bell",action:{})} label:{
                        Capsule().fill(i==corner ? Color.primary:.secondary.opacity(0.3)).frame(width:64,height:18)
                    }.buttonStyle(.plain).position(x:i%2==0 ? 246:54,y:i<2 ? 25:130)
                    .accessibilityLabel(["Справа вверху","Слева вверху","Справа внизу","Слева внизу"][i])
                }
            }.frame(width:300,height:155).frame(maxWidth:.infinity)
        }.padding(28).frame(width:414)
    }
}
struct Calibration {
    var distances=[Double]()
    var distance=0.0
    var previous = -1.0
    mutating func sample(_ n:Double,at t:Double,finished:Bool){
        guard distances.count<3 else{return}
        if t-previous>0.23 {distance=0}
        distance+=abs(n);previous=t
        if finished {
            if distance>=5 {distances.append(distance)}
            distance=0
        }
    }
    var threshold:Double? {distances.count==3 ? min(60,max(10,(distances.sorted()[1]*0.55).rounded())):nil}
}
struct CalibrateView:View {
    @Environment(\.dismiss) var dismiss
    @State private var progress=Calibration()
    @State private var monitor:Any?
    var body:some View{
        VStack(spacing:19){
            Text("Три коротких движения").font(.title2.bold())
            Text("Проведи двумя пальцами вверх или вниз.\nПосле каждого движения подними пальцы.").multilineTextAlignment(.center)
            HStack{ForEach(0..<3){i in Circle().fill(Color.primary.opacity(i<progress.distances.count ? 1:0.14)).frame(width:18,height:18)}}
            if let t=progress.threshold {Text("Порог прокрутки · "+String(Int(t))).monospacedDigit()}
            HStack{
                Button("Отмена"){dismiss()}
                if let t=progress.threshold {
                    Button("Заново"){progress=Calibration()}
                    Button("Применить"){prefs.set(t,forKey:"sensitivity");dismiss()}.keyboardShortcut(.defaultAction)
                }
            }
        }.padding(36).onAppear{
            monitor=NSEvent.addLocalMonitorForEvents(matching:.scrollWheel){e in
                guard e.window?.isKeyWindow==true,e.momentumPhase.isEmpty else{return e}
                progress.sample(e.scrollingDeltaY,at:e.timestamp,finished:e.phase.contains(.ended) || !e.hasPreciseScrollingDeltas)
                return nil
            }
        }.onDisappear{if let monitor {NSEvent.removeMonitor(monitor)}}
    }
}
