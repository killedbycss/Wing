import SwiftUI


final class Wing:NSObject,NSApplicationDelegate {
    let shortcut=Shortcut()
    let memory = Memory()
    var win:NSWindow!
    var status:NSStatusItem!
    var localEvents:Any?
    var studying:Bool {win?.isKeyWindow==true && !prefs.bool(forKey:"intro07")}
    var panel:HUD?
    var probe:InputProbe?
    func applicationDidFinishLaunching(_ notification:Notification) {
        prefs.register(defaults:["tapGap":0.34,"haptic":true,"sensitivity":24.0,"reverse":true])
        memory.start()
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        if let url=Bundle.main.url(forResource:"MenuWing",withExtension:"svg"),let icon=NSImage(contentsOf:url) {
            icon.size=CGSize(width:23,height:23)
            icon.isTemplate=true
            status.button?.image=icon
            status.button?.setAccessibilityLabel("Wing")
        } else {status.button?.title="W"}
        installMenus()
        NSApp.servicesProvider=self
        shortcut.start()
        listen()
        observeLanguage()
        win=NSWindow(contentRect:NSRect(x:0,y:0,width:750,height:518),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        win.titlebarAppearsTransparent=true
        win.titleVisibility = .hidden
        win.isReleasedWhenClosed=false
        win.isMovableByWindowBackground=true
        win.title="Wing"
        win.contentView = NSHostingView(rootView:Dashboard(memory:memory,open:self.open))
        win.center()
        if !prefs.bool(forKey:"intro07") {show()}
    }
    @objc func show(){NSApp.activate(ignoringOtherApps:true);win.makeKeyAndOrderFront(nil)}
    @objc func quit(){NSApp.terminate(nil)}
    func applicationWillTerminate(_ notification:Notification){worker.sync{}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
    @objc func toggle(){
        if !prefs.bool(forKey:"intro07") && win.isVisible && NSApp.isActive {memory.lesson.invoke()}
        else {open(false)}
    }
    var pending:UUID?
    func open(_ demo:Bool) { invoke(demo,quick:false) }
    func invoke(_ demo:Bool,quick:Bool) {
        if let active=Flyout.active {active.dismiss();return}
        LanguageTool.prompt?.orderOut(nil)
        if pending != nil {pending=nil;return}
        if panel?.isVisible==true {panel?.orderOut(nil);return}
        if demo {present(true,Focus());return}
        let token=UUID(),pid=NSWorkspace.shared.frontmostApplication?.processIdentifier
        if pid==getpid(){
            resolve(Focus.read(beforeCaret:true),quick:quick)
            return
        }
        pending=token
        DispatchQueue.global(qos:.userInitiated).async {
            let focus=Focus.read(beforeCaret:true)
            DispatchQueue.main.async {
                guard self.pending==token else{return}
                self.pending=nil
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else{return}
                self.resolve(focus,quick:quick)
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+1.6){
            if self.pending==token {self.pending=nil;Quick.feedback("Редактор не ответил")}
        }
    }
    func resolve(_ focus:Focus,quick:Bool){
        if quick,!prefs.bool(forKey:"disableQuick"),focus.canWrite,let c=focus.clip,c.url==nil,
           Quick.likelyMistake(focus.inferred ? Focus.word(c.text):c.text) {
            focus.correct(c.text,memory)
            return
        }
        present(false,focus)
    }
    func present(_ demo:Bool,_ focus:Focus) {
        if panel?.isVisible==true {panel?.orderOut(nil);return}
        memory.practice=""
        let point = NSEvent.mouseLocation
        guard let screen=NSScreen.screens.first(where:{$0.frame.contains(point)}) else {return}
        let p = HUD(contentRect:screen.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.isFloatingPanel=true;p.hidesOnDeactivate=false;p.level = .popUpMenu
        p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        p.isOpaque=false;p.backgroundColor = NSColor.black.withAlphaComponent(0.012);p.hasShadow=false
        p.isReleasedWhenClosed=false
        p.setFrame(screen.frame,display:false)
        let w = Wheel(frame:NSRect(origin:.zero,size:screen.frame.size))
        w.spot = NSPoint(x:point.x-screen.frame.minX,y:point.y-screen.frame.minY)
        w.configure(memory,demo:demo,focus:focus,settings:focus.unknown ? self.showAccess:self.show)
        p.contentView=w
        panel=p
        p.makeKeyAndOrderFront(nil)
        p.makeFirstResponder(w)
    }
}
