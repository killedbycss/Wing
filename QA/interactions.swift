import SwiftUI

// Only the render executable's test domain and a uniquely named pasteboard are used.
func checkInteractions(){
    let keys=["exceptions","presentation","capture","offerZoom","offerShelf","largeMenu","wingLeft","browserDomains","reminderLog"]
    let defaults=keys.map{($0,prefs.object(forKey:$0))}
    defer {for (k,v) in defaults {prefs.set(v,forKey:k)}}
    let board=NSPasteboard.withUniqueName()
    defer {board.releaseGlobally()}
    let memory=Memory(board:board)
    func put(_ value:String) {
        board.clearContents()
        precondition(board.setString(value,forType:.string))
    }
    prefs.set(["qa.disabled":5],forKey:"exceptions")
    precondition(WingPrivacy.blocked(1,id:"qa.disabled") && WingPrivacy.blocked(4,id:"qa.disabled"))
    precondition(!WingPrivacy.blocked(2,id:"qa.disabled") && !WingPrivacy.blocked(4,id:"qa.other"))
    prefs.set(true,forKey:"capture")
    prefs.set(false,forKey:"offerZoom")
    prefs.set(false,forKey:"offerShelf")
    prefs.set(true,forKey:"presentation")
    put("screen sharing")
    memory.poll()
    Notice.show("test")
    precondition(memory.items.isEmpty && Notice.active==nil)
    prefs.set(false,forKey:"presentation")
    prefs.set(false,forKey:"capture")
    let a=Clip(text:"https://example.org/one")
    LinkOpener.setBrowser(true,for:a)
    precondition(LinkOpener.preferBrowser(Clip(text:"https://example.org/two")))
    precondition(!LinkOpener.preferBrowser(Clip(text:"https://a.example.org/two")))
    LinkOpener.setBrowser(false,for:a)
    precondition(!LinkOpener.preferBrowser(a))
    print("Privacy flags, paused history and exact link host OK")

    let probe=InputProbe()
    probe.window.setFrameOrigin(NSPoint(x:-25000,y:-25000))
    probe.window.orderBack(nil)
    probe.window.makeFirstResponder(probe.text)
    let editor=probe.text.currentEditor() as! NSTextView
    for stale in [false,true] {
        put("first")
        memory.refreshBoard()
        editor.string="before "
        editor.setSelectedRange(NSRange(location:7,length:0))
        precondition(memory.select(.string("second"),focus:probe.focus()!))
        precondition(editor.string=="before second" && board.string(forType:.string)=="second")
        precondition(Notice.active?.kind == .hint)
        if stale {put("third")}
        Notice.active?.primaryAction?()
        precondition(board.string(forType:.string)==(stale ? "third":"first"))
        Notice.dismiss()
    }
    probe.window.orderOut(nil)
    print("Temporary paste, restore, rejection after new copy OK")

    var item=Reminder(name:"Meeting",address:"https://example.org",start:Date().addingTimeInterval(3600))
    item.repeatMode = .daily
    let snooze="snooze."+item.id.uuidString
    defer {prefs.removeObject(forKey:snooze)}
    let now=Date()
    let regular=item.next(after:now)
    memory.reminders=[item]
    prefs.set(now.addingTimeInterval(120),forKey:snooze)
    memory.checkSchedule(now:now.addingTimeInterval(110))
    precondition(Notice.active==nil)
    memory.checkSchedule(now:now.addingTimeInterval(121))
    precondition(Notice.active?.kind == .meeting && prefs.object(forKey:snooze)==nil)
    Notice.dismiss()
    memory.checkSchedule(now:now.addingTimeInterval(130))
    precondition(Notice.active==nil && memory.reminders[0].next(after:now)==regular)
    print("Snooze fires once without moving recurrence OK")

    let wheel=Wheel(frame:NSRect(x:0,y:0,width:810,height:360))
    let window=HUD(contentRect:wheel.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    window.contentView=wheel
    wheel.spot=CGPoint(x:410,y:180)
    wheel.configure(memory,focus:Focus(clip:a),settings:{})
    prefs.set(false,forKey:"wingLeft")
    prefs.set(false,forKey:"largeMenu")
    render("Standard17",wheel)
    let right=wheel.hits[0]!
    precondition(right.minX>wheel.hub.x)
    prefs.set(true,forKey:"wingLeft")
    prefs.set(true,forKey:"largeMenu")
    render("Mirrored17",wheel)
    let left=wheel.hits[0]!
    precondition(left.maxX<wheel.hub.x && left.height>right.height && left.width>right.width)
    prefs.set(false,forKey:"wingLeft")
    wheel.spot.x=790
    render("Edge17",wheel)
    precondition(wheel.hits[0]!.maxX<wheel.hub.x)
    print("Large menu hit areas, left opening and edge mirroring OK")
}
