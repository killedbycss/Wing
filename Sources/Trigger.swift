import SwiftUI

struct DoubleTap {
    var start:Double?,first:Double?,blocked=false
    mutating func feed(_ down:Bool,_ time:Double,interrupted:Bool,limit:Double)->Bool {
        if interrupted {self=DoubleTap(blocked:down);return false}
        if blocked {blocked=down;return false}
        if down {if start==nil {start=time};return false}
        guard let began=start else{return false}
        start=nil
        guard time-began<0.32 else{first=nil;return false}
        if let t=first,began-t<=limit {first=nil;return true}
        first=time;return false
    }
}
extension Wing {
    func listen(){
        localEvents=NSEvent.addLocalMonitorForEvents(matching:[.flagsChanged,.keyDown,.scrollWheel,.leftMouseDown,.rightMouseDown]){[weak self] e in
            guard let self, self.win?.isKeyWindow==true,e.window==nil || e.window===self.win else{return e}
            if self.studying {
                if e.type == .keyDown && e.keyCode==53 && !self.memory.lesson.visible && self.memory.lesson.practicing {
                    NotificationCenter.default.post(name:Notification.Name("WingExitTraining"),object:nil)
                    return nil
                }
                return self.memory.lesson.practicing && self.memory.lesson.handle(e) ? nil:e
            }
            if prefs.integer(forKey:"activeTab")==0 && e.type == .keyDown && !e.isARepeat {
                self.memory.lesson.light(e.keyCode)
            }
            if prefs.integer(forKey:"activeTab")==0 && e.type == .scrollWheel {
                let l=self.memory.lesson
                if let cmd=l.stroke.read(e) {l.indicate(cmd)}
            }
            return e
        }
        var tap=DoubleTap(),mode = -1
        func count()->UInt32 {
            [.keyDown,.leftMouseDown,.rightMouseDown,.scrollWheel].reduce(UInt32(0)){$0 &+ CGEventSource.counterForEventType(.combinedSessionState,eventType:$1)}
        }
        var previous=count()
        let timer=Timer(timeInterval:0.016,repeats:true){[weak self] _ in
            guard let self else{return}
            if self.fnActive {
                if self.memory.lesson.pressed {self.memory.lesson.resetKey()}
                self.silenceLanguageUntil=ProcessInfo.processInfo.systemUptime+0.8
                tap=DoubleTap(blocked:true);previous=count();return
            }
            let choice=prefs.integer(forKey:"trigger")
            guard choice<2 else{mode=choice;return}
            let mask:CGEventFlags=choice==0 ? .maskCommand:.maskControl
            let flags=CGEventSource.flagsState(.combinedSessionState).intersection([.maskCommand,.maskControl,.maskShift,.maskAlternate,.maskSecondaryFn])
            let n=count()
            if self.studying {tap=DoubleTap();previous=n;mode=choice;return}
            if self.win?.isKeyWindow==true && self.memory.lesson.pressed != flags.contains(mask) {
                self.memory.lesson.pressed=flags.contains(mask)
            }
            let conflict=mode != choice || previous != n || !flags.subtracting(mask).isEmpty
            mode=choice;previous=n
            if tap.feed(flags.contains(mask),ProcessInfo.processInfo.systemUptime,interrupted:conflict,limit:prefs.double(forKey:"tapGap")){
                if let w=self.panel?.contentView as? Wheel,self.panel?.isVisible==true {w.event(.cancel)}
                else {self.invoke(quick:choice==0)}
            }
        }
        RunLoop.main.add(timer,forMode:.common)
    }
}

enum Actions {
    static let groups=["Текст","Ссылки","Без текста"]
    static let keys=[["character.bubble","keyboard","pin"],["app","safari","link","pin","qrcode"],["history","eyedropper","folder"]]
    static let names=[["Перевести","Исправить раскладку","Закрепить"],["В приложении","В браузере","Убрать UTM","Закрепить","QR-код"],["Буфер Wing","Пипетка","Загрузки"]]
    static func order(_ group:Int,_ value:String)->[String]{
        let allowed=keys[group]
        var values=value.split(separator:",").map(String.init)
        if group==2 {
            // Keep the user's order when loading a pre-15 profile.
            values.removeAll { $0=="key" || $0=="!key" }
            if !values.contains(where:allowed.contains) {return ["history","!eyedropper","!folder"]}
            if !values.contains(where:{$0.hasSuffix("history")}) {values.append("!history")}
        }
        if values.allSatisfy({ allowed.contains($0) || ($0.hasPrefix("!") && allowed.contains(String($0.dropFirst()))) }), Set(values.map{$0.replacingOccurrences(of:"!",with:"")})==Set(allowed),values.count==allowed.count,values.contains(where:{allowed.contains($0)}) {return values}
        return allowed.map{$0=="qrcode" && !prefs.bool(forKey:"qr") ? "!qrcode":$0}
    }
}
struct ActionPage:View {
    @State var group=0
    @AppStorage("actions0") var a=""
    @AppStorage("actions1") var b=""
    @AppStorage("actions2") var c=""
    var body:some View {
        let list=Actions.order(group,[a,b,c][group])
        VStack(alignment:.leading,spacing:16){
            Picker("",selection:$group){ForEach(0..<3,id:\.self){Text(Actions.groups[$0]).tag($0)}}.labelsHidden().pickerStyle(.segmented)
            Text("В крыле появятся до трёх команд. Первая доступная будет выбрана.").foregroundStyle(.secondary)
            VStack(spacing:0){
            ForEach(list.indices,id:\.self){i in
                let id=list[i].replacingOccurrences(of:"!",with:"")
                let enabled=list[i]==id
                HStack(spacing:12) {
                    let symbol=id=="app" ? "arrow.up.forward.app":id=="history" ? "doc.on.clipboard":id
                    Image(systemName:symbol).frame(width:18).foregroundStyle(.secondary)
                    Toggle(Actions.names[group][Actions.keys[group].firstIndex(of:id) ?? 0],isOn:Binding(get:{enabled},set:{on in
                        var copy=list;copy[i]=on ? id:"!"+id;save(copy)
                    })).disabled(enabled && list.filter{!$0.hasPrefix("!")}.count==1)
                    Spacer()
                    Button{var v=list;v.swapAt(i,i-1);save(v)}label:{Image(systemName:"chevron.up")}.disabled(i==0).help("Поднять")
                    Button{var v=list;v.swapAt(i,i+1);save(v)}label:{Image(systemName:"chevron.down")}.disabled(i==list.count-1).help("Опустить")
                }.padding(.horizontal,14).frame(height:43)
                if i != list.count-1 {Divider().padding(.leading,43)}
            }
            }.background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:14))
            HStack{Spacer();Button("Сбросить порядок и выбор"){save([])}}
            Spacer(minLength:0)
        }.frame(width:510)
    }
    func save(_ v:[String]){
        let s=v.joined(separator:",")
        if group==0 {a=s}else if group==1 {b=s}else{c=s}
    }
}
