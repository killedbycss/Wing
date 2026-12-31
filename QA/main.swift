import SwiftUI
setbuf(stdout,nil)
func waitForUI(_ ready:()->Bool) {
    let limit=Date().addingTimeInterval(2)
    while !ready() && Date()<limit {
        RunLoop.main.run(until:Date().addingTimeInterval(0.02))
    }
}
let app = NSApplication.shared
app.appearance=NSAppearance(named:.aqua)
checkLinks()
let fixtureBoard=NSPasteboard.withUniqueName()
defer {fixtureBoard.releaseGlobally()}
let m=Memory(board:fixtureBoard)
prefs.register(defaults:["sensitivity":24.0,"tapGap":0.34,"reverse":true])
let w=Wheel(frame:NSRect(x:0,y:0,width:440,height:350))
w.spot=CGPoint(x:85,y:170)
w.configure(m,focus:Focus(editing:true,clip:Clip(text:"Привет ghbdtn"),element:AXUIElementCreateApplication(getpid()),inferred:true),settings:{})
let win=HUD(contentRect:w.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
win.contentView=w
func render(_ name:String,_ view:NSView) {
    view.layoutSubtreeIfNeeded()
    let rect=view.bounds
    let rep=view.bitmapImageRepForCachingDisplay(in:rect)!
    view.cacheDisplay(in:rect,to:rep)
    try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/"+name+".png"))
}
render("Wheel15",w)
w.event(.turn(-1))
precondition(w.index==0)
let pair=Wheel(frame:w.frame)
pair.configure(m,focus:Focus(clip:Clip(text:"https://example.org")),settings:{})
precondition(pair.rows.count==2 && pair.index==0)
let protected=Wheel(frame:w.frame)
protected.configure(m,focus:Focus(secure:true),settings:{})
precondition(protected.rows.isEmpty && protected.tools.isEmpty && protected.shelf==nil)
let view=NSHostingView(rootView:LessonView(lesson:m.lesson,done:{}))
win.contentView=view
win.setContentSize(NSSize(width:750,height:518))
m.lesson.changed=Date.timeIntervalSinceReferenceDate-0.3
render("Training15",view)
for code:UInt16 in [0,7,8,49] {
    let hit=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:code)!
    precondition(m.lesson.handle(hit))
}
precondition(m.lesson.lights.count==4)
precondition(KeyPreview.intensity(m.lesson.lights[7],at:m.lesson.lights[7]!+0.06,still:false)>0.98)
precondition(KeyPreview.intensity(m.lesson.lights[7],at:m.lesson.lights[7]!+0.4,still:false)==0)
precondition(KeyPreview.positions["Z"]==6 && KeyPreview.positions["option"]==58 && KeyPreview.positions[""]==49)
RunLoop.main.run(until:Date().addingTimeInterval(0.055))
view.rootView=LessonView(lesson:m.lesson,done:{})
view.displayIfNeeded()
render("Echo15",view)
precondition(!m.lesson.visible)
RunLoop.main.run(until:Date().addingTimeInterval(0.36))
precondition(m.lesson.lights.isEmpty)

