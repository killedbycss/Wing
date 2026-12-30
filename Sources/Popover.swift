import SwiftUI
import Carbon
import UniformTypeIdentifiers

enum ClipboardKind {
    static let detector=try? NSDataDetector(types:NSTextCheckingResult.CheckingType.date.rawValue | NSTextCheckingResult.CheckingType.link.rawValue)
    static func icon(_ text:String)->String {
        if let link=Clip(text:text).webLink {
            if link.meeting != nil {return "video.fill"}
            if link.route?.0=="Telegram" {return "paperplane.fill"}
            if link.route?.0=="Figma" {return "square.on.square"}
            return "link"
        }
        let range=NSRange(location:0,length:text.utf16.count)
        guard range.length<=160 else{return "text.alignleft"}
        if text.range(of:"^(?:[01]?[0-9]|2[0-3]):[0-5][0-9]$",options:.regularExpression) != nil {return "clock"}
        if text.range(of:"^[^@\\s]+@[^@\\s]+[.][^@\\s]+$",options:.regularExpression) != nil {return "envelope"}
        if let data=DataAction.detect(text){return data.symbol}
        guard let match=detector?.firstMatch(in:text,range:range),match.range==range else{return "text.alignleft"}
        if match.resultType == .date {return "calendar"}
        return match.url?.scheme=="mailto" ? "envelope":"link"
    }
    static func media(_ pb:NSPasteboard)->String? {
        guard Memory.readable(pb),let items=pb.pasteboardItems else{return nil}
        if items.contains(where:{item in
            if item.types.contains(where:{$0.rawValue.lowercased().contains("figma")}) {return true}
            guard let html=item.data(forType:.html),html.count<8*1024*1024 else{return false}
            return html.range(of:Data("<!--(figma".utf8)) != nil
        }) {return "Объект Figma"}
        let count=items.filter {item in
            if item.types.contains(where:{UTType($0.rawValue)?.conforms(to:.image)==true}) {return true}
            guard let file=item.string(forType:.fileURL),let url=URL(string:file),url.isFileURL else{return false}
            return UTType(filenameExtension:url.pathExtension)?.conforms(to:.image)==true
        }.count
        return count>0 ? "Изображений: "+String(count):nil
    }
}

// The caret and pointer can be on opposite sides of the screen.
final class GestureSurface:NSPanel {
    weak var ownerPanel:Flyout?
    override func sendEvent(_ event:NSEvent){
        switch event.type {
        case .scrollWheel: _=ownerPanel?.scroll(event)
        case .leftMouseDown,.rightMouseDown,.otherMouseDown:ownerPanel?.dismiss()
        default:super.sendEvent(event)
        }
    }
}

