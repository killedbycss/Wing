import SwiftUI

// Practice is local to the settings window. No focused app or pasteboard is queried.
final class Lesson:ObservableObject {
    @Published var practicing=false
    @Published var lights:[UInt16:Double]=[:]
    @Published var pressed=false {
        didSet {if pressed != oldValue {changed=Date.timeIntervalSinceReferenceDate}}
    }
    var changed=0.0
    @Published var first=false
    @Published var visible=false
    @Published var selection=1
    @Published var result=""
    @Published var direction=0
    @Published var finished=false
    @Published var exercise=0
    var actionName:String {["Перевести","Файлы","Напомнить"][exercise]}
    var choices:[String] {["Закрепить","Буфер",["Перевести → hello","Файлы → 2 объекта","Напомнить → 10:00"][exercise]]}
    var sample:String {finished ? ["hello","2 файла выбраны","Показ в 10:00"][exercise]:["привет","Макет.png + 1","Встреча команды"][exercise]}
    var stroke=Stroke()
    var taps=DoubleTap()
    var movement=0
    func reset(){
        lights.removeAll()
        movement+=1
        selection=1;visible=false
        result="";direction=0;finished=false
        stroke=Stroke();resetKey()
    }
    func resetKey(){
        taps=DoubleTap();first=false;pressed=false
    }
    func key(_ down:Bool,time:Double,conflict:Bool,limit:Double){
        let fire=taps.feed(down,time,interrupted:conflict,limit:limit)
        pressed=down && !conflict
        first=taps.first != nil
        if fire {invoke()}
        else if first && !down {
            DispatchQueue.main.asyncAfter(deadline:.now()+limit){[weak self] in
                if self?.taps.first==time && self?.pressed==false {self?.resetKey()}
            }
        }
    }
    func invoke(){
        guard !finished else{return}
        if visible {receive(.cancel);return}
        selection=1;stroke=Stroke();visible=true;direction=0
        finished=false;result=""
    }
    func receive(_ event:Dial.Event){
        guard visible else{return}
        result=""
        switch event {
        case .turn(let n):
            let next=min(2,max(0,selection+n))
            guard next != selection else{return}
            selection=next;Spoken.say(choices[next]+", "+String(next+1)+" из 3")
        case .cancel:
            visible=false
            result="Отменено. Вызови Wing ещё раз."
        case .accept:
            guard selection==2 else {
                result="Сначала выбери «"+actionName+"»."
                return
            }
            visible=false;finished=true;result="Упражнение пройдено"
        }
        if !result.isEmpty {Spoken.say(result)}
        if practicing && prefs.bool(forKey:"haptic"){
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment,performanceTime:.now)
        }
        indicate(event)
    }
    func indicate(_ event:Dial.Event) {
        switch event {
        case .turn(let n):direction=n
        case .accept:direction=prefs.bool(forKey:"confirmLeft") ? -2:2
        case .cancel:direction=prefs.bool(forKey:"confirmLeft") ? 2:-2
        }
        movement+=1
        let tick=movement
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4){[weak self] in
            if self?.movement==tick {self?.direction=0}
        }
    }
    func handle(_ e:NSEvent)->Bool {
        if finished {return false}
        if e.type == .flagsChanged && e.keyCode==63 {resetKey();return false}
        if e.type == .keyDown && !e.isARepeat {light(e.keyCode)}
        if e.type == .flagsChanged && !e.modifierFlags.intersection([.shift,.option,.control,.command]).isEmpty { light(e.keyCode) }
        let choice=prefs.integer(forKey:"trigger")
        if e.type == .flagsChanged && choice<2 {
            let mask:NSEvent.ModifierFlags=choice==0 ? .command:.control
            let flags=e.modifierFlags.intersection([.command,.control,.option,.shift,.function])
            key(flags.contains(mask),time:e.timestamp,conflict:!flags.subtracting(mask).isEmpty,limit:prefs.double(forKey:"tapGap"))
            return false
        }
        if e.type == .keyDown || e.type == .leftMouseDown || e.type == .rightMouseDown {resetKey()}
        if e.type == .scrollWheel && visible {
            if let cmd=stroke.read(e){receive(cmd)}
            return true
        }
        if e.type == .keyDown && visible && e.modifierFlags.intersection([.command,.control,.option]).isEmpty {
            switch e.keyCode {
            case 125:receive(.turn(1))
            case 126:receive(.turn(-1))
            case 123,53:receive(.cancel)
            case 124,36,76:receive(.accept)
            default:return KeyPreview.codes.contains(e.keyCode)
            }
            return true
        }
        return e.type == .keyDown && e.modifierFlags.intersection([.command,.option,.control]).isEmpty && KeyPreview.codes.contains(e.keyCode)
    }
}
extension Stroke {
    mutating func read(_ e:NSEvent,list:Bool=false)->Dial.Event? {
        guard e.momentumPhase.isEmpty else{return nil}
        let sign:Double=prefs.bool(forKey:"reverse") ? 1:-1
        let multiplier:Double=e.isDirectionInvertedFromDevice ? 1:-1
        if !e.hasPreciseScrollingDeltas {
            return feed(x:0,y:-e.scrollingDeltaY,time:e.timestamp,threshold:1,discrete:true,list:list)
        }
        return feed(x:(prefs.bool(forKey:"confirmLeft") ? -1.0:1.0)*multiplier*e.scrollingDeltaX,y:sign*multiplier*e.scrollingDeltaY,time:e.timestamp,threshold:prefs.double(forKey:"sensitivity"),begin:e.phase.contains(.began),list:list)
    }
}

