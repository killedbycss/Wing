import AppKit
import SwiftUI
import CryptoKit

let prefs = UserDefaults.standard
let legacyURL = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Wing/History.json")
let archiveURL=legacyURL.deletingLastPathComponent().appendingPathComponent("History.wing")
let worker = DispatchQueue(label:"wing.history",qos:.utility)

final class Memory:ObservableObject {
    @Published var items = [Clip]()
    @Published var message = ""
    @Published var pins=[String]()
    private var key:SymmetricKey?
    @Published private(set) var locked=false
    private var interactive=false
    func storageKey()throws->SymmetricKey {
        if let key {return key}
        let existing=prefs.data(forKey:"sealedPins") != nil || FileManager.default.fileExists(atPath:archiveURL.path)
        let newKey=try Vault.key(create:!existing,interactive:interactive)
        key=newKey
        return newKey
    }
    func storePins(_ values:[String])throws {
        guard !locked else{throw CocoaError(.fileReadNoPermission)}
        let data=try Vault.seal(JSONEncoder().encode(values),storageKey(),"pins")
        prefs.set(data,forKey:"sealedPins")
        prefs.removeObject(forKey:"pins")
        pins=values
    }
    let shortcut = "Wing"
    let lesson=Lesson()
    private var copiedAt = -100.0
    var recentCopy:Bool {change != NSPasteboard.general.changeCount || ProcessInfo.processInfo.systemUptime-copiedAt<30}
    var change = NSPasteboard.general.changeCount
    var watcher = DeletionWatch()
    // The fragment belongs only to the TextEdit field that lost it.
    // It never enters the clipboard history, export, or archive.
    struct Removal {
        let field:AXUIElement
        let location:Int
        let count:Int
        let text:String
        let deadline:TimeInterval
        func matches(_ focus:Focus,at now:TimeInterval)->Bool {
            guard now<deadline,focus.canWrite,let element=focus.element,
                  CFEqual(field,element),focus.target.length==0,
                  focus.target.location==location else{return false}
            return true
        }
    }
    var removal:Removal?
    func removedText(in focus:Focus)->Removal? {
        guard prefs.bool(forKey:"deletions"),let removal,
              removal.matches(focus,at:ProcessInfo.processInfo.systemUptime) else{return nil}
        var length:CFTypeRef?
        guard AXUIElementCopyAttributeValue(removal.field,kAXNumberOfCharactersAttribute as CFString,&length) == .success,
              length as? Int == removal.count else{return nil}
        return removal
    }
    var timer: Timer?
    func unlock(){
        interactive=true
        defer {interactive=false}
        restore()
    }
    private func restore() {
        let recent=items
        locked=false
        message=""
        let fm=FileManager.default
        do {
            if let data=prefs.data(forKey:"sealedPins"){
                pins=try JSONDecoder().decode([String].self,from:Vault.open(data,storageKey(),"pins"))
            } else if let legacy=prefs.stringArray(forKey:"pins"){
                try storePins(legacy)
            }
            if prefs.bool(forKey:"persist") {
                if fm.fileExists(atPath:archiveURL.path) {
                    let data=try Vault.open(Data(contentsOf:archiveURL),storageKey(),"history")
                    items=try JSONDecoder().decode([Clip].self,from:data)
                } else if fm.fileExists(atPath:legacyURL.path) {
                    let data=try Data(contentsOf:legacyURL)
                    items=try JSONDecoder().decode([Clip].self,from:data)
                    try archive(archiveURL,data:data,key:storageKey())
                    try fm.removeItem(at:legacyURL)
                }
            }
            for clip in recent.reversed() {insert(clip,into:&items)}
        } catch {
            locked=true
            message="Архив закрыт. Доступ можно разрешить вручную."
            Quick.feedback("Хранилище Wing недоступно")
        }
    }
    func start(){
        restore()
        timer = Timer.scheduledTimer(withTimeInterval:0.4,repeats:true) { [weak self] _ in self?.poll() }
        timer?.tolerance = 0.08
    }
    func poll() {
        let pb = NSPasteboard.general
        if change != pb.changeCount {
            copiedAt=ProcessInfo.processInfo.systemUptime
            change = pb.changeCount
            LanguageTool.prompt?.orderOut(nil)
            handleCopy(pb)
        }
        if prefs.bool(forKey:"deletions") {
            let pending=watcher.pending
            let now=ProcessInfo.processInfo.systemUptime
            if let text=watcher.sample(),let (field,selection,count,_)=pending {
                removal=Removal(field:field,location:selection.location,count:count-selection.length,text:text,deadline:now+600)
            } else if let removal,now>=removal.deadline {self.removal=nil}
        } else if removal != nil || watcher.pending != nil {removal=nil;watcher=DeletionWatch()}
    }
    // Automatic URL suggestions need only the system URL representation.
    // Plain text stays opt-in for background inspection.
    private func handleCopy(_ pb:NSPasteboard) {
        let capture=prefs.bool(forKey:"capture")
        let offer=prefs.bool(forKey:"offerShelf")
        let zoom=prefs.bool(forKey:"offerZoom")
        guard capture || offer || zoom,Self.readable(pb),
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.Passwords" else{return}
        let plain=(capture || offer) ? Self.clip(from:pb):nil
        if capture,let plain {add(plain)}
        guard Flyout.active==nil,let app=NSApp.delegate as? Wing,
              app.panel?.isVisible != true,!app.studying else{return}
        let generation=change
        let link=zoom ? (plain?.zoomInvite ?? Self.urlInvite(from:pb)):nil
        if let link,let url=link.url,let action=Wheel.application(link,url) {
            LanguageTool.suggest(action.title,"video.fill",NSEvent.mouseLocation){
                guard pb.changeCount==generation else{return}
                action.run()
            }
        } else if offer,plain != nil {
            LanguageTool.suggest("Открыть буфер","doc.on.clipboard",NSEvent.mouseLocation){[weak self] in
                guard let self,pb.changeCount==generation else{return}
                Flyout.history(self,Focus.read(beforeCaret:true))
            }
        }
    }
    static func urlInvite(from pb:NSPasteboard)->Clip? {
        guard readable(pb),pb.types?.contains(.URL)==true,
              let s=pb.string(forType:.URL),valid(s) else{return nil}
        return Clip(text:s).zoomInvite
    }
    static func readable(_ pb:NSPasteboard)->Bool {
        !(pb.types ?? []).contains(where: {
            let s = $0.rawValue.lowercased()
            return ["concealed","transient","autogenerated","1password","password-manager"].contains(where:s.contains)
        })
    }
    func current()->Clip? {Self.clip(from:.general)}
    static func clip(from pb:NSPasteboard)->Clip? {
        guard Self.readable(pb),let s = pb.string(forType:.string) ?? pb.string(forType:.URL),valid(s) else {
            return nil
        }
        let clip=Clip(text:s)
        if clip.webLink==nil,let url=pb.string(forType:.URL),valid(url) {
            let link=Clip(text:url)
            if link.url != nil {return link}
        }
        return clip
    }
    func read() {
        guard let clip=current() else {message="Нужен текст или ссылка до 32 КБ.";return}
        change=NSPasteboard.general.changeCount
        add(clip)
    }
    func add(_ c:Clip) {
        message = ""
        insert(c,into:&items)
        if prefs.bool(forKey:"persist") {save()}
    }
    func save() {
        guard !locked else{return}
        let enabled=prefs.bool(forKey:"persist")
        if !enabled {
            worker.async {
                for url in [legacyURL,archiveURL] where FileManager.default.fileExists(atPath:url.path){
                    do {try FileManager.default.removeItem(at:url)}
                    catch {DispatchQueue.main.async {Quick.feedback("Архив не удалён")}}
                }
            }
            return
        }
        guard !locked,let key=try? storageKey() else{Quick.feedback("Архив недоступен");return}
        let list=items
        worker.async {
            do {try archive(archiveURL,data:JSONEncoder().encode(list),key:key)}
            catch { DispatchQueue.main.async {self.message="Не удалось обновить локальный архив."} }
        }
    }
    func copy(_ str:String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        guard pb.setString(str,forType:.string) else {message="Буфер недоступен";return}
        change = pb.changeCount
        message = "Скопировано"
        Quick.feedback("Скопировано")
    }
}