final class Flyout:NSPanel {
    private var surface:GestureSurface?
    var confirm:(()->Void)?
    private var vertical=false
    private var waitingForStart=true
    func scroll(_ event:NSEvent)->Bool {
        guard !closing else{return true}
        // A swipe opening this panel must not also confirm its first item.
        if waitingForStart && event.hasPreciseScrollingDeltas {
            guard event.phase.isEmpty || event.phase.contains(.began) else{return true}
        }
        waitingForStart=false
        let x=abs(event.scrollingDeltaX),y=abs(event.scrollingDeltaY)
        if event.phase.contains(.began) || event.timestamp-stroke.last>0.16 {vertical=false}
        if event.momentumPhase.isEmpty && y>=2 && y>x*1.25 {vertical=true}
        if vertical && x>y {return true}
        if let command=stroke.read(event,list:moveSelection != nil){
            switch command {
            case .turn(let step):moveSelection?(step)
            case .accept:confirm?();return true
            case .cancel:dismiss();return true
            }
        }
        return moveSelection != nil || x>y
    }
    static var active:Flyout?
    private var closing=false
    private var stroke=Stroke()
    var moveSelection:((Int)->Void)?
    override var canBecomeKey:Bool {true}
    override func resignKey(){super.resignKey();dismiss()}
    override func cancelOperation(_ sender:Any?){dismiss()}
    override func sendEvent(_ event:NSEvent) {
        if event.type == .scrollWheel && scroll(event) {return}
        if event.type == .keyDown && event.keyCode==53 {dismiss();return}
        if event.type == .keyDown,let moveSelection,[125,126].contains(event.keyCode),event.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty {
            moveSelection(event.keyCode==125 ? 1:-1);return
        }
        super.sendEvent(event)
    }
    func dismiss(){
        guard !closing else{return}
        closing=true;moveSelection=nil;confirm=nil
        surface?.orderOut(nil);surface=nil
        if Self.active===self {Self.active=nil}
        orderOut(nil)
        DispatchQueue.main.async {self.contentView=nil}
    }
    static func show<V:View>(_ content:V,height:CGFloat,at point:CGPoint){
        active?.dismiss()
        Notice.dismiss()
        let size=CGSize(width:364,height:height)
        guard let f=NSScreen.screens.first(where:{$0.frame.contains(point)})?.visibleFrame.insetBy(dx:8,dy:8) else{return}
        let x=max(f.minX,min(f.maxX-size.width,point.x+6))
        let y=point.y-size.height-10>=f.minY ? point.y-size.height-10:min(f.maxY-size.height,point.y+14)
        let p=Flyout(contentRect:NSRect(origin:CGPoint(x:x,y:max(f.minY,y)),size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.isReleasedWhenClosed=false;p.isOpaque=false;p.backgroundColor = .clear
        p.level = .popUpMenu;p.hasShadow=true;p.hidesOnDeactivate=false
        p.collectionBehavior=[.fullScreenAuxiliary,.transient,.canJoinAllSpaces]
        active=p
        p.contentView=NSHostingView(rootView:content.frame(width:size.width,height:size.height).modifier(Shell()))
        if let screen=NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) {
            let surface=GestureSurface(contentRect:screen.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            surface.ownerPanel=p;surface.isOpaque=false;surface.hasShadow=false
            surface.backgroundColor=NSColor.black.withAlphaComponent(0.012)
            surface.level=p.level;surface.collectionBehavior=p.collectionBehavior
            surface.hidesOnDeactivate=false;surface.isReleasedWhenClosed=false
            p.surface=surface
            surface.orderFrontRegardless()
        }
        p.makeKeyAndOrderFront(nil)
    }
    static func history(_ memory:Memory,_ focus:Focus){
        guard !focus.secure else{return}
        memory.refreshBoard()
        show(Shelf(memory:memory,focus:focus),height:Shelf.height(memory.rows.count),at:focus.anchor)
    }
}

struct Shell:ViewModifier {
    @Environment(\.accessibilityReduceMotion) var still
    func body(content:Content)->some View {
        content.background(Color(white:0.075))
            .clipShape(RoundedRectangle(cornerRadius:21,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:21,style:.continuous).strokeBorder(.white.opacity(0.2)))
            .environment(\.colorScheme,.dark)
    }
}

struct FlyoutHeader:View {
    let icon:String,title:String
    var body:some View {
        HStack(spacing:9){
            Image(systemName:icon).font(.system(size:15,weight:.medium))
            Text(title).font(.system(size:14,weight:.semibold))
            Spacer()
            Button{Flyout.active?.dismiss()}label:{Image(systemName:"xmark").frame(width:24,height:24)}
                .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Закрыть")
        }
    }
}

struct Shelf:View {
    @ObservedObject var memory:Memory
    let focus:Focus
    var entries:[String]?=nil
    @State private var pointer:CGPoint?
    @Namespace private var marker
    @Environment(\.accessibilityReduceMotion) var still
    @State var index=0
    @State var query=""
    @FocusState var searching:Bool
    static func height(_ count:Int)->CGFloat {CGFloat(118+max(2,min(count,6))*50)}
    static func entries(_ current:String?,_ pins:[String],_ items:[String])->[String]{
        var seen=Set<String>()
        return ([current].compactMap{$0}+pins+items).filter{valid($0) && seen.insert($0).inserted}
    }
    var matches:[BoardRecord] {
        (entries?.map{BoardRecord.string($0)} ?? memory.rows).filter{$0.matches(query)}
    }
    func choose(_ value:BoardRecord){
        Flyout.active?.dismiss()
        _=memory.select(value,focus:focus)
    }
    func row(_ i:Int,_ value:BoardRecord)->some View {
        Button{choose(value)}label:{
            HStack(spacing:10) {
                BoardIcon(record:value).id(value.id)
                VStack(alignment:.leading,spacing:2){
                    Text(verbatim:value.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Text(verbatim:memory.subtitle(value)).font(.caption).opacity(0.7).lineLimit(1)
                }
                Spacer(minLength:0)
                if memory.pinned(value) {Image(systemName:"pin.fill").font(.caption)}
                if index==i {Image(systemName:"return")}
            }.padding(.horizontal,12).frame(height:48)
            .foregroundColor(index==i ? .black:.white)
            .background {
                if index==i {RoundedRectangle(cornerRadius:14).fill(.white).matchedGeometryEffect(id:"selection",in:marker)}
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).id(i)
        .onContinuousHover {phase in
            guard case .active=phase else{return}
            let point=NSEvent.mouseLocation
            if let pointer,hypot(point.x-pointer.x,point.y-pointer.y)<4 {return}
            pointer=nil
            index=i
        }
        .help(value.files.isEmpty ? value.title:value.files.map(\.lastPathComponent).joined(separator:"\n"))
        .contextMenu {
            if let text=value.plain,let link=Clip(text:text).webLink,let url=link.url {
                if let open=Wheel.application(link,url) {
                    Button {Flyout.active?.dismiss();open.run()} label:{
                        Label {Text(open.title)} icon:{
                            if let image=open.artwork {Image(nsImage:image).resizable().frame(width:16,height:16)}
                            else {Image(systemName:open.symbol)}
                        }
                    }
                }
                Button {Flyout.active?.dismiss();Wheel.browser(url)} label:{
                    Label {Text("В браузере")} icon:{
                        if let image=LinkOpener.icon(LinkOpener.browser) {Image(nsImage:image).resizable().frame(width:16,height:16)}
                        else {Image(systemName:"globe")}
                    }
                }
                if let clean=link.clean {Button("Скопировать без меток"){Flyout.active?.dismiss();memory.copy(clean)}}
                if link.text.utf8.count<1900 {Button("QR-код…"){Flyout.active?.dismiss();QRCard.show(link.text)}}
            } else if let text=value.plain,let action=DataAction.detect(text) {
                Button(action.title){Flyout.active?.dismiss();action.open()}
            }
            if value.reusable {
                Button(memory.pinned(value) ? "Открепить":"Закрепить"){memory.pin(value)}
                Button("Скопировать в macOS"){Flyout.active?.dismiss();memory.select(value)}
            }
            if !value.files.isEmpty {Button("Показать в Finder"){Flyout.active?.dismiss();NSWorkspace.shared.activateFileViewerSelecting(value.files)}}
            if memory.live?.id != value.id && !memory.pinned(value) {
                Button("Удалить из истории",role:.destructive){memory.forget(value)}
            }
        }
    }
    var body:some View {
        VStack(spacing:8){
            FlyoutHeader(icon:"doc.on.clipboard",title:"Буфер")
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("Найти фрагмент",text:$query).textFieldStyle(.plain).focused($searching)
                    .onSubmit {if matches.indices.contains(index){choose(matches[index])}}
                    .onChange(of:query){_ in pointer=NSEvent.mouseLocation;index=0}
                Text(String(matches.count)).monospacedDigit().foregroundStyle(.secondary)
            }.padding(.horizontal,10).frame(height:30).background(.white.opacity(0.08),in:Capsule())
            if matches.isEmpty {
                Text(query.isEmpty ? "Скопируй текст, файл или изображение":"Нет совпадений").foregroundStyle(.secondary).frame(maxHeight:.infinity)
            } else {
                ScrollViewReader {proxy in
                    ScrollView {
                        LazyVStack(spacing:2) {
                            ForEach(Array(matches.enumerated()),id:\.offset){i,value in
                                row(i,value)
                            }
                        }.animation(still ? nil:.easeOut(duration:0.085),value:index)
                    }.onChange(of:index){i in withAnimation(still ? nil:.easeOut(duration:0.105)){proxy.scrollTo(i)}}.onChange(of:query){_ in proxy.scrollTo(0,anchor:.top)}
                }
            }
            HStack {
                Text("↑ ↓   Выбор").foregroundStyle(.secondary)
                Spacer()
                Label(focus.canWrite && matches.indices.contains(index) && matches[index].plain != nil ? (focus.target.length>0 ? "Заменить выделение":"Вставить"):"В буфер macOS",systemImage:"arrow.right").accessibilityHint("Свайп вправо или Return")
            }.font(.caption).padding(.horizontal,5)
        }.padding(14)
        .onChange(of:matches.map(\.id)){_ in index=0;pointer=NSEvent.mouseLocation}
        .onChange(of:memory.live?.id){_ in index=0;pointer=NSEvent.mouseLocation}
        .onDisappear{if entries==nil {memory.watchBoard(false)}}
        .onAppear {
            if entries==nil {memory.watchBoard(true)}
            pointer=NSEvent.mouseLocation
            searching=true
            Flyout.active?.confirm={
                if matches.indices.contains(index){choose(matches[index])}
            }
            Flyout.active?.moveSelection={step in
                pointer=NSEvent.mouseLocation
                let next=max(0,min(matches.count-1,index+step))
                guard next != index else{return}
                index=next
                if prefs.bool(forKey:"haptic"){NSHapticFeedbackManager.defaultPerformer.perform(.alignment,performanceTime:.now)}
            }
        }
    }
}

enum InputLanguage {
    static func language(_ source:TISInputSource)->String? {
        guard let ptr=TISGetInputSourceProperty(source,kTISPropertyInputSourceLanguages) else{return nil}
        return (Unmanaged<NSArray>.fromOpaque(ptr).takeUnretainedValue() as? [String])?.first
    }
    static var next:String {
        guard let source=TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else{return "en"}
        return language(source)=="en" ? "ru":"en"
    }
    static func select(_ lang:String){
        let query=[kTISPropertyInputSourceIsSelectCapable as String:true,kTISPropertyInputSourceCategory as String:kTISCategoryKeyboardInputSource as String] as CFDictionary
        if let sources=TISCreateInputSourceList(query,false)?.takeRetainedValue() as? [TISInputSource] {
            for source in sources where language(source)==lang {
                if TISSelectInputSource(source)==noErr {Quick.feedback("Раскладка · "+lang.uppercased());return}
            }
        }
        Quick.feedback("Добавь раскладку "+lang.uppercased()+" в macOS")
    }
}