func capture<V:View>(_ content:V,_ name:String){
 let dark=name.contains("Dark")
 let host=NSHostingView(rootView:content.frame(width:750,height:518).background(Color(nsColor:.windowBackgroundColor)).environment(\.colorScheme,dark ? .dark:.light))
 host.appearance=NSAppearance(named:dark ? .darkAqua:.aqua)
 win.appearance=host.appearance
 win.contentView=host
 win.setContentSize(NSSize(width:750,height:518))
 render(name,host)
}
capture(Welcome(lesson:m.lesson,done:{}),"Welcome15")
capture(Welcome(lesson:m.lesson,done:{},page:2),"Features15")
capture(ActionPage().padding(36),"Actions15")
capture(GesturePage(lesson:m.lesson,haptic:.constant(true),demo:{}),"Gesture15")
capture(Dashboard(memory:m,tab:2).settings,"Appearance15")
boardChecks(m)
checkRelease(m)
capture(Welcome(lesson:m.lesson,done:{},page:3),"AccessIntro17")
capture(Dashboard(memory:m,tab:3).settings,"Access17")
capture(DisplayOptions(),"Display17")
capture(PrivacyView(),"Privacy17")
capture(GlossaryView(),"Words17")
capture(Changes(before:"Hello, ghbdtn!",after:"Hello, привет!").frame(width:340,height:265).padding(18).modifier(Shell()),"Compare17")
m.refreshBoard()
capture(Dashboard(memory:m,tab:1).settings,"History16")
m.refreshBoard()
let mixedHeight=Shelf.height(m.rows.count)
let mixed=NSHostingView(rootView:Shelf(memory:m,focus:Focus()).frame(width:364,height:mixedHeight).modifier(Shell()))
win.contentView=mixed;win.setContentSize(NSSize(width:364,height:mixedHeight))
RunLoop.main.run(until:Date().addingTimeInterval(0.22))
precondition(m.rows.count==5 && mixed.bounds.height==mixedHeight)
render("Mixed16",mixed)
let fixture=scheduleChecks()
m.reminders=[fixture]
var week=fixture
week.repeatMode = .custom;week.days=[2,4];week.zone="Europe/Moscow"
capture(SchedulePage(memory:m,draft:week,expanded:true).padding(30),"Repeat17")
capture(Dashboard(memory:m,tab:5).settings,"Schedule16")
capture(SchedulePage(memory:m,draft:fixture).padding(34),"Edit16")
capture(VStack(spacing:26){
    NoticeCard(title:"Скопировано").fixedSize()
    NoticeCard(title:"Открыть в браузере",detail:"Скопировано · example.org",symbol:"globe",artwork:LinkOpener.icon(LinkOpener.browser),action:{}).frame(width:342)
    NoticeCard(title:"Войти в Zoom",detail:"10:00 · Командный созвон",symbol:"video",artwork:LinkOpener.icon(NSWorkspace.shared.urlForApplication(toOpen:URL(string:"zoommtg://zoom.us")!)),action:{}).frame(width:342)
}.frame(maxWidth:.infinity,maxHeight:.infinity),"NoticeDark16")
capture(Dashboard(memory:m,tab:3).settings,"Access15")
capture(Dashboard(memory:m,tab:4).settings,"Commands15")
capture(Dashboard(memory:m,tab:0).settings,"Settings15")
app.appearance=NSAppearance(named:.darkAqua)
capture(Dashboard(memory:m,tab:2).settings,"AppearanceDark15")
capture(Dashboard(memory:m,tab:0).settings,"SettingsDark15")
for (trigger,key,name) in [(1,0,"Control15"),(3,1,"Chord15"),(3,2,"ChordK15"),(2,0,"Menu15")] {
    prefs.register(defaults:["trigger":trigger,"hotKey":key])
    capture(LessonView(lesson:m.lesson,done:{}),name)
}
prefs.register(defaults:["trigger":0,"hotKey":0])
app.appearance=NSAppearance(named:.aqua)
let sampleSize=NSSize(width:440,height:350)
let invite=Clip(text:"Приглашение на встречу\nhttps://example.zoom.us/j/123456789?pwd=sample")
for f in [Focus(unknown:true),Focus(editing:true),Focus()] {
    let zoom=Wheel(frame:NSRect(origin:.zero,size:sampleSize))
    zoom.spot=w.spot
    zoom.configure(m,focus:f,copied:invite,settings:{})
    precondition(zoom.rows.count==3 && zoom.rows[zoom.root].symbol=="video.fill")
    precondition(zoom.rows[zoom.root].title=="Войти в Zoom")
    win.contentView=zoom
    win.setContentSize(sampleSize)
    render("Zoom16",zoom)
    if LinkOpener.system.handles(URL(string:"zoommtg://zoom.us")!) {precondition(zoom.rows[zoom.root].artwork != nil)}
    let browser=zoom.rows.firstIndex{$0.title=="В браузере"}!
    if LinkOpener.browser != nil {precondition(zoom.rows[browser].artwork != nil)}
    zoom.root=browser
    zoom.position=CGFloat(browser)
    render("Browser16",zoom)
}
for inferred in [true,false] {
    let inline=Wheel(frame:w.frame)
    inline.configure(m,focus:Focus(editing:true,clip:Clip(text:"Привет, как дела?"),inferred:inferred),copied:invite,settings:{})
    precondition(inline.rows.contains{$0.symbol=="character.bubble"} && !inline.rows.contains{$0.symbol=="video.fill"})
}
print("Field text has priority. Browser handler:",LinkOpener.browser?.lastPathComponent ?? "unknown")
if let image=Quick.code("https://example.org") {
    let card=NSHostingView(rootView:QRCard(image:image,host:"example.org").frame(width:364,height:406).modifier(Shell()))
    win.contentView=card
    win.setContentSize(NSSize(width:364,height:406))
    render("QR15",card)
} else {preconditionFailure("QR preview")}
let contact=Wheel(frame:w.frame)
contact.configure(m,focus:Focus(editing:true,element:AXUIElementCreateApplication(getpid())),copied:Clip(text:"test@example.org"),settings:{})
precondition(contact.rows[contact.root].symbol=="envelope")
let hidden=Wheel(frame:w.frame)
hidden.configure(m,focus:Focus(secure:true),copied:invite,settings:{})
precondition(hidden.rows.isEmpty)
win.contentView=view
win.setContentSize(NSSize(width:750,height:518))
RunLoop.main.run(until:Date().addingTimeInterval(0.35))
m.lesson.reset()
for _ in 1...2 {
    for flags:NSEvent.ModifierFlags in [.function,[]] {
        let fn=NSEvent.keyEvent(with:.flagsChanged,location:.zero,modifierFlags:flags,timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:63)!
        precondition(!m.lesson.handle(fn))
    }
}
precondition(!m.lesson.visible && !m.lesson.first)
print("Fn ignored")
m.lesson.invoke()
RunLoop.main.run(until:Date().addingTimeInterval(0.25))
precondition(m.lesson.visible)
render("Select15",view)
m.lesson.receive(.turn(1))
RunLoop.main.run(until:Date().addingTimeInterval(0.2))
render("Confirm15",view)
m.lesson.receive(.accept)
precondition(m.lesson.finished && m.lesson.sample=="hello")
RunLoop.main.run(until:Date().addingTimeInterval(0.22))
render("Complete15",view)
print("UI OK")
let field=Focus(editing:true,element:AXUIElementCreateApplication(getpid()))
let entries=[invite.text,"Встреча в 12:30","https://example.org/design","Проверить макеты в пятницу","hello@wing.example"] + (1...30).map{"Фрагмент "+String($0)}
let height=Shelf.height(entries.count)
let shelf=NSHostingView(rootView:Shelf(memory:m,focus:field,entries:entries).frame(width:364,height:height).modifier(Shell()))
win.contentView=shelf
win.setContentSize(NSSize(width:364,height:height))
RunLoop.main.run(until:Date().addingTimeInterval(0.35))
render("Shelf15",shelf)
let secure=Wheel(frame:w.frame)
secure.configure(m,focus:Focus(secure:true,element:field.element),settings:{})
precondition(secure.shelf==nil && secure.tools.isEmpty && secure.rows.isEmpty)
precondition(w.shelf != nil && w.tools.count==2)
print("Shelf OK")
let wing=Wing()
wing.installMenus()
precondition(app.mainMenu?.items.first?.submenu?.items.contains{$0.title=="Настройки…"}==true)
let probe=InputProbe()
probe.window.setFrameOrigin(NSPoint(x:-25000,y:-25000))
probe.window.orderBack(nil)
probe.window.makeFirstResponder(probe.text)
let editor=probe.text.currentEditor() as! NSTextView
editor.setSelectedRange(NSRange(location:6,length:0))
let original=probe.focus()!
precondition(original.clip?.text=="ghbdtn" && original.canWrite)
precondition(original.write(original.correction("ghbdtn"),to:original.range))
precondition(editor.string=="привет")
let fieldContent=probe.focus()!
fieldContent.replaceTranslation("hello")
precondition(editor.string=="hello")
editor.string="🙂 ghbdtn vbh\nrfr ltkf!  хвост"
let before="🙂 ghbdtn vbh\nrfr ltkf!  ".utf16.count
editor.setSelectedRange(NSRange(location:before,length:0))
let phrase=probe.focus()!
let corrected=phrase.automaticCorrection!
precondition(phrase.directCorrection(corrected))
precondition(editor.string=="🙂 привет мир\nкак дела!  хвост")
precondition(editor.selectedRange()==NSRange(location:before,length:0))
editor.string="one\ntwo\nthree"
editor.setSelectedRange(NSRange(location:2,length:0))
let all=probe.focus(whole:true)!
editor.string="one\ntwo\nchanged"
editor.setSelectedRange(NSRange(location:2,length:0))
precondition(!all.sameContext(probe.focus(whole:true)!))
precondition(!all.directCorrection("one\ntwo\nother"))
let fresh=probe.focus(whole:true)!
fresh.replaceTranslation("один\nдва")
precondition(editor.string=="один\nдва")
waitForUI{Notice.active?.kind == .hint}
precondition(Notice.active?.kind == .hint)
Notice.active?.primaryAction?()
precondition(editor.string=="one\ntwo\nchanged")
let restored=probe.focus(whole:true)!
restored.replaceTranslation("изменено")
waitForUI{Notice.active?.kind == .hint}
precondition(Notice.active?.kind == .hint)
editor.string="новый текст"
Notice.active?.primaryAction?()
precondition(editor.string=="новый текст")
Notice.dismiss()
print("Undo and rejection after editing OK")
editor.string="Статус — ready for review."
editor.setSelectedRange((editor.string as NSString).range(of:"ready for review"))
let selectedText=probe.focus()!
precondition(selectedText.permitsReplacement && selectedText.clip?.text=="ready for review")
selectedText.replaceTranslation("готово к проверке")
precondition(editor.string=="Статус — готово к проверке.")
let dock=wing.applicationDockMenu(app)!
precondition(dock.item(withTitle:"Сочетания клавиш…")?.keyEquivalent=="/")
precondition(Wing.Command.allCases.allSatisfy{dock.item(withTitle:$0.title) != nil})
prefs.set(true,forKey:"hideSuccess")
Quick.feedback("Раскладка · EN")
precondition(Notice.active==nil)
prefs.removeObject(forKey:"hideSuccess")
print("Selected fragment, Dock commands, silent layout OK")
probe.window.makeFirstResponder(probe.secret)
precondition(probe.focus()?.secure==true && probe.focus()?.clip==nil)
probe.window.orderOut(nil)
print("Native field and menu OK")
precondition(!Wing.Command.allCases.contains{$0.title.contains("Парол")})
let menu=app.mainMenu!.item(withTitle:"Команды")!.submenu!
precondition(Wing.Command.allCases.allSatisfy{menu.item(withTitle:$0.title) != nil})
let unknown=Wheel(frame:w.frame)
unknown.configure(m,focus:Focus(unknown:true),settings:{})
precondition(unknown.rows[unknown.root].symbol=="lock.open")
precondition(!unknown.rows.contains{$0.symbol=="character.bubble"})
let changed=Focus.fromValue("Встреча в пять",CFRange(location:14,length:0))
precondition(changed.clip?.text=="Встреча в пять")
print("Context checks passed")

