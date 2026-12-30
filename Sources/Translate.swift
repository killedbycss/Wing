import SwiftUI
import Translation
import Carbon

enum LanguageTool {
    static func pieces(_ source:String)->[String] {
        let clean=source.trimmingCharacters(in:.whitespacesAndNewlines)
        let last=source.components(separatedBy:.newlines).last?.trimmingCharacters(in:.whitespaces) ?? ""
        return [String(last.split(whereSeparator:{$0.isWhitespace}).last ?? Substring(last)),clean,last]
    }
    static func run(_ text:String,_ memory:Memory,focus:Focus=Focus()) {
        guard !focus.secure else{return}
        Flyout.show(TranslationCard(source:text,memory:memory,focus:focus),height:286,at:focus.anchor)
    }
    static func passwords() {
        if let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.Passwords") {
            NSWorkspace.shared.openApplication(at:url,configuration:.init()){_,err in
                if err != nil {DispatchQueue.main.async{Quick.feedback("Не удалось открыть «Пароли»")}}
            }
        } else if let u=URL(string:"x-apple.systempreferences:com.apple.Passwords") {NSWorkspace.shared.open(u)}
    }
}
struct TranslationCard:View {
    let source:String
    let memory:Memory
    let focus:Focus
    @State private var output=""
    @State private var failure=""
    @State private var attempt=0
    @State private var reverse=false
    var toEnglish:Bool {source.range(of:"[А-Яа-яЁё]",options:.regularExpression) != nil ? !reverse:reverse}
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            FlyoutHeader(icon:"character.bubble",title:"Перевод")
            HStack {
                Text(toEnglish ? "RU   →   EN":"EN   →   RU").font(.system(size:12,weight:.semibold,design:.monospaced))
                Spacer()
                Button("Сменить направление"){reverse.toggle();restart()}.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            Text(source).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
            Divider()
            if #available(macOS 15.0,*) {
                Group {
                    if !output.isEmpty {
                        ScrollView {Text(output).font(.system(size:17)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
                    } else if failure.isEmpty { ProgressView("Перевожу…").controlSize(.small) }
                    else {Text(failure).lineLimit(3).foregroundStyle(.secondary)}
                }.frame(maxWidth:.infinity,alignment:.leading)
                .background {
                    Color.clear.frame(width:1,height:1).translationTask(source:Locale.Language(identifier:toEnglish ? "ru":"en"),target:Locale.Language(identifier:toEnglish ? "en":"ru")){session in
                        let id=attempt
                        do {
                            let translated=try await session.translate(source)
                            if !Task.isCancelled && id==attempt {output=translated.targetText;if output.isEmpty {failure="Нет перевода"}}
                        }catch{if !Task.isCancelled && id==attempt {failure="Системный перевод недоступен. Проверь языковые пакеты macOS или повтори попытку."}}
                    }.id(attempt)
                }
            } else {Text("Для встроенного перевода нужна macOS 15 или новее.")}
            Spacer(minLength:0)
            HStack{
                if !failure.isEmpty {Button("Повторить"){restart()}}
                if output.isEmpty {
                    Button("Google Переводчик ↗"){
                        var c=URLComponents(string:"https://translate.google.com/")!
                        c.queryItems=[URLQueryItem(name:"sl",value:"auto"),URLQueryItem(name:"tl",value:toEnglish ? "en":"ru"),URLQueryItem(name:"text",value:source)]
                        if let url=c.url {NSWorkspace.shared.open(url)}
                    }.help("Передать текст в Google только после нажатия")
                } else {
                    if focus.canWrite {
                        Button("Скопировать"){Flyout.active?.dismiss();memory.copy(output)}.buttonStyle(.plain)
                    } else {
                        Button("→  Скопировать",action:confirm).keyboardShortcut(.defaultAction)
                    }
                    Spacer()
                    if focus.canWrite {
                        Button(action:confirm) {
                            Label(focus.whole ? "Заменить всё":focus.inferred ? "Заменить строку":"Заменить",systemImage:"arrow.right")
                                .font(.system(size:13,weight:.semibold)).foregroundStyle(.black)
                                .padding(.horizontal,14).frame(height:32).background(.white,in:Capsule())
                        }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
                    }
                }
            }
        }.padding(16).frame(width:364,height:286)
        .onAppear {Flyout.active?.confirm=confirm}
    }
    func confirm(){
        guard !output.isEmpty else{return}
        Flyout.active?.dismiss()
        if focus.canWrite {focus.replaceTranslation(output)} else {memory.copy(output)}
    }
    func restart(){output="";failure="";attempt+=1}
}