// Only consider an observed selection in an editable TextEdit document.
// A matching character-count change and caret position confirm the removal.
struct DeletionWatch {
    var pending:(AXUIElement,CFRange,Int,String)?
    mutating func sample()->String? {
        let prev = pending
        pending = nil
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier=="com.apple.TextEdit",
              AXIsProcessTrusted() else {return nil}
        func value(_ e:AXUIElement,_ key:String)->CFTypeRef? {
            var out:CFTypeRef?
            AXUIElementCopyAttributeValue(e,key as CFString,&out)
            return out
        }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.03)
        guard let raw = value(root,kAXFocusedUIElementAttribute),CFGetTypeID(raw)==AXUIElementGetTypeID() else {return nil}
        let el = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(el,0.03)
        var range = CFRange()
        guard value(el,kAXRoleAttribute) as? String == kAXTextAreaRole,
              value(el,kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              value(el,"AXProtectedContent") as? Bool != true,
              let n = value(el,kAXNumberOfCharactersAttribute) as? Int,
              let r = value(el,kAXSelectedTextRangeAttribute), CFGetTypeID(r)==AXValueGetTypeID(),
              AXValueGetValue(r as! AXValue,.cfRange,&range) else {return nil}
        if range.length>0, range.length<=8192, let s = value(el,kAXSelectedTextAttribute) as? String, s.utf16.count==range.length {
            pending = (el,range,n,s)
        } else if let (old,sel,count,s) = prev, CFEqual(old,el), range.length==0, range.location==sel.location, count-n==sel.length {return s}
        return nil
    }
}
