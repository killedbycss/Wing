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
    var inspecting=false
    func startDrag() {
        // Let the destination window receive the drop outside the flyout.
        surface?.orderOut(nil)
        DispatchQueue.main.async { [weak self] in self?.finishDrag() }
    }
    private func finishDrag() {
        guard !closing else{return}
        if NSEvent.pressedMouseButtons==0 {dismiss();return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.1){[weak self] in self?.finishDrag()}
    }
    var keyHandler:((NSEvent)->Bool)?
    var confirm:(()->Void)?
    private var vertical=false
    private var waitingForStart=true
    func scroll(_ event:NSEvent)->Bool {
        guard !closing else{return true}
        if inspecting {return false}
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
        if event.type == .keyDown && keyHandler?(event)==true {return}
        if event.type == .keyDown && event.keyCode==53 {dismiss();return}
        if !inspecting,event.type == .keyDown,let moveSelection,[125,126].contains(event.keyCode),event.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty {
            moveSelection(event.keyCode==125 ? 1:-1);return
        }
        super.sendEvent(event)
    }
    func dismiss(){
        guard !closing else{return}
        closing=true;moveSelection=nil;confirm=nil;keyHandler=nil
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
        show(Shelf(memory:memory,focus:focus),height:max(392,Shelf.height(memory.rows.count)),at:focus.anchor)
    }
}

