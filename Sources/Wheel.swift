import AppKit

final class HUD:NSPanel {
    override var canBecomeKey:Bool {true}
    override func resignKey(){super.resignKey(); orderOut(nil)}
}

final class Wheel:NSView {
    struct Choice {
        let title:String
        let symbol:String
        let artwork:NSImage?
        let run:()->Void
        init(_ title:String,_ symbol:String,artwork:NSImage?=nil,_ run:@escaping ()->Void) {
            self.artwork=artwork;self.title=title;self.symbol=symbol;self.run=run
        }
    }
    var rows = [Choice]()
    var root=0
    var stroke=Stroke()
    var index:Int {root}
    var current:[Choice]{rows}
    var position:CGFloat=0
    var animation:Timer?
    var finishing=false
    var spot = CGPoint.zero
    var hits = [Int:CGRect]()
    var tools=[Choice]()
    var shelf:Choice?
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents=true
    }
    override func mouseMoved(with event:NSEvent){
        let point=convert(event.locationInWindow,from:nil)
        if let i=hits.first(where:{$0.value.contains(point)})?.key,i != root {self.event(.turn(i-root))}
    }
    override func resetCursorRects(){
        for rect in hits.values {addCursorRect(rect,cursor:.pointingHand)}
    }
    var activity = Timer()
    override var acceptsFirstResponder:Bool {true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    func configure(_ memory:Memory, focus:Focus, copied:Clip?=nil, settings:@escaping ()->Void) {
        guard !focus.secure else{return}
        func push(_ c:Choice){if rows.count<3{rows.append(c)}}
        defer {root=rows.count==3 ? 1:0;position=CGFloat(root);refresh()}
        func present(_ group:Int,_ choices:[String:Choice?]){
            let order=Actions.order(group,prefs.string(forKey:"actions"+String(group)) ?? "")
            for id in order {if let entry=choices[id] ?? nil {push(entry)}}
            if rows.isEmpty {push(Choice("настроить команды","gearshape",settings))}
            if rows.count==3 {rows.swapAt(0,1)}
        }
        let history=Choice("Буфер","doc.on.clipboard"){Flyout.history(memory,focus)}
        let color=Choice("Пипетка","eyedropper"){Quick.color(memory)}
        let downloads=Choice("Загрузки","folder"){NSWorkspace.shared.open(FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask)[0])}
        let lang=InputLanguage.next
        let switcher=Choice("→ "+lang.uppercased(),"keyboard"){InputLanguage.select(lang)}
        shelf=history
        tools=[history,switcher]
        if let token=memory.removedText(in:focus)?.deadline {
            push(Choice("Вернуть удалённое","arrow.uturn.backward"){
                guard let removal=memory.removedText(in:focus),removal.deadline==token else{
                    Quick.feedback("Фрагмент больше недоступен");return
                }
                if focus.write(removal.text,to:focus.target) {memory.removal=nil}
            })
            push(history)
            return
        }
        if let link=focus.clip == nil ? copied?.webLink:focus.clip?.webLink,let url=link.url {
            let pin=Choice(memory.pins.contains(link.text) ? "Открепить":"Закрепить","pin"){memory.togglePin(link.text)}
            let browser=Choice("В браузере","globe",artwork:LinkOpener.artwork(for:.browser(url))){Self.browser(url)}
            let clean=link.clean.map{_ in Choice("Убрать метки","link"){CleanPreview.show(link,memory)}}
            let qr=Choice("QR-код","qrcode"){QRCard.show(link.text)}
            let secondary:Choice
            if let source=focus.clip,source.url==nil {
                secondary=Choice("Перевести текст","character.bubble"){LanguageTool.run(source.text,memory,focus:focus)}
            } else {secondary=pin}
            let open=Self.application(link,url)
            let prefer=LinkOpener.preferBrowser(link) && open != nil
            present(1,["app":prefer ? browser:open,"safari":prefer ? open:browser,"pin":secondary,"link":clean,"qrcode":link.text.utf8.count<1900 ? qr:nil])
            return
        }
        if focus.unknown {
            push(Choice(AXIsProcessTrusted() ? "Проверить ввод…":"Разрешить доступ…","lock.open",settings))
            push(history)
            return
        }
        let clip=focus.clip ?? (focus.editing ? nil:copied)
        if focus.editing && focus.clip==nil {
            if focus.canWrite,let copied {
                let paste=Choice("Вставить · "+copied.title,"doc.on.clipboard"){focus.paste(copied.text)}
                if let action=DataAction.detect(copied.text) {
                    push(paste)
                    push(Choice(action.title,action.symbol){action.open()})
                } else {push(paste)}
            }
            push(history)
            tools=[switcher]
            return
        }
        if let c=clip {
            let s=c.text
            let pin=Choice(memory.pins.contains(s) ? "открепить":"закрепить","pin"){memory.togglePin(s)}
                let replacement=focus.correction(s)
                let original=focus.typedPrefix ?? s
                let verb=focus.canWrite ? "Исправить":"Копировать"
                let layout:Choice?=replacement==original ? nil:Choice(verb+" → "+Clip(text:String(replacement.suffix(42))).title,"keyboard"){focus.review(s,memory:memory)}
                let translate=Choice(focus.clip==nil ? "Перевести из буфера":"Перевести","character.bubble"){LanguageTool.run(s,memory,focus:focus)}
                if let action=DataAction.detect(s) {
                    push(translate)
                    push(Choice(action.title,action.symbol){action.open()})
                    push(pin)
                    return
                }
                present(0,["keyboard":layout,"character.bubble":translate,"pin":pin])
        } else {tools=[switcher];present(2,["history":history,"folder":downloads,"eyedropper":color])}
    }
    static func application(_ clip:Clip,_ url:URL)->Choice? {
        let opener=LinkOpener.system
        let name=clip.route?.0 ?? clip.meeting
        guard let name,let preferred=opener.preferred(clip) else{return nil}
        let title:String
        if name=="Zoom" {title="Войти в Zoom"}
        else if clip.meeting != nil {title="Войти · "+name}
        else if case .application(let link)=preferred {title="Открыть в "+(link.scheme=="figma-beta" ? "Figma Beta":name)}
        else {return nil}
        return Choice(title,clip.meeting != nil ? "video.fill":ClipboardKind.icon(clip.text),artwork:LinkOpener.artwork(for:preferred)){opener.open(clip)}
    }
    static func browser(_ url:URL){ LinkOpener.system.open(Clip(text:url.absoluteString),browserOnly:true) }
    func announce(){
        guard rows.indices.contains(root) else{return}
        Spoken.say(rows[root].title+", "+String(root+1)+" из "+String(rows.count))
    }
    func refresh() {
        activity.invalidate()
        activity = Timer.scheduledTimer(withTimeInterval:20,repeats:false){[weak self] _ in self?.window?.orderOut(nil)}
        needsDisplay = true
    }
    func event(_ e:Dial.Event) {
        guard !finishing,rows.indices.contains(root) else{return}
        if case .turn(let n)=e {
            let next=max(0,min(rows.count-1,root+n))
            guard next != root else{return}
            root=next;refresh();announce()
        }
        if prefs.bool(forKey:"haptic"){NSHapticFeedbackManager.defaultPerformer.perform(.alignment,performanceTime:.now)}
        animation?.invalidate()
        if e == .accept || e == .cancel {
            finishing=true;activity.invalidate()
            guard window?.isVisible==true else{return}
            Spoken.say(e == .accept ? "Выбрано, "+rows[root].title:"Отмена")
            finish(e == .accept)
            if e == .accept {rows[root].run()}
            return
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {position=CGFloat(root);return}
        let start=ProcessInfo.processInfo.systemUptime,initial=position
        animation=Timer.scheduledTimer(withTimeInterval:1/60,repeats:true){[weak self] timer in
            guard let self else {timer.invalidate();return}
            let t=min(1,(ProcessInfo.processInfo.systemUptime-start)/0.10)
            self.position=initial+(CGFloat(self.root)-initial)*(t*t*(3-2*t))
            self.needsDisplay=true
            if t>=1 {timer.invalidate()}
        }
    }
    func useTool(_ i:Int){
        guard !finishing,tools.indices.contains(i) else{return}
        finishing=true;activity.invalidate();animation?.invalidate()
        window?.orderOut(nil)
        tools[i].run()
    }
    override func keyDown(with e:NSEvent){
        if e.keyCode==48,let shelf,!finishing {
            finishing=true;activity.invalidate();animation?.invalidate();window?.orderOut(nil);shelf.run();return
        }
        if e.keyCode==37,let i=tools.firstIndex(where:{$0.symbol=="keyboard"}) {useTool(i);return}
        switch e.keyCode{
        case 36,76,49,124:event(.accept)
        case 125:event(.turn(1))
        case 126:event(.turn(-1))
        default:event(.cancel)
        }
    }
    override func mouseDown(with e:NSEvent){
        guard !finishing else{return}
        let point=convert(e.locationInWindow,from:nil)
        guard let i=hits.first(where:{$0.value.contains(point)})?.key else {event(.cancel);return}
        root=i;event(.accept)
    }
    override func rightMouseDown(with e:NSEvent){event(.cancel)}
    override func scrollWheel(with e:NSEvent){
        guard !finishing,e.momentumPhase.isEmpty else{return}
        if let cmd=stroke.read(e) {
            event(cmd)
        }
    }
    var hub=CGPoint.zero
    func finish(_ accept:Bool){
        guard let window else{return}
        let point=window.convertPoint(toScreen:convert(hub,to:nil))
        window.orderOut(nil)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{return}
        let ring=NSPanel(contentRect:NSRect(x:point.x-24,y:point.y-24,width:48,height:48),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        ring.backgroundColor = .clear;ring.isOpaque=false;ring.ignoresMouseEvents=true
        ring.level = .popUpMenu;ring.hasShadow=true;ring.isReleasedWhenClosed=false
        let face=NSView(frame:NSRect(x:0,y:0,width:48,height:48))
        face.wantsLayer=true;face.layer?.cornerRadius=24
        face.layer?.backgroundColor=(accept ? NSColor.white:NSColor(white:0.09,alpha:1)).cgColor
        let mark=NSImageView(frame:NSRect(x:13,y:13,width:22,height:22))
        mark.image=NSImage(systemSymbolName:accept ? "checkmark":"xmark",accessibilityDescription:accept ? "Выбрано":"Отменено")
        mark.symbolConfiguration = .init(pointSize:18,weight:.semibold)
        mark.contentTintColor=accept ? .black:.white
        face.addSubview(mark);ring.contentView=face;ring.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.07){
            NSAnimationContext.runAnimationGroup {ctx in
                ctx.duration=0.13;ctx.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut)
                ring.animator().alphaValue=0
                ring.animator().setFrame(ring.frame.offsetBy(dx:accept ? 12:-12,dy:0),display:true)
            } completionHandler:{ring.orderOut(nil)}
        }
    }
    override func draw(_ dirtyRect:NSRect){
        guard !rows.isEmpty else{return}
        let first=hits.isEmpty
        let large=prefs.bool(forKey:"largeMenu")
        let contrast=NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let font=NSFont.systemFont(ofSize:large ? 19:15,weight:.medium)
        let width=min(large ? 328:275,max(large ? 215:176,(rows.map{($0.title as NSString).size(withAttributes:[.font:font]).width}.max() ?? 0)+51))
        let step:CGFloat=large ? 54:42
        let height=CGFloat(rows.count)*step+12
        let origin=rows.count==3 ? 1:0
        let mirrored=spot.x>width+72 && (prefs.bool(forKey:"wingLeft") || spot.x+width+72>bounds.width)
        let center=step/2+6+CGFloat(origin)*step
        let y=max(height-center+10,min(bounds.height-center-10,spot.y))
        let x=mirrored ? min(bounds.width-56,max(width+72,spot.x-24)):max(8,min(bounds.width-width-98,spot.x-24))
        hub=CGPoint(x:x+24,y:y)
        let box=CGRect(x:mirrored ? x-width-38:x+86,y:y+center-height,width:width,height:height)
        func row(_ i:CGFloat)->CGRect {
            CGRect(x:box.minX+6,y:box.maxY-6-(i+1)*step+2,width:width-12,height:step-4)
        }
        let panel=NSBezierPath(roundedRect:box,xRadius:22,yRadius:22)
        let disc=NSBezierPath(ovalIn:CGRect(x:x,y:y-24,width:48,height:48))
        NSGraphicsContext.saveGraphicsState()
        let shadow=NSShadow();shadow.shadowBlurRadius=10;shadow.shadowOffset=CGSize(width:0,height:-3)
        shadow.shadowColor=NSColor.black.withAlphaComponent(0.30);shadow.set()
        NSColor(white:contrast ? 0:0.075,alpha:contrast ? 1:0.985).setFill();panel.fill()
        NSColor.white.setFill();disc.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.24).setStroke();panel.lineWidth=0.8;panel.stroke()
        NSColor.black.withAlphaComponent(0.35).setStroke();disc.stroke()
        let white=NSBezierPath(roundedRect:row(position),xRadius:19,yRadius:19)
        NSColor.white.setFill();white.fill()
        if contrast {
            NSColor.white.setStroke();panel.lineWidth=2;panel.stroke()
            let inner=NSBezierPath(roundedRect:row(position).insetBy(dx:2,dy:2),xRadius:17,yRadius:17)
            NSColor.black.setStroke();inner.lineWidth=1.5;inner.stroke()
        }
        let style=NSMutableParagraphStyle();style.lineBreakMode = .byTruncatingMiddle
        func drawLabels(_ ink:NSColor){
            for (i,choice) in rows.enumerated(){
                let r=row(CGFloat(i));hits[i]=r
                let label=choice.title.prefix(1).uppercased()+choice.title.dropFirst()
                (label as NSString).draw(in:r.insetBy(dx:15,dy:large ? 12:9),withAttributes:[.font:font,.foregroundColor:ink,.paragraphStyle:style])
            }
        }
        drawLabels(.white)
        NSGraphicsContext.saveGraphicsState();white.addClip();drawLabels(.black);NSGraphicsContext.restoreGraphicsState()
        if let artwork=rows[root].artwork {
            artwork.draw(in:CGRect(x:hub.x-19,y:y-19,width:38,height:38))
        } else if let image=NSImage(systemSymbolName:rows[root].symbol,accessibilityDescription:nil)?.withSymbolConfiguration(.init(paletteColors:[.black])){
            let k=23/max(image.size.width,image.size.height)
            image.draw(in:CGRect(x:hub.x-image.size.width*k/2,y:y-image.size.height*k/2,width:image.size.width*k,height:image.size.height*k))
        }
        let angle=atan2(row(position).midY-y,mirrored ? -66:66)
        func vertex(_ a:CGFloat,_ b:CGFloat)->CGPoint{
            CGPoint(x:hub.x+a*cos(angle)-b*sin(angle),y:y+a*sin(angle)+b*cos(angle))
        }
        let arrow=NSBezierPath()
        arrow.move(to:vertex(33,9));arrow.line(to:vertex(54,0));arrow.line(to:vertex(33,-9));arrow.line(to:vertex(37,0));arrow.close()
        arrow.lineJoinStyle = .round;arrow.lineWidth=2;NSColor.black.withAlphaComponent(0.8).setStroke();arrow.stroke()
        NSColor.white.setFill();arrow.fill()
        if first {window?.invalidateCursorRects(for:self)}
    }
}
