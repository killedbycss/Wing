import SwiftUI

// Resolve the same handler we hand the URL to. Universal Links can choose
// an app only at launch, so never substitute an unrelated app's artwork.
extension LinkOpener {
    static var browser: URL? {
        NSWorkspace.shared.urlForApplication(toOpen: URL(string:"https://example.org")!)
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.Safari")
    }

    static func icon(_ handler: URL?) -> NSImage? {
        guard let handler else { return nil }
        return NSWorkspace.shared.icon(forFile:handler.path)
    }

    static func artwork(for plan: Destination) -> NSImage? {
        switch plan {
        case .application(let url): return icon(NSWorkspace.shared.urlForApplication(toOpen:url))
        case .browser: return icon(browser)
        case .universal(let url):
            let handler=NSWorkspace.shared.urlForApplication(toOpen:url)
            return handler == browser ? nil : icon(handler)
        }
    }
}

struct NoticeCard: View {
    let title: String
    var detail: String? = nil
    var symbol="checkmark"
    var artwork: NSImage? = nil
    var action: (() -> Void)? = nil
    var clock:NoticeClock?=nil
    var extras:[NoticeExtra]=[]
    var dismiss: () -> Void = {}
    var hover: (Bool) -> Void = {_ in}
    var face: some View {
        HStack(spacing:11) {
            if let artwork {
                Image(nsImage:artwork).resizable().scaledToFit().frame(width:36,height:36)
            } else {
                Image(systemName:symbol).font(.system(size:14,weight:.semibold))
                    .foregroundStyle(.black).frame(width:28,height:28).background(.white,in:Circle())
            }
            VStack(alignment:.leading,spacing:3) {
                if let detail {
                    Text(verbatim:detail).font(.system(size:12,weight:.medium)).foregroundStyle(Color(white:0.77))
                        .lineLimit(1).truncationMode(.middle)
                }
                Text(verbatim:title).font(.system(size:14,weight:.semibold)).foregroundStyle(.white)
                    .lineLimit(2).fixedSize(horizontal:false,vertical:true)
            }
            if action != nil {
                Spacer(minLength:0)
                Image(systemName:"arrow.up.right").font(.system(size:12,weight:.bold)).foregroundStyle(.white)
            }
        }.contentShape(Rectangle())
    }

    var body:some View {
        HStack(spacing:12) {
            if let action {
                Button(action:action){face}.buttonStyle(.plain)
                if !extras.isEmpty {
                    Menu {ForEach(extras.indices,id:\.self){i in Button(extras[i].title){dismiss();extras[i].run()}}} label:{Image(systemName:"ellipsis.circle")}
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Ещё")
                }
                Divider().frame(height:22)
                Button(action:dismiss){
                    Image(systemName:"xmark").font(.system(size:11,weight:.bold))
                        .foregroundStyle(.white).frame(width:24,height:24).background(.white.opacity(0.12),in:Circle())
                }.buttonStyle(.plain).overlay{if let clock {Countdown(clock:clock)}}.accessibilityLabel("Закрыть")
            } else {face}
        }.padding(.leading,13).padding(.trailing,action == nil ? 18:13)
        .padding(.vertical,11)
        .background(Color(white:0.105),in:RoundedRectangle(cornerRadius:19,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:19,style:.continuous).strokeBorder(.white.opacity(0.32),lineWidth:1))
        .environment(\.colorScheme,.dark).onHover(perform:hover)
    }
}

