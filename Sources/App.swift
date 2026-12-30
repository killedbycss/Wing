import SwiftUI


final class Wing:NSObject,NSApplicationDelegate {
    let shortcut=Shortcut()
    let memory = Memory()
    var win:NSWindow!
    var status:NSStatusItem!
    var localEvents:Any?
    var silenceLanguageUntil = 0.0
    var fnActive:Bool {
        CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn) ||
            CGEventSource.keyState(.combinedSessionState,key:63)
    }
    var studying:Bool {win?.isKeyWindow==true && (memory.lesson.practicing || !prefs.bool(forKey:"intro07"))}
    var panel:HUD?
    var probe:InputProbe?
    func applicationDidFinishLaunching(_ notification:Notification) {
        if !prefs.bool(forKey:"quiet18") {
            for (key,value) in ["quiet18":true,"muteCopy":true,"hideSuccess":true,"offerTranslate":false,"silentUndo":true] {prefs.set(value,forKey:key)}
        }
        prefs.register(defaults:["offerZoom":true,"tapGap":0.34,"haptic":true,"sensitivity":24.0,"reverse":true])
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
        win.contentView = NSHostingView(rootView:Dashboard(memory:memory))
        win.center()
        if !prefs.bool(forKey:"intro07") || (!AXIsProcessTrusted() && !prefs.bool(forKey:"accessIntro17")) {
            prefs.set(true,forKey:"accessIntro17");show()
        }
    }
    @objc func show(){NSApp.activate(ignoringOtherApps:true);win.makeKeyAndOrderFront(nil)}
    @objc func quit(){NSApp.terminate(nil)}
    func applicationWillTerminate(_ notification:Notification){worker.sync{}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
    @objc func toggle(){
        guard !fnActive,!WingPrivacy.blocked(4) else{return}
        if studying {
            guard memory.lesson.practicing else{return}
            memory.lesson.pressed=true
            DispatchQueue.main.asyncAfter(deadline:.now()+0.16){self.memory.lesson.pressed=false}
            memory.lesson.invoke()
        }
        else {open()}
    }
    var pending:UUID?
    func open() { invoke(quick:false) }
    func invoke(quick:Bool) {
        guard !fnActive,!WingPrivacy.blocked(4) else{return}
        if let active=Flyout.active {active.dismiss();return}
        Notice.dismiss()
        if pending != nil {pending=nil;return}
        if panel?.isVisible==true {panel?.orderOut(nil);return}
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
            if self.pending==token {self.pending=nil;WingPrivacy.error(.editor);Quick.feedback("Редактор не ответил")}
        }
    }
    func resolve(_ focus:Focus,quick:Bool){
        guard !focus.secure else{return}
        let copied = focus.clip == nil ? memory.current():nil
        let invitation = focus.clip?.webLink ?? copied?.webLink
        if invitation==nil,quick,!prefs.bool(forKey:"disableQuick"),focus.canWrite,let c=focus.clip,
           let prepared=focus.automaticCorrection {
            focus.correct(c.text,memory,prepared:prepared)
            return
        }
        present(focus,copied:copied)
    }
    func present(_ focus:Focus,copied:Clip?) {
        if panel?.isVisible==true {panel?.orderOut(nil);return}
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
        w.configure(memory,focus:focus,copied:copied,settings:focus.unknown ? self.showAccess:self.show)
        guard !w.rows.isEmpty else{return}
        p.contentView=w
        panel=p
        p.makeKeyAndOrderFront(nil)
        p.makeFirstResponder(w);w.announce()
    }
}