struct Shell:ViewModifier {
    @Environment(\.colorSchemeContrast) var contrast
    @Environment(\.accessibilityReduceMotion) var still
    func body(content:Content)->some View {
        content.background(Color(white:0.075))
            .clipShape(RoundedRectangle(cornerRadius:21,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:21,style:.continuous).strokeBorder(.white.opacity(contrast == .increased ? 1:0.2)))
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
    @State var preview:BoardRecord?
    @State var editing:BoardRecord?
    @State var selected=[BoardRecord]()
    @State var batch=false
    @Environment(\.colorSchemeContrast) var contrast
    @AppStorage("confirmLeft") var left=false
    @State var listAnchor=""
    @State var gallery=false
    @State var filters=false
    @State var filter=""
    @State var collapsed=Set<String>()
    @State var index=0
    @State var lastID=""
    @State var query=""
    @FocusState var searching:Bool
    static func height(_ count:Int)->CGFloat {CGFloat(154+max(2,min(count,6))*50)}
    static func entries(_ current:String?,_ pins:[String],_ items:[String])->[String]{
        var seen=Set<String>()
        return ([current].compactMap{$0}+pins+items).filter{valid($0) && seen.insert($0).inserted}
    }
    var base:[BoardRecord] {
        (entries?.map{BoardRecord.string($0)} ?? memory.rows).filter{memory.search($0,query)}
    }
    var matches:[BoardRecord] {
        var list=base.filter{filter.isEmpty || $0.category==filter}
        if gallery {list=list.filter{$0.picture}}
        if query.isEmpty {list=list.filter{!collapsed.contains(memory.group($0))}}
        return list
    }
    var overlay:Bool {preview != nil || editing != nil || batch}
    func choose(_ value:BoardRecord,plain:Bool=false){
        guard !overlay else{return}
        Flyout.active?.dismiss()
        memory.select(plain ? value.plain.map{BoardRecord.string($0)} ?? value:value,focus:focus)
    }
    func toggle(_ r:BoardRecord) {
        if selected.contains(where:{$0.id==r.id}){selected.removeAll{$0.id==r.id}}
        else if r.reusable {selected.append(r)}
    }
    func keys(_ e:NSEvent)->Bool {
        if overlay {
            if e.keyCode==49 && e.isARepeat && preview != nil {return true}
            if e.keyCode==53 || (e.keyCode==49 && preview != nil) {preview=nil;editing=nil;batch=false;return true}
            return false
        }
        guard matches.indices.contains(index) else{return false}
        let r=matches[index]
        if e.keyCode==49 && (query.isEmpty || e.modifierFlags.contains(.option)) {
            if !e.isARepeat {preview=r};return true
        }
        if e.keyCode==36 && e.modifierFlags.contains(.shift){choose(r,plain:true);return true}
        if e.keyCode==36 && e.modifierFlags.contains(.command){toggle(r);return true}
        return false
    }
    @ViewBuilder func options(_ value:BoardRecord)->some View {
        Button("Быстрый просмотр"){preview=value}
        if value.reusable {Button(selected.contains{$0.id==value.id} ? "Убрать из выбора":"Выбрать для очереди"){toggle(value)}}
        if memory.pinned(value){Button("Имя и коллекция…"){editing=value}}
        if value.files.contains(where:{!FileManager.default.fileExists(atPath:$0.path)}) {
            Button("Найти оригинал…"){memory.repair(value)}
        }
    }
    func row(_ i:Int,_ value:BoardRecord)->some View {
        Button{choose(value)}label:{
            HStack(spacing:10) {
                BoardIcon(record:value).id(value.id).onDrag{value.provider()}
                if let n=selected.firstIndex(where:{$0.id==value.id}) {Text(String(n+1)).font(.caption.bold())}
                VStack(alignment:.leading,spacing:2){
                    Text(verbatim:memory.name(value)).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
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
            .overlay {
                if contrast == .increased && index==i {RoundedRectangle(cornerRadius:12).inset(by:3).stroke(.black,lineWidth:2)}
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
            options(value)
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
                if link.clean != nil {Button("Проверить метки…"){Flyout.active?.dismiss();CleanPreview.show(link,memory)}}
                Button(LinkOpener.preferBrowser(link) ? "Предпочитать приложение":"Предпочитать браузер"){LinkOpener.setBrowser(!LinkOpener.preferBrowser(link),for:link)}
                if let item=Reminder.invitation(text) {
                    Button("В расписание…"){Flyout.active?.dismiss();memory.incoming=item;(NSApp.delegate as? Wing)?.show()}
                }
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
    var list:some View {
        VStack(spacing:8){
            HStack{
                FlyoutHeader(icon:"doc.on.clipboard",title:"Буфер")
                if !selected.isEmpty {Button("Выбрано · "+String(selected.count)){batch=true}}
                if base.contains(where:{$0.picture}) || gallery {
                    Button{
                        if !gallery {
                            listAnchor=matches.indices.contains(index) ? matches[index].id:""
                            lastID=listAnchor
                        } else if matches.indices.contains(index) && base.contains(where:{$0.id==listAnchor && $0.picture}) {
                            lastID=matches[index].id
                        } else if !listAnchor.isEmpty {lastID=listAnchor}
                        gallery.toggle()
                    }label:{Image(systemName:gallery ? "list.bullet":"square.grid.2x2")}.help("Галерея")
                }
                Menu{
                    Button(filters ? "Скрыть фильтры":"Типы копий"){filters.toggle();filter=""}
                    if !memory.queue.isEmpty {Button("Очистить очередь"){memory.enqueue([])}}
                    ForEach(Array(Set(memory.rows.map{memory.group($0)})).filter{!$0.isEmpty}.sorted(),id:\.self){name in
                        Button((collapsed.contains(name) ? "Развернуть · ":"Свернуть · ")+name){
                            if !collapsed.insert(name).inserted {collapsed.remove(name)}
                        }
                    }
                } label:{Image(systemName:"ellipsis")}.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Фильтры и коллекции")
            }
            if filters {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack{
                        Button("Все"){filter=""}
                        ForEach(Array(Set(base.map(\.category))).sorted(),id:\.self){kind in
                            Button(kind+" · "+String(base.filter{$0.category==kind}.count)){filter=kind}
                                .opacity(filter.isEmpty || filter==kind ? 1:0.55)
                        }
                    }.controlSize(.small)
                }.frame(height:24)
            }
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("Найти фрагмент",text:$query).textFieldStyle(.plain).focused($searching)
                    .onSubmit {if matches.indices.contains(index){choose(matches[index])}}
                    .onChange(of:query){_ in pointer=NSEvent.mouseLocation;index=0}
                Text(String(matches.count)).monospacedDigit().foregroundStyle(.secondary)
            }.padding(.horizontal,10).frame(height:30).background(.white.opacity(0.08),in:Capsule())
            if matches.isEmpty {
                VStack(spacing:12){
                    Text(base.isEmpty && query.isEmpty ? "Скопируй текст, файл или изображение":"Нет совпадений").foregroundStyle(.secondary)
                    if memory.rows.isEmpty && query.isEmpty {Button("Попробовать на примере"){preview=BoardRecord.string("Пример Wing · 14:30")}}
                    else {Button("Показать всё"){query="";gallery=false;filter="";collapsed=[]}}
                }.frame(maxHeight:.infinity)
            } else {
                ScrollViewReader {proxy in
                    ScrollView {
                        if gallery {
                            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3)){
                                ForEach(Array(matches.enumerated()),id:\.offset){i,r in
                                    Button{index=i;preview=r}label:{
                                        BoardIcon(record:r).scaleEffect(2.5).frame(width:94,height:88)
                                            .background(.white.opacity(index==i ? 0.3:0.08),in:RoundedRectangle(cornerRadius:12))
                                    }.buttonStyle(.plain).id(i).onDrag{r.provider()}.contextMenu{options(r)}
                                }
                            }
                        } else {
                        LazyVStack(spacing:2) {
                            ForEach(Array(matches.enumerated()),id:\.offset){i,value in
                                row(i,value)
                            }
                        }.animation(still ? nil:.easeOut(duration:0.085),value:index)
                        }
                    }.onChange(of:index){i in withAnimation(still ? nil:.easeOut(duration:0.105)){proxy.scrollTo(i)}}.onChange(of:query){_ in proxy.scrollTo(0,anchor:.top)}
                    .onChange(of:gallery){_ in
                        let target=matches.firstIndex(where:{$0.id==lastID}) ?? 0
                        index=target
                        DispatchQueue.main.async {proxy.scrollTo(target,anchor:.center)}
                    }
                }
            }
            HStack {
                Text(left ? "← Свайп · ↩":"Свайп → · ↩").help("Пробел для просмотра").foregroundStyle(.secondary)
                Spacer()
                Label(focus.canWrite && matches.indices.contains(index) && matches[index].plain != nil ? (focus.target.length>0 ? "Заменить выделение":"Вставить"):"В буфер macOS",systemImage:left ? "arrow.left":"arrow.right").accessibilityHint(left ? "Свайп влево или Return":"Свайп вправо или Return")
            }.font(.caption).padding(.horizontal,5)
        }.padding(14)
    }
    var body:some View {
        ZStack {
            list.opacity(overlay ? 0:1).allowsHitTesting(!overlay).accessibilityHidden(overlay)
            if let preview {Inspector(record:preview,memory:memory){self.preview=nil}}
            if let editing {PinEditor(record:editing,memory:memory){self.editing=nil}}
            if batch {BatchView(values:$selected,memory:memory){batch=false}}
        }
        .onChange(of:overlay){Flyout.active?.inspecting=$0;searching = !$0}
        .onChange(of:index){i in if matches.indices.contains(i){Spoken.say(memory.name(matches[i])+", "+String(i+1)+" из "+String(matches.count))}}
        .onChange(of:matches.map(\.id)){ids in
            index=ids.firstIndex(of:lastID) ?? 0;pointer=NSEvent.mouseLocation
        }
        .onChange(of:index){i in if matches.indices.contains(i){lastID=matches[i].id}}
        .onChange(of:memory.live?.id){_ in index=0;pointer=NSEvent.mouseLocation}
        .onDisappear{if entries==nil {memory.watchBoard(false)}}
        .onAppear {
            if entries==nil {memory.watchBoard(true)}
            pointer=NSEvent.mouseLocation
            searching=true
            Flyout.active?.keyHandler=keys
            Flyout.active?.confirm={
                if matches.indices.contains(index){choose(matches[index])}
            }
            Flyout.active?.moveSelection={step in
                guard !overlay else{return}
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