let gesturePanel=Flyout(contentRect:w.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
let surface=GestureSurface(contentRect:w.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
surface.ownerPanel=gesturePanel
var moves=0
gesturePanel.moveSelection={moves += abs($0)}
let wheelEvent=CGEvent(scrollWheelEvent2Source:nil,units:.line,wheelCount:1,wheel1:1,wheel2:0,wheel3:0)!
surface.sendEvent(NSEvent(cgEvent:wheelEvent)!)
precondition(moves==1)
gesturePanel.inspecting=true
precondition(!gesturePanel.scroll(NSEvent(cgEvent:wheelEvent)!) && moves==1)
gesturePanel.inspecting=false
print("Off-panel selection and preview scrolling OK")
var confirms=0
gesturePanel.confirm={confirms+=1}
func swipeRight(_ panel:Flyout){
    let swipe=CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:2,wheel1:0,wheel2:-100,wheel3:0)!
    swipe.setIntegerValueField(.scrollWheelEventIsContinuous,value:1)
    swipe.setIntegerValueField(.scrollWheelEventScrollPhase,value:1)
    panel.sendEvent(NSEvent(cgEvent:swipe)!)
}
swipeRight(gesturePanel)
precondition(confirms==1)
gesturePanel.moveSelection=nil
swipeRight(gesturePanel)
precondition(confirms==2)
prefs.set(true,forKey:"confirmLeft")
let mirroredPanel=Flyout(contentRect:w.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
mirroredPanel.confirm={confirms+=1}
swipeRight(mirroredPanel)
precondition(confirms==2)
prefs.removeObject(forKey:"confirmLeft")
print("Shelf, translation and reversed swipe OK")
let freshPanel=Flyout(contentRect:w.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
freshPanel.confirm={confirms+=1}
let tail=CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:2,wheel1:0,wheel2:-100,wheel3:0)!
tail.setIntegerValueField(.scrollWheelEventIsContinuous,value:1)
tail.setIntegerValueField(.scrollWheelEventScrollPhase,value:2)
freshPanel.sendEvent(NSEvent(cgEvent:tail)!)
precondition(confirms==2)
swipeRight(freshPanel)
precondition(confirms==3)
print("No confirmation from opening gesture")
Notice.show("Скопировано")
guard let regular=Notice.active else{fatalError("notice missing")}
precondition(regular.panel.ignoresMouseEvents && regular.panel.frame.height>=44)
Notice.show("Открыть в браузере",detail:"Скопировано · example.org",kind:.copy){}
guard let action=Notice.active else{fatalError("action missing")}
precondition(action !== regular && !action.panel.ignoresMouseEvents)
precondition(action.panel.frame.height>=52 && action.panel.frame.width>=320)
Notice.dismiss(.hint)
precondition(Notice.active===action)
Notice.dismiss(.copy)
precondition(Notice.active==nil && action.panel.ignoresMouseEvents)
waitForUI{!action.panel.isVisible && !regular.panel.isVisible}
precondition(Notice.active==nil && !action.panel.isVisible && !regular.panel.isVisible)
print("Native notification sizing, replacement and dismissal OK")
m.refreshBoard()
let oldLive=m.live!
fixtureBoard.clearContents()
fixtureBoard.setString("New copy",forType:.string)
precondition(!m.select(oldLive))
precondition(fixtureBoard.string(forType:.string)=="New copy")
Notice.dismiss()
print("Stale clipboard selection rejected")
checkScan()

checkInteractions()

func checkClosedArchive(){
    let original=prefs.object(forKey:"sealedPins")
    let previous=prefs.object(forKey:"autoOpenWingArchive")
    defer {prefs.set(original,forKey:"sealedPins");prefs.set(previous,forKey:"autoOpenWingArchive")}
    let fixture=Data("closed-test".utf8)
    prefs.set(fixture,forKey:"sealedPins")
    prefs.set(false,forKey:"autoOpenWingArchive")
    let memory=Memory(board:fixtureBoard)
    memory.prepareArchive()
    precondition(memory.locked && memory.pins.isEmpty)
    precondition((try? memory.storePins(["blocked"])) == nil)
    memory.save()
    precondition(prefs.data(forKey:"sealedPins")==fixture)
    print("Closed archive stays unchanged without automatic unlock")
}
checkClosedArchive()