struct LessonView:View {
    @ObservedObject var lesson:Lesson
    @AppStorage("trigger") var trigger=0
    @Environment(\.accessibilityReduceMotion) var still
    @Environment(\.controlActiveState) var activeState
    var done:()->Void
    @AppStorage("confirmLeft") var left=false
    var key:String {trigger==0 ? "⌘":"⌃"}
    var opener:String {
        if trigger==3 {return "Нажми "+Shortcut.label}
        if trigger==2 {return "Нажми кнопку внизу"}
        return "Дважды нажми "+key
    }
    var next:(()->Void)?=nil
    var explanation:String {
        if lesson.finished {return ["Перед заменой проверь перевод. Esc отменяет действие.","В буфере открой группу и выбери нужный файл.","Добавь свою ссылку на вкладке «Расписание»."][lesson.exercise]}
        if !lesson.visible {return opener+", чтобы открыть учебное меню."}
        if lesson.selection==2 {return "Проведи двумя пальцами "+(left ? "влево":"вправо")+" или нажми ↩."}
        if !lesson.result.isEmpty {return lesson.result+" Нажми ↓."}
        return "Прокрути двумя пальцами до «"+lesson.actionName+"» или нажми ↓."
    }
    func advance(){
        if lesson.finished {(next ?? done)()} else {lesson.invoke()}
    }
    var menu:some View {
        VStack(alignment:.leading,spacing:2){
            ForEach(0..<3,id:\.self){i in
                let selected=lesson.selection==i
                Button{
                    lesson.selection=i
                    lesson.receive(.accept)
                } label:{
                    Text(lesson.choices[i]).font(.system(size:14,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(selected ? .black:.white)
                         .padding(.horizontal,14).frame(width:240,height:36,alignment:.leading)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .background(alignment:.topLeading) {
            Capsule().fill(.white).frame(width:240,height:36)
                .offset(y:CGFloat(lesson.selection)*38)
                .animation(still || activeState == .inactive ? nil:.easeOut(duration:0.11),value:lesson.selection)
        }
        .padding(6).modifier(Shell())
    }
    var body:some View {
        HStack(spacing:0){
            VStack(alignment:.leading,spacing:0){
                HStack(spacing:7){
                    Image(systemName:"cursorarrow.rays")
                    Text("WING").tracking(2)
                    Text(" /   ТРЕНИРОВКА").foregroundStyle(.secondary)
                }.font(.system(size:12,weight:.medium,design:.monospaced))
                Spacer()
                Text(lesson.finished ? "Получилось":!lesson.visible ? "1. Вызови Wing":lesson.selection==2 ? "3. Подтверди выбор":"2. Выбери команду").font(.system(size:30,weight:.semibold)).tracking(-0.7)
                Text(explanation).font(.system(size:17,weight:.medium)).lineSpacing(3)
                    .foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal:false,vertical:true).padding(.top,9)
                HStack {
                    Text(lesson.sample).foregroundStyle(.white.opacity(lesson.finished ? 1:0.45)).accessibilityLabel("Учебный текст "+lesson.sample)
                    Spacer()
                    if lesson.finished {Image(systemName:"checkmark.circle.fill").foregroundStyle(Color(red:0.61,green:0.86,blue:1))}
                }
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .font(.system(size:19,weight:.medium,design:.monospaced))
                    .padding(9).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:9)).padding(.top,12)
                VStack(alignment:.leading,spacing:9){
                    if lesson.visible {menu}
                    if !lesson.visible && (!lesson.result.isEmpty || lesson.first) {
                        Label(lesson.first ? "Ещё одно нажатие":lesson.result,systemImage:lesson.first ? "circle.dotted":lesson.finished ? "checkmark.circle.fill":"arrow.counterclockwise")
                            .font(.system(size:13,weight:.medium)).foregroundStyle(.white.opacity(0.8))
                    }
                }.frame(height:150,alignment:lesson.visible ? .center:.topLeading)
                Spacer()
                HStack(spacing:17){
                    Button(action:advance){
                        Label(lesson.finished ? (next == nil ? "Готово":"Дальше"):lesson.visible ? "Отменить":"Открыть меню",systemImage:lesson.visible ? "xmark":"arrow.right")
                            .font(.system(size:14,weight:.semibold)).foregroundStyle(.black)
                            .padding(.horizontal,18).frame(height:38).background(.white,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain)
                    if !lesson.finished {Button(next == nil ? "Выйти":"Пропустить"){(next ?? done)()}.buttonStyle(.plain).foregroundStyle(.secondary)}

                }
            }.frame(width:305,alignment:.leading).padding(.leading,40).padding(.top,49).padding(.bottom,37)
            DeviceView(model:lesson,stage:lesson.finished ? 4:lesson.visible ? (lesson.selection==2 ? (left ? 2:3):1):0,hero:true)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(width:750,height:518).background(Color(red:0.032,green:0.036,blue:0.043))
        .environment(\.colorScheme,.dark)
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("WingExitTraining"))){_ in (next ?? done)()}
        .onAppear{lesson.reset();lesson.practicing=true}
        .onDisappear{lesson.practicing=false;lesson.reset()}
    }
}
