import SwiftUI
import Translation

extension Focus {
    var permitsReplacement:Bool {
        guard canWrite,!secure else{return false}
        if local != nil {return true}
        guard let element else{return false}
        var writable=DarwinBoolean(false)
        let status=AXUIElementIsAttributeSettable(element,kAXSelectedTextAttribute as CFString,&writable)
        return (status == .success && writable.boolValue) || plainFieldWritable
    }
    var plainFieldWritable:Bool {
        guard canWrite,let element else{return false}
        var role:CFTypeRef?
        var flag=DarwinBoolean(false)
        return AXUIElementCopyAttributeValue(element,kAXRoleAttribute as CFString,&role) == .success &&
            role as? String == kAXTextFieldRole &&
            AXUIElementIsAttributeSettable(element,kAXValueAttribute as CFString,&flag) == .success && flag.boolValue
    }
    var statusLabel:String {
        if secure {return "Защищённое поле"}
        if !canWrite {return element==nil ? "Только копирование":"Чтение"}
        return permitsReplacement ? "Замена доступна":"Чтение"
    }
    func sameField(_ other:Focus)->Bool{
        guard canWrite,other.canWrite else{return false}
        if let local {return local===other.local}
        if let a=element,let b=other.element {return CFEqual(a,b)}
        return false
    }
    func snapshot()->Focus? {
        guard canWrite else{return nil}
        if let local {
            guard local.window?.isVisible==true,local.window?.firstResponder===local else{return nil}
            let sel=local.selectedRange()
            var f=Focus.fromValue(local.string,CFRange(location:sel.location,length:sel.length),whole:true)
            f.local=local
            return f.whole ? f:nil
        }
        let f=Focus.read(beforeCaret:true,whole:true)
        return f.whole && sameField(f) ? f:nil
    }
    func offerUndo(before:Focus?,span:CFRange,value:String){
        guard !prefs.bool(forKey:"silentUndo"),let before,let original=before.clip?.text,span.length>0,
              span.location>=0,span.location+span.length<=original.utf16.count else{return}
        let r=NSRange(location:span.location,length:span.length)
        let previous=(original as NSString).substring(with:r)
        let expected=(original as NSString).replacingCharacters(in:r,with:value)
        guard expected != original else{return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16){
            guard !WingPrivacy.blocked(4),let after=before.snapshot(),let text=after.clip?.text,text.utf16.elementsEqual(expected.utf16),
                  !WingPrivacy.blocked(2),Notice.active?.kind != .meeting else{return}
            let generation=CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
            Notice.show("Вернуть",detail:"Текст заменён",symbol:"arrow.uturn.backward",kind:.hint){
                guard !WingPrivacy.blocked(4),CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)==generation,
                      let now=after.snapshot(),now.sameContext(after),now.clip?.text.utf16.elementsEqual(expected.utf16)==true else{
                    Quick.feedback("Поле изменилось");return
                }
                let location=CFRange(location:r.location,length:value.utf16.count)
                if !now.write(previous,to:location,undo:false) && original.utf16.count==expected.utf16.count {
                    _=now.directCorrection(original)
                }
            }
        }
    }
    func review(_ source:String,memory:Memory){
        let value=correction(source)
        if !canWrite || !inferred || automaticCorrection != nil {correct(source,memory,prepared:value);return}
        Flyout.show(FieldPreview(field:self,value:value,correctionMemory:memory),height:390,at:anchor)
    }
}