final class Notice {
    enum Kind {case feedback, copy, hint, meeting}
    static var active: Notice?
    let clock=NoticeClock()
    var hovered=false
    private var timer: Timer?
    private(set) var primaryAction:(()->Void)?
    let kind: Kind
    let panel: NSPanel
    init(_ kind: Kind) {
        self.kind=kind
        panel=NSPanel(contentRect:.zero,styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false
        panel.isOpaque=false
        panel.backgroundColor = .clear
        panel.hasShadow=true
        panel.level = .popUpMenu
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
    }
    static func dismiss(_ kind: Kind? = nil) {
        guard let old=active, kind==nil || old.kind==kind else{return}
        active=nil
        old.timer?.invalidate()
        old.primaryAction=nil
        old.panel.ignoresMouseEvents=true
        old.fade(out:true)
    }
    func fade(out:Bool) {
        let p=panel
        let target=p.frame
        let reduce=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let raised=target.offsetBy(dx:0,dy:reduce ? 0:6)
        if !out {
            p.alphaValue=0
            p.setFrame(raised,display:false)
            p.orderFrontRegardless()
        }
        // A dismissal can interrupt the entrance before AppKit commits it.
        // Each notice owns its panel, so a late callback cannot hide the next one.
        func retire() {
            guard out,p.contentView != nil else{return}
            p.orderOut(nil)
            p.contentView=nil
        }
        if out {DispatchQueue.main.asyncAfter(deadline:.now()+0.24){retire()}}
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration=reduce ? 0.08:(out ? 0.15:0.21)
            ctx.timingFunction=CAMediaTimingFunction(name:.easeOut)
            p.animator().alphaValue=out ? 0:1
            p.animator().setFrame(out ? raised:target,display:true)
        } completionHandler: {
            retire()
        }
    }

    static func show(_ title:String, detail:String?=nil, symbol:String="checkmark", artwork:NSImage?=nil,
                     kind:Kind = .feedback, point:CGPoint=NSEvent.mouseLocation, extras:[NoticeExtra]=[],action:(()->Void)?=nil) {
        guard !WingPrivacy.paused,kind == .feedback || !WingPrivacy.blocked(2) else{return}
        if active?.kind == .meeting && (kind == .copy || kind == .hint) {return}
        guard let f=(NSScreen.screens.first{$0.frame.contains(point)} ?? NSScreen.main)?.visibleFrame else{return}
        dismiss()
        let notice=Notice(kind)
        active=notice
        let click:(()->Void)?=action.map { perform in
            { [weak notice] in
                guard let notice,active === notice else{return}
                dismiss()
                perform()
            }
        }
        notice.primaryAction=click
        let card=NoticeCard(title:title,detail:detail,symbol:symbol,artwork:artwork,action:notice.primaryAction,clock:notice.clock,extras:extras,
                            dismiss:{[weak notice] in if active === notice {dismiss()}},
                            hover:{[weak notice] in notice?.hovered=$0})
        let w=min(f.width-32,action==nil ? min(462,ceil((title as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:14,weight:.semibold)]).width)+78):342)
        let host=NSHostingView(rootView:card.frame(width:w))
        let h=ceil(host.fittingSize.height)
        notice.panel.contentView=host
        notice.panel.ignoresMouseEvents=action==nil
        let corner=prefs.integer(forKey:"noticeCorner")
        let x=action==nil ? f.midX-w/2:corner%2==1 ? f.minX+18:f.maxX-w-18
        let y=action==nil ? f.minY+48:corner>1 ? f.minY+18:f.maxY-h-18
        notice.panel.setFrame(CGRect(x:x,y:y,width:w,height:h),display:true)
        notice.fade(out:false)
        let count=CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
        var remaining:Double = kind == .meeting ? 45 : (action==nil ? 2:5)
        let duration=remaining
        var lastTick=ProcessInfo.processInfo.systemUptime
        let timer=Timer(timeInterval:0.12,repeats:true){ [weak notice] timer in
            guard let notice,active === notice else{timer.invalidate();return}
            if kind == .copy && (prefs.bool(forKey:"muteCopy") ||
                CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown) != count) {
                dismiss();return
            }
            let now=ProcessInfo.processInfo.systemUptime
            if !notice.hovered || action==nil {remaining-=now-lastTick}
            lastTick=now
            notice.clock.progress=max(0,remaining/duration)
            if remaining<=0 {dismiss()}
        }
        RunLoop.main.add(timer,forMode:.common)
        notice.timer=timer
    }
}
