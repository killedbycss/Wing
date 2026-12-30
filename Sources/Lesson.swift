import SwiftUI

// Practice is local to the settings window. No focused app or pasteboard is queried.
final class Lesson:ObservableObject {
    @Published var pressed=false
    @Published var first=false
    @Published var visible=false
    @Published var selection=1
    @Published var result=""
    @Published var direction=0
    @Published var finished=false
    @Published var translating=false
    func practiceMenu(){
        reset()
        translating=true
        sample="привет"
        invoke()
    }
    @Published var sample="ghbdtn"
    var stroke=Stroke()
    var taps=DoubleTap()
    var movement=0
    var choices:[String] {
        translating ? ["Закрепить","Буфер","Перевести → hello"] : ["Исправить → "+Quick.layout(sample),"Перевести","Закрепить"]
    }
    func reset(){
        translating=false;selection=1;visible=false
        result="";direction=0;finished=false;sample="ghbdtn"
        stroke=Stroke();resetKey()
    }
    func resetKey(){
        taps=DoubleTap();first=false;pressed=false
    }
    func key(_ down:Bool,time:Double,conflict:Bool,limit:Double){
        let fire=taps.feed(down,time,interrupted:conflict,limit:limit)
        pressed=down && !conflict
        first=taps.first != nil
        if fire {
            if !finished,!translating,!visible,prefs.integer(forKey:"trigger")==0,!prefs.bool(forKey:"disableQuick"),Quick.likelyMistake(sample) {
                selection=0;visible=true;receive(.accept)
            } else {invoke()}
        }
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
        switch event {
        case .turn(let n):
            selection=min(2,max(0,selection+n))
            direction=n
        case .accept,.cancel:
            visible=false
            direction=event == .cancel ? -2:2
            if event == .cancel {
                result="Отменено";finished=false
            } else if translating {
                if selection==2 {
                    sample="hello";result="Учебный перевод готов";finished=true
                } else {result="Выбери «Перевести»";visible=true}
            } else if selection==0 {
                let changed=Quick.layout(sample)
                finished=changed != sample
                sample=changed;result=finished ? "Раскладка исправлена":"Введи слово для проверки"
            } else {
                result="Попробуй верхнюю команду";finished=false;visible=true
            }
        }
        movement+=1
        let tick=movement
        DispatchQueue.main.asyncAfter(deadline:.now()+0.55){[weak self] in
            if self?.movement==tick {self?.direction=0}
        }
    }
    func handle(_ e:NSEvent)->Bool {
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
            default:return false
            }
            return true
        }
        return false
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
        return feed(x:multiplier*e.scrollingDeltaX,y:sign*multiplier*e.scrollingDeltaY,time:e.timestamp,threshold:prefs.double(forKey:"sensitivity"),begin:e.phase.contains(.began),list:list)
    }
}

struct LessonView:View {
    @ObservedObject var lesson:Lesson
    @AppStorage("trigger") var trigger=0
    @AppStorage("reverse") var reverse=true
    var done:()->Void
    var key:String {trigger==0 ? "⌘":"⌃"}
    var opener:String {trigger==3 ? "Нажми "+Shortcut.label:trigger==2 ? "Нажми «Открыть меню»":"Дважды нажми "+key}
    var explanation:String {
        if lesson.finished {
            return lesson.translating ? "В редакторе проверь перевод и нажми ↩ для замены. Tab в крыле открывает буфер." : "Слово исправлено. Теперь попробуй выбрать перевод в меню на готовом примере."
        }
        if lesson.visible {
            let target=lesson.translating ? 2:0
            if lesson.selection==target {return "Проведи двумя пальцами вправо или нажми ↩. Esc отменяет выбор."}
            return lesson.translating ? "Прокрути до «Перевести» или нажми ↓." : "Прокрути до «Исправить» или нажми ↑."
        }
        if lesson.translating {return "Открой меню ещё раз и выбери «Перевести»."}
        if trigger==0 && !prefs.bool(forKey:"disableQuick") {return "Дважды нажми и отпусти ⌘, чтобы исправить слово ниже."}
        return opener+", чтобы выбрать исправление."
    }
    func advance(){
        if !lesson.finished {lesson.invoke()}
        else if lesson.translating {done()}
        else {lesson.practiceMenu()}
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
                        .background(selected ? Color.white:Color.black,in:Capsule())

                }.buttonStyle(.plain)
            }
        }.padding(6).modifier(Shell())
    }
    var body:some View {
        HStack(spacing:0){
            VStack(alignment:.leading,spacing:0){
                HStack(spacing:7){
                    Image(systemName:"cursorarrow.rays")
                    Text("WING").tracking(2)
                    Text(lesson.translating ? " /   ШАГ 2 ИЗ 2":" /   ШАГ 1 ИЗ 2").foregroundStyle(.secondary)
                }.font(.system(size:12,weight:.medium,design:.monospaced))
                Spacer()
                Text(lesson.finished ? "Готово":lesson.translating ? "Выбери перевод":"Исправь текст").font(.system(size:30,weight:.semibold)).tracking(-0.7)
                Text(explanation).font(.system(size:17,weight:.medium)).lineSpacing(3)
                    .foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal:false,vertical:true).padding(.top,9)
                TextField("ghbdtn",text:$lesson.sample)
                    .textFieldStyle(.plain).disabled(lesson.visible || lesson.finished || lesson.translating)
                    .font(.system(size:19,weight:.medium,design:.monospaced))
                    .padding(9).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:9)).padding(.top,12)
                VStack(alignment:.leading,spacing:9){
                    if lesson.visible {menu}
                    if !lesson.visible && (!lesson.result.isEmpty || lesson.first) {
                        Label(lesson.first ? "Ещё одно нажатие":lesson.result,systemImage:lesson.first ? "circle.dotted":lesson.finished ? "checkmark.circle.fill":"arrow.counterclockwise")
                            .font(.system(size:13,weight:.medium)).foregroundStyle(.white.opacity(0.8))
                    }
                }.frame(height:150,alignment:.leading)
                Spacer()
                HStack(spacing:17){
                    Button(action:advance){
                        Label(lesson.finished ? (lesson.translating ? "Завершить":"Попробовать меню"):lesson.visible ? "Отменить":"Открыть меню",systemImage:lesson.visible ? "xmark":"arrow.right")
                            .font(.system(size:14,weight:.semibold)).foregroundStyle(.black)
                            .padding(.horizontal,18).frame(height:38).background(.white,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain)
                    if !lesson.finished || !lesson.translating {Button("Пропустить"){done()}.buttonStyle(.plain).foregroundStyle(.secondary)}
                }
            }.frame(width:305,alignment:.leading).padding(.leading,40).padding(.top,49).padding(.bottom,37)
            DeviceView(model:lesson,stage:lesson.visible ? (lesson.selection == (lesson.translating ? 2:0) ? 3:1):0,hero:true)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(width:750,height:518).background(Color(red:0.032,green:0.036,blue:0.043))
        .environment(\.colorScheme,.dark)
        .onAppear{lesson.reset()}
    }
}