struct TranslationReview:View {
    let source:String
    let memory:Memory
    let focus:Focus
    let full:Focus?
    @State var scope=0
    @State var reverse=false
    @State var output=""
    @State var check=""
    @State var attempt=0
    @State var failure=""
    @State var comparing=false
    @State var marks=false
    @State var returning=false
    init(source:String,memory:Memory,focus:Focus){
        self.source=source;self.memory=memory;self.focus=focus
        let candidate=focus.snapshot()
        if let candidate,candidate.target.location==focus.target.location,candidate.target.length==focus.target.length,
           let whole=candidate.clip?.text,focus.range.location+focus.range.length<=whole.utf16.count,
           (whole as NSString).substring(with:NSRange(location:focus.range.location,length:focus.range.length))==source {
            full=candidate
        } else {full=nil}
    }
    var base:String {full?.clip?.text ?? source}
    var span:NSRange {
        let pos=full.map{$0.target.location-($0.target.length==0 ? 1:0)} ?? 0
        return TextTools.span(base,scope,at:pos)
    }
    var input:String {scope==0 ? source:(base as NSString).substring(with:span)}
    var writable:Bool {focus.permitsReplacement && (scope==0 || full != nil)}
    var english:Bool {input.range(of:"[А-Яа-яЁё]",options:.regularExpression) != nil ? !reverse:reverse}
    var forward:Bool {returning ? !english:english}
    func restart(){
        output="";failure="";check="";returning=false;attempt+=1
    }
    func apply(){
        guard !output.isEmpty else{return}
        if !writable {memory.copy(output);Flyout.active?.dismiss();return}
        let field=scope==0 ? focus:full ?? focus
        let target=scope==0 ? focus.range:CFRange(location:span.location,length:span.length)
        if field.write(output,to:target) {Flyout.active?.dismiss()}
        else {failure="Замена недоступна. Скопируй перевод или выбери текст заново."}
    }
    @ViewBuilder var engine:some View {
        if #available(macOS 15.0,*) {
            Color.clear.frame(width:1,height:1).translationTask(source:Locale.Language(identifier:forward ? "ru":"en"),target:Locale.Language(identifier:forward ? "en":"ru")){session in
                let id=attempt
                let back=returning
                let pieces=Glossary.current.split(back ? output:input,back:back)
                do {
                    var result=""
                    for part in pieces {
                        try Task.checkCancellation()
                        if part.fixed {result+=part.text;continue}
                        let trimmed=part.text.trimmingCharacters(in:.whitespacesAndNewlines)
                        if let range=part.text.range(of:trimmed) {
                            let translated=try await session.translate(trimmed)
                            result+=part.text.replacingCharacters(in:range,with:translated.targetText)
                        } else {result+=part.text}
                    }
                    guard !Task.isCancelled,id==attempt else{return}
                    if back {check=result} else {output=result}
                    if result.isEmpty {failure="Нет перевода"}
                }catch{
                    guard id==attempt,!Task.isCancelled else{return}
                    WingPrivacy.error(.translation);failure="Проверь языковые пакеты macOS и повтори попытку."
                }
            }.id(attempt)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:11){
            FlyoutHeader(icon:"character.bubble",title:"Перевод")
            HStack{
                Button(english ? "RU → EN":"EN → RU"){reverse.toggle();restart()}
                Spacer()
                Menu(TextTools.scopes[scope]){
                    ForEach(TextTools.scopes.indices,id:\.self){i in
                        Button(i==4 && full==nil ? "Весь фрагмент":TextTools.scopes[i]){scope=i;restart()}
                    }
                }.fixedSize()
                Menu {
                    Toggle("Сравнение",isOn:$comparing)
                    Toggle("Показать пробелы",isOn:$marks)
                    Button("Перевести обратно"){
                        returning=true;failure="";check="";attempt+=1
                    }.disabled(output.isEmpty)
                } label:{Image(systemName:"ellipsis")}.menuStyle(.borderlessButton).fixedSize()
            }
            if !comparing {Text(TextTools.display(input,marks)).lineLimit(2).foregroundStyle(.secondary)}
            Divider()
            if #unavailable(macOS 15.0){Text("Для встроенного перевода нужна macOS 15.")}
            if !failure.isEmpty {Text(failure);Button("Повторить"){restart()}}
            else if output.isEmpty || (returning && check.isEmpty) {
                if #available(macOS 15.0,*) {ProgressView("Перевожу…").controlSize(.small)}
            }
            ScrollView{
                if comparing {
                    let a=input.components(separatedBy:"\n"),b=output.components(separatedBy:"\n")
                    LazyVStack(alignment:.leading,spacing:12){
                        ForEach(0..<max(a.count,b.count),id:\.self){i in
                            HStack(alignment:.top,spacing:14){
                                Text(TextTools.display(a.indices.contains(i) ? a[i]:"",marks)).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading)
                                Text(TextTools.display(b.indices.contains(i) ? b[i]:"",marks)).frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }
                    }
                } else {Text(TextTools.display(output,marks)).font(.system(size:17)).frame(maxWidth:.infinity,alignment:.leading)}
                if !check.isEmpty {Divider();Text("Обратный перевод").font(.caption);Text(check)}
            }.textSelection(.enabled).background{engine}
            Text(prefs.bool(forKey:"confirmLeft") ? "← Свайп влево или ↩ для подтверждения":"Свайп вправо → или ↩ для подтверждения").font(.caption.bold())
            HStack{
                Text(scope != 0 && full == nil ? "Только копирование":focus.statusLabel).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if !output.isEmpty {
                    if writable {Button("Скопировать"){memory.copy(output);Flyout.active?.dismiss()}.buttonStyle(.plain)}
                    Button(writable ? "Заменить":"Скопировать",action:apply).keyboardShortcut(.defaultAction)
                } else {
                    Button("Google ↗"){
                        var c=URLComponents(string:"https://translate.google.com/")!
                        c.queryItems=[.init(name:"sl",value:"auto"),.init(name:"tl",value:english ? "en":"ru"),.init(name:"text",value:input)]
                        if let url=c.url{NSWorkspace.shared.open(url)}
                    }.help("Передать весь фрагмент в Google без локального словаря")
                }
            }
        }.padding(16).onAppear{Flyout.active?.confirm=apply}
    }
}
