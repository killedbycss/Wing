import SwiftUI
let app = NSApplication.shared
let m=Memory()
prefs.register(defaults:["sensitivity":24.0,"tapGap":0.34,"reverse":true])
let w=Wheel(frame:NSRect(x:0,y:0,width:440,height:350))
w.spot=CGPoint(x:85,y:170)
w.configure(m,demo:false,focus:Focus(editing:true,clip:Clip(text:"Привет ghbdtn"),element:AXUIElementCreateApplication(getpid()),inferred:true),settings:{})
let win=HUD(contentRect:w.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
win.contentView=w
func render(_ name:String,_ view:NSView) {
    view.layoutSubtreeIfNeeded()
    let rect=view.bounds
    let rep=view.bitmapImageRepForCachingDisplay(in:rect)!
    view.cacheDisplay(in:rect,to:rep)
    try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/"+name+".png"))
}
render("Scroll10",w)
w.event(.turn(-1))
precondition(w.index==0)
let pair=Wheel(frame:w.frame)
pair.configure(m,demo:false,focus:Focus(clip:Clip(text:"https://example.org")),settings:{})
precondition(pair.rows.count==2 && pair.index==0)
let protected=Wheel(frame:w.frame)
protected.configure(m,demo:false,focus:Focus(secure:true),settings:{})
precondition(protected.rows.count==1 && protected.rows[0].title=="Автозаполнение")
let view=NSHostingView(rootView:LessonView(lesson:m.lesson,done:{}))
win.contentView=view
win.setContentSize(NSSize(width:750,height:518))
render("Intro10",view)

func capture<V:View>(_ content:V,_ name:String){
 let host=NSHostingView(rootView:content.frame(width:750,height:518).background(Color(nsColor:.windowBackgroundColor)))
 win.contentView=host
 win.setContentSize(NSSize(width:750,height:518))
 render(name,host)
}
capture(ActionPage().padding(36),"Actions10")
capture(GesturePage(lesson:m.lesson,haptic:.constant(true),demo:{},result:""),"Gesture10")
win.contentView=view
win.setContentSize(NSSize(width:750,height:518))
RunLoop.main.run(until:Date().addingTimeInterval(0.35))
m.lesson.reset()
m.lesson.invoke()
RunLoop.main.run(until:Date().addingTimeInterval(0.25))
precondition(m.lesson.visible)
render("Practice10",view)
m.lesson.receive(.turn(-1))
m.lesson.receive(.accept)
precondition(m.lesson.finished && m.lesson.sample=="привет")
m.lesson.practiceMenu()
RunLoop.main.run(until:Date().addingTimeInterval(0.2))
render("TranslationPractice",view)
m.lesson.receive(.turn(1))
m.lesson.receive(.accept)
precondition(m.lesson.finished && m.lesson.sample=="hello")
print("UI OK")
let field=Focus(editing:true,element:AXUIElementCreateApplication(getpid()))
let entries=["Встреча в 12:30","https://example.org/design","Проверить макеты в пятницу","hello@wing.example"] + (1...30).map{"Фрагмент "+String($0)}
let height=Shelf.height(entries.count)
let shelf=NSHostingView(rootView:Shelf(memory:m,focus:field,entries:entries).frame(width:364,height:height).modifier(Shell()))
win.contentView=shelf
win.setContentSize(NSSize(width:364,height:height))
RunLoop.main.run(until:Date().addingTimeInterval(0.35))
render("Shelf10",shelf)
let secure=Wheel(frame:w.frame)
secure.configure(m,demo:false,focus:Focus(secure:true,element:field.element),settings:{})
precondition(secure.rows[secure.root].title=="Автозаполнение")
precondition(secure.shelf==nil && secure.tools.count==1 && secure.rows.count==1)
precondition(w.shelf != nil && w.tools.count==3)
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
editor.string="one\ntwo\nthree"
editor.setSelectedRange(NSRange(location:2,length:0))
let all=probe.focus(whole:true)!
editor.string="one\ntwo\nchanged"
editor.setSelectedRange(NSRange(location:2,length:0))
precondition(!all.sameContext(probe.focus(whole:true)!))
let fresh=probe.focus(whole:true)!
fresh.replaceTranslation("один\nдва")
precondition(editor.string=="один\nдва")
probe.window.makeFirstResponder(probe.secret)
precondition(probe.focus()?.secure==true && probe.focus()?.clip==nil)
probe.window.orderOut(nil)
print("Native field and menu OK")
let menu=app.mainMenu!.item(withTitle:"Команды")!.submenu!
precondition(Wing.Command.allCases.allSatisfy{menu.item(withTitle:$0.title) != nil})
let unknown=Wheel(frame:w.frame)
unknown.configure(m,demo:false,focus:Focus(unknown:true),settings:{})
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
print("Off-panel selection OK")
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
print("Shelf and translation swipe OK")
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