struct Focus {
    var secure=false, editing=false, unknown=false
    var clip:Clip?
    var element:AXUIElement?
    var range=CFRange()
    var inferred=false
    var caret:CFRange?
    var whole=false
    weak var local:NSTextView?
    static func fromValue(_ value:String,_ r:CFRange,whole:Bool=false)->Focus {
        let ns=value as NSString
        guard r.location>=0,r.length>=0,r.location<=ns.length,r.length<=ns.length-r.location else{return Focus(editing:true,unknown:true)}
        if whole {
            guard valid(value) else{return Focus(editing:true,unknown:true)}
            return Focus(editing:true,clip:Clip(text:value),range:CFRange(location:0,length:ns.length),caret:r,whole:true)
        }
        let selected=r.length>0
        let start=selected ? r.location:max(0,r.location-1200)
        let fragment=ns.substring(with:NSRange(location:start,length:r.location+r.length-start))
        let text=selected ? fragment:LanguageTool.pieces(fragment)[2]
        guard valid(text) else{return Focus(editing:true,unknown:selected,range:r)}
        let match=(fragment as NSString).range(of:text,options:.backwards)
        return Focus(editing:true,clip:Clip(text:text),range:CFRange(location:start+match.location,length:match.length),inferred:!selected,caret:r)
    }
    static func word(_ text:String)->String { LanguageTool.pieces(text)[2].split(whereSeparator:{$0.isWhitespace}).last.map(String.init) ?? "" }
    static func mayNeedAccessibility(_ role:String?)->Bool {
        guard let role else{return true}
        return ["AXWebArea","AXGroup","AXScrollArea","AXWindow","AXUnknown","AXApplication",
                kAXTextAreaRole,kAXTextFieldRole,kAXComboBoxRole].contains(role)
    }
    static func selection(_ el:AXUIElement)->CFRange? {
        var raw:CFTypeRef?
        AXUIElementCopyAttributeValue(el,kAXSelectedTextRangeAttribute as CFString,&raw)
        if raw==nil || CFGetTypeID(raw!) != AXValueGetTypeID() {
            var group:CFTypeRef?
            guard AXUIElementCopyAttributeValue(el,"AXSelectedTextRanges" as CFString,&group) == .success,
                  let ranges=group as? [AnyObject],ranges.count==1 else{return nil}
            raw=ranges[0]
        }
        var range=CFRange()
        guard let value=raw,CFGetTypeID(value)==AXValueGetTypeID(),
              AXValueGetValue(value as! AXValue,.cfRange,&range),range.location>=0,range.length>=0,
              range.location<=Int.max-range.length else{return nil}
        return range
    }
    static func read(beforeCaret:Bool=false,whole:Bool=false)->Focus {
        let unavailable=Focus(unknown:true)
        guard let app=NSWorkspace.shared.frontmostApplication else{return unavailable}
        if app.bundleIdentifier=="com.apple.Passwords" {return Focus(secure:true)}
        if app.processIdentifier==getpid(){
            if Thread.isMainThread,let probe=(NSApp.delegate as? Wing)?.probe,probe.window.isKeyWindow || NSApp.keyWindow==nil {
                return probe.focus(whole:whole) ?? Focus()
            }
            return Focus()
        }
        guard AXIsProcessTrusted() else{return unavailable}
        func attr(_ e:AXUIElement,_ key:String)->CFTypeRef? {
            var v:CFTypeRef?
            AXUIElementCopyAttributeValue(e,key as CFString,&v)
            return v
        }
        let root=AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.15)
        let system=AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system,0.12)
        func focused(_ scope:AXUIElement)->AXUIElement? {
            guard let raw=attr(scope,kAXFocusedUIElementAttribute),CFGetTypeID(raw)==AXUIElementGetTypeID() else{return nil}
            let node=raw as! AXUIElement
            var pid:pid_t=0
            guard AXUIElementGetPid(node,&pid) == .success,pid==app.processIdentifier else{return nil}
            return node
        }
        // Some editors expose only their host view until AX is enabled.
        // Never traverse arbitrary descendants looking for editable text.
        func protected(_ node:AXUIElement)->Bool {
            if attr(node,kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole ||
                attr(node,"AXProtectedContent") as? Bool == true {return true}
            if let html=attr(node,"AXDOMInputType") as? String,html.lowercased()=="password" {return true}
            return false
        }
        func incomplete(_ node:AXUIElement?)->Bool {
            guard let node else{return true}
            AXUIElementSetMessagingTimeout(node,0.12)
            if protected(node) {return false}
            let role=attr(node,kAXRoleAttribute) as? String
            guard Self.mayNeedAccessibility(role) else{return false}
            return Self.selection(node)==nil
        }
        func resolve()->(AXUIElement?,Bool) {
            let primary=focused(system) ?? focused(root)
            guard incomplete(primary) else{return (primary,false)}
            if let alternate=focused(root),!incomplete(alternate) {return (alternate,false)}
            var container=primary
            for _ in 0..<4 {
                guard let parent=container,let child=focused(parent),!CFEqual(child,parent) else{break}
                if !incomplete(child) {return (child,false)}
                container=child
            }
            if let window=attr(root,kAXFocusedWindowAttribute),CFGetTypeID(window)==AXUIElementGetTypeID(),
               let alternate=focused(window as! AXUIElement),!incomplete(alternate) {
                return (alternate,false)
            }
            return (primary,true)
        }
        var (node,needsAX)=resolve()
        if needsAX {
            for key in ["AXManualAccessibility","AXEnhancedUserInterface"] {
                if attr(root,key) as? Bool == true {continue}
                if AXUIElementSetAttributeValue(root,key as CFString,kCFBooleanTrue) == .success {break}
            }
            (node,needsAX)=resolve()
            if needsAX,!Thread.isMainThread {
                Thread.sleep(forTimeInterval:0.045)
                node=resolve().0
            }
        }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier==app.processIdentifier else{return unavailable}
        guard let el=node else{return unavailable}
        AXUIElementSetMessagingTimeout(el,0.15)
        if protected(el) {return Focus(secure:true,element:el)}
        guard let role=attr(el,kAXRoleAttribute) as? String else{return unavailable}
        var settable=DarwinBoolean(false)
        AXUIElementIsAttributeSettable(el,kAXSelectedTextAttribute as CFString,&settable)
        let editing=[kAXTextAreaRole,kAXTextFieldRole,kAXComboBoxRole].contains(role) || settable.boolValue || attr(el,"AXEditable") as? Bool == true || attr(el,"AXARIArole") as? String == "textbox"
        let selection=Self.selection(el)
        var r=selection ?? CFRange()
        let hasRange=selection != nil
        if whole {
            guard editing,hasRange else{return unavailable}
            var value=attr(el,kAXValueAttribute) as? String
            if let count=attr(el,kAXNumberOfCharactersAttribute) as? Int {
                guard count>0,count<=32768 else{return unavailable}
                if value?.utf16.count != count {
                    var all=CFRange(location:0,length:count),out:CFTypeRef?
                    guard let param=AXValueCreate(.cfRange,&all),
                        AXUIElementCopyParameterizedAttributeValue(el,kAXStringForRangeParameterizedAttribute as CFString,param,&out) == .success,
                        let text=out as? String,text.utf16.count==count else{return unavailable}
                    value=text
                }
            }
            guard let value else{return unavailable}
            var field=fromValue(value,r,whole:true)
            field.element=el
            return field
        }
        if let s=attr(el,kAXSelectedTextAttribute) as? String,valid(s),!hasRange || r.length>0 {
            return Focus(editing:editing,clip:Clip(text:s),element:hasRange && r.length==s.utf16.count ? el:nil,range:r)
        }
        guard editing || hasRange else{
            if Self.mayNeedAccessibility(role) {return Focus(unknown:true)}
            return Focus()
        }
        guard beforeCaret else{return Focus(editing:true,unknown:true)}
        if !hasRange {
            // Without a caret only preview the complete value of a single-line control.
            if [kAXTextFieldRole,kAXTextAreaRole].contains(role),let value=attr(el,kAXValueAttribute) as? String,valid(value),!value.contains(where:{$0.isNewline}) {
                return Focus(editing:true,clip:Clip(text:value))
            }
            return Focus(editing:true,unknown:true)
        }
        guard r.length>=0,r.location<=Int.max-r.length else{return unavailable}
        let original=r
        let selected=r.length>0
        if !selected {r.length=min(r.location,1200);r.location-=r.length}
        let empty=Focus(editing:true,element:el,range:CFRange(location:r.location+r.length,length:0))
        guard r.length>0 else{return empty}
        guard r.length<=32768 else{return Focus(editing:true,unknown:true)}
        var result:CFTypeRef?
        if let param=AXValueCreate(.cfRange,&r) {
            AXUIElementCopyParameterizedAttributeValue(el,kAXStringForRangeParameterizedAttribute as CFString,param,&result)
        }
        var source=result as? String
        if source?.utf16.count != r.length,let param=AXValueCreate(.cfRange,&r) {
            var rich:CFTypeRef?
            AXUIElementCopyParameterizedAttributeValue(el,kAXAttributedStringForRangeParameterizedAttribute as CFString,param,&rich)
            source=(rich as? NSAttributedString)?.string
        }
        if source?.utf16.count != r.length {source=nil}
        if source==nil,let value=attr(el,kAXValueAttribute) as? NSString,r.location<=value.length,r.length<=value.length-r.location {
            source=value.substring(with:NSRange(location:r.location,length:r.length))
        }
        guard let text=source else{return Focus(editing:true,unknown:true)}
        guard valid(text) else{return selected ? Focus(editing:true,unknown:true):empty}
        let part=selected ? text:LanguageTool.pieces(text)[2]
        guard valid(part) else{return empty}
        let match=(text as NSString).range(of:part,options:.backwards)
        guard match.location != NSNotFound else{return unavailable}
        return Focus(editing:true,clip:Clip(text:part),element:el,range:CFRange(location:r.location+match.location,length:match.length),inferred:!selected,caret:original)
    }
    var canWrite:Bool {editing && !secure && !unknown && (element != nil || local != nil) && (inferred || clip==nil || range.length==clip?.text.utf16.count)}
    var target:CFRange {caret ?? range}
    var anchor:CGPoint {
        guard let element,canWrite else{return NSEvent.mouseLocation}
        var r=target,raw:CFTypeRef?,rect=CGRect.zero
        guard let param=AXValueCreate(.cfRange,&r),
              AXUIElementCopyParameterizedAttributeValue(element,kAXBoundsForRangeParameterizedAttribute as CFString,param,&raw) == .success,
              let value=raw,CFGetTypeID(value)==AXValueGetTypeID(),
              AXValueGetValue(value as! AXValue,.cgRect,&rect),rect.height>0,let top=NSScreen.screens.first?.frame.maxY else{return NSEvent.mouseLocation}
        let point=CGPoint(x:rect.minX,y:top-rect.maxY)
        return NSScreen.screens.contains{$0.frame.contains(point)} ? point:NSEvent.mouseLocation
    }
    func sameContext(_ now:Focus)->Bool {
        guard whole==now.whole,canWrite,now.canWrite else{return false}
        if let local {guard local===now.local else{return false}}
        else {guard let el=element,let current=now.element,CFEqual(el,current) else{return false}}
        return clip?.text==now.clip?.text && inferred==now.inferred &&
            range.location==now.range.location && range.length==now.range.length &&
            target.location==now.target.location && target.length==now.target.length
    }
    func showPasswordMenu(){
        let now=Focus.read()
        guard now.secure,let el=element,let current=now.element,CFEqual(current,el) else{Quick.feedback("Поле изменилось");return}
        var actions:CFArray?
        if AXUIElementCopyActionNames(el,&actions) == .success,let names=actions as? [String],
           let autofill=names.first(where:{$0.lowercased()=="axautofill" || $0.lowercased()=="axautofillpassword"}),
           AXUIElementPerformAction(el,autofill as CFString) == .success {return}
        guard AXUIElementPerformAction(el,kAXShowMenuAction as CFString) == .success else{
            Quick.feedback("Поле не поддерживает автозаполнение");return
        }
    }
    func paste(_ text:String){_ = write(text,to:target)}
    func replaceTranslation(_ text:String){_ = write(text,to:range)}
    @discardableResult func write(_ value:String,to destination:CFRange)->Bool {
        if let local {
            let selection=local.selectedRange()
            var now=Focus.fromValue(local.string,CFRange(location:selection.location,length:selection.length),whole:whole)
            now.local=local
            guard valid(value),sameContext(now),local.window?.isVisible==true,
                  local.window?.firstResponder===local else{Quick.feedback("Поле изменилось");return false}
            local.insertText(value,replacementRange:NSRange(location:destination.location,length:destination.length))
            return true
        }
        guard valid(value),sameContext(Focus.read(beforeCaret:true,whole:whole)),let el=element else{
            Quick.feedback("Проверь текст и поле ввода");return false
        }
        var writable=DarwinBoolean(false)
        AXUIElementIsAttributeSettable(el,kAXSelectedTextAttribute as CFString,&writable)
        guard writable.boolValue else{Quick.feedback("Редактор запретил вставку");return false}
        var r=destination
        let move=r.location != target.location || r.length != target.length
        if move {
            guard let selection=AXValueCreate(.cfRange,&r),
                  AXUIElementSetAttributeValue(el,kAXSelectedTextRangeAttribute as CFString,selection) == .success else{
                Quick.feedback("Не удалось выделить текст");return false
            }
        }
        guard let actual=Self.selection(el),
              actual.location==r.location,actual.length==r.length else{
            Quick.feedback("Выделение изменилось");return false
        }
        guard AXUIElementSetAttributeValue(el,kAXSelectedTextAttribute as CFString,value as CFString) == .success else{
            var old=target
            if move,let selection=AXValueCreate(.cfRange,&old){AXUIElementSetAttributeValue(el,kAXSelectedTextRangeAttribute as CFString,selection)}
            Quick.feedback("Редактор запретил замену");return false
        }
        return true
    }
    func correction(_ text:String)->String {
        Quick.layout(inferred ? Self.word(text):text)
    }
    func correct(_ text:String,_ memory:Memory) {
        let replacement=correction(text)
        guard canWrite else{memory.copy(replacement);return}
        var r=range
        if inferred {
            let n=Self.word(text).utf16.count
            guard n>0,n<=r.length else{return}
            r.location+=r.length-n;r.length=n
        }
        guard write(replacement,to:r) else{return}
        let lang=replacement.range(of:"[а-яёА-ЯЁ]",options:.regularExpression)==nil ? "en":"ru"
        InputLanguage.select(lang)
    }
}
extension Wing {
    func observeLanguage() {
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(layoutChanged(_:)),name:Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),object:nil)
    }
    @objc func layoutChanged(_ note:Notification) {
        guard prefs.bool(forKey:"offerTranslate"),AXIsProcessTrusted(),panel?.isVisible != true,Flyout.active==nil else{return}
        let focus=Focus.read(beforeCaret:true)
        guard let clip=focus.clip,clip.url==nil else{return}
        LanguageTool.offer(clip.text,memory,focus)
    }
}
extension LanguageTool {
    static var prompt:NSPanel?
    static func offer(_ text:String,_ m:Memory,_ focus:Focus){
        let name="Перевести на "+(text.range(of:"[А-Яа-яЁё]",options:.regularExpression)==nil ? "русский":"английский")
        suggest(name,"character.bubble",focus.anchor){run(text,m,focus:focus)}
    }
    static func suggest(_ name:String,_ icon:String,_ point:CGPoint,action:@escaping ()->Void){
        prompt?.orderOut(nil)
        let p=NSPanel(contentRect:NSRect(x:0,y:0,width:244,height:44),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        p.isOpaque=false;p.backgroundColor = .clear;p.level = .popUpMenu
        let v=Button { [weak p] in
            p?.orderOut(nil);action()
        } label:{
            Label(name,systemImage:icon)
                .font(.system(size:14,weight:.medium)).foregroundStyle(.white).frame(width:242,height:42).background(Color(white:0.13),in:Capsule())
        }.buttonStyle(.plain)
        p.contentView=NSHostingView(rootView:v)
        let pt=point
        if let f=NSScreen.screens.first(where:{$0.frame.contains(pt)})?.visibleFrame {
            p.setFrameTopLeftPoint(NSPoint(x:max(f.minX,min(f.maxX-244,pt.x+6)),y:min(f.maxY,max(f.minY+44,pt.y-10))))
        }
        prompt=p;p.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline:.now()+3.5){ [weak p] in
            p?.orderOut(nil)
            if prompt===p {prompt=nil}
        }
    }
}
