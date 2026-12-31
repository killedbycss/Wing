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
    var hasArchive:Bool {
        ["sealedMetadata","sealedPins","sealedSchedule","pins"].contains{prefs.object(forKey:$0) != nil} ||
        [Self.mediaURL,archiveURL,legacyURL].contains{FileManager.default.fileExists(atPath:$0.path)}
    }
    func prepareArchive(){
        guard hasArchive else{return}
        if prefs.bool(forKey:"autoOpenWingArchive") {restore()}
        else {locked=true;message="Архив закрыт. Закрепления и встречи ждут открытия."}
    }
    func requestUnlock(){
        let alert=NSAlert()
        alert.messageText="Открыть архив Wing?"
        alert.informativeText="Для закреплений, истории и встреч нужен ключ Wing в Связке ключей macOS. Система может запросить пароль входа на Mac. Отказ не удалит записи. Повторить можно в разделе «Буфер»."
        alert.addButton(withTitle:"Продолжить")
        alert.addButton(withTitle:"Отмена").keyEquivalent="\u{1b}"
        alert.showsSuppressionButton=true
        alert.suppressionButton?.title="Пробовать открыть автоматически при запуске"
        alert.suppressionButton?.state = .off
        guard alert.runModal() == .alertFirstButtonReturn else{return}
        unlock()
        if !locked {prefs.set(alert.suppressionButton?.state == .on,forKey:"autoOpenWingArchive")}
    }
    func storageKey()throws->SymmetricKey {
        if let key {return key}
        let existing=prefs.data(forKey:"sealedMetadata") != nil || prefs.data(forKey:"sealedPins") != nil || prefs.data(forKey:"sealedSchedule") != nil || FileManager.default.fileExists(atPath:Self.mediaURL.path) || FileManager.default.fileExists(atPath:archiveURL.path)
        guard !locked else{throw CocoaError(.fileReadNoPermission)}
        let newKey:SymmetricKey
        do {newKey=try Vault.key(create:!existing,interactive:interactive)}
        catch {locked=true;message="Доступ к архиву закрыт. Повтори в разделе «Буфер».";throw error}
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
    @Published var labels=[String:PinDetails]()
    @Published var queue=[BoardRecord]() {
        didSet {
            if let item=(NSApp.delegate as? Wing)?.status {
                item.length=queue.isEmpty ? NSStatusItem.squareLength:NSStatusItem.variableLength
                item.button?.imagePosition=queue.isEmpty ? .imageOnly:.imageLeading
                item.button?.title=queue.isEmpty ? "":String(queue.count)
                item.button?.setAccessibilityLabel(queue.isEmpty ? "Wing":"Wing, в очереди "+String(queue.count))
            }
        }
    }
    @Published var live:BoardRecord?
    @Published var objects=[BoardRecord]()
    @Published var pinnedObjects=[BoardRecord]()
    @Published var incoming:Reminder?
    @Published var reminders=[Reminder]()
    var liveVersion = -1
    var expirationCheck=Date.distantPast
    var nextCheck=Date.distantPast
    var observers=0
    func watchBoard(_ visible:Bool) {
        observers=max(0,observers+(visible ? 1:-1))
        if visible {refreshBoard()} else if observers==0 {live=nil;liveVersion = -1}
    }
    let board:NSPasteboard
    var change:Int
    init(board:NSPasteboard = .general) {
        self.board=board
        self.change=board.changeCount
    }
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
        if !hasArchive {
            locked=false
            do {_=try storageKey();message=""} catch {locked=true}
            return
        }
        restore()
        if !locked {expire()}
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
            if let data=prefs.data(forKey:"sealedMetadata") {
                labels=try JSONDecoder().decode([String:PinDetails].self,from:Vault.open(data,storageKey(),"metadata"))
            }
            if fm.fileExists(atPath:Self.mediaURL.path) {
                let data=try Vault.open(Data(contentsOf:Self.mediaURL),storageKey(),"objects")
                pinnedObjects=try PropertyListDecoder().decode([BoardRecord].self,from:data)
            }
            if let data=prefs.data(forKey:"sealedSchedule"){
                reminders=try JSONDecoder().decode([Reminder].self,from:Vault.open(data,storageKey(),"schedule"))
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
            WingPrivacy.error(.storage)
            locked=true
            message="Архив закрыт. Доступ можно разрешить вручную."
            prefs.set(false,forKey:"autoOpenWingArchive")
            if interactive {Quick.feedback("Архив закрыт. Повтори в разделе «Буфер».")}
        }
    }
    func start(){
        prepareArchive()
        expire()
        timer = Timer.scheduledTimer(withTimeInterval:0.4,repeats:true) { [weak self] _ in self?.poll() }
        timer?.tolerance = 0.08
    }
    func poll() {
        let pb = board
        if change != pb.changeCount {
            change = pb.changeCount
            Notice.dismiss(.copy)
            if observers>0 && (Flyout.active != nil || (NSApp.delegate as? Wing)?.win?.isVisible != false) {
                refreshBoard()
            } else {live=nil;liveVersion = -1}
            handleCopy(pb)
        }
        if Date()>=expirationCheck {expire();expirationCheck=Date().addingTimeInterval(10)}
        if !WingPrivacy.paused {checkSchedule()}
        if prefs.bool(forKey:"deletions") && !WingPrivacy.blocked(1) {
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
        let capture=prefs.bool(forKey:"capture") && !WingPrivacy.blocked(1)
        let offer = !WingPrivacy.blocked(2) && !prefs.bool(forKey:"muteCopy") && prefs.bool(forKey:"offerShelf")
        let zoom = !WingPrivacy.blocked(2) && !prefs.bool(forKey:"muteCopy") && prefs.bool(forKey:"offerZoom")
        guard capture || offer || zoom,Self.readable(pb),
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.Passwords" else{return}
        let record=(capture || offer) ? (liveVersion==change ? live:BoardRecord.capture(pb)):nil
        if capture,let record {remember(record)}
        guard offer || zoom,Flyout.active==nil,let app=NSApp.delegate as? Wing,
              app.panel?.isVisible != true,!app.studying else{return}
        let generation=change
        let link=record?.plain.flatMap{Clip(text:$0).webLink} ?? (zoom ? Self.urlInvite(from:pb):nil)
        if let link,let url=link.url,(link.meeting=="Zoom" ? zoom:offer) {
            let target=LinkOpener.preferBrowser(link) ? nil:Wheel.application(link,url)
            let art=target?.artwork ?? (target==nil ? LinkOpener.artwork(for:.browser(url)):nil)
            Notice.show(target?.title ?? "Открыть в браузере",detail:"Скопировано · "+(url.host ?? "Ссылка"),
                        symbol:target?.symbol ?? "globe",artwork:art,kind:.copy){
                guard pb.changeCount==generation else{return}
                if let target {target.run()} else {Wheel.browser(url)}
            }
        } else if offer,link?.meeting != "Zoom",let record {
            Notice.show("Открыть буфер",detail:"Скопировано · "+record.info,symbol:record.symbol,kind:.copy){[weak self] in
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
    static func hidden(_ type:NSPasteboard.PasteboardType)->Bool {
        let s=type.rawValue.lowercased()
        return ["concealed","transient","autogenerated","1password","password-manager"].contains(where:s.contains)
    }
    static func readable(_ pb:NSPasteboard)->Bool {
        !(pb.types ?? []).contains(where:hidden) && !(pb.pasteboardItems ?? []).contains{$0.types.contains(where:hidden)}
    }
    func current()->Clip? {
        let pb=board
        if (pb.pasteboardItems?.count ?? 0)>1 || pb.types?.contains(.fileURL)==true || ClipboardKind.media(pb) != nil {return nil}
        return Self.clip(from:pb)
    }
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
        refreshBoard()
        guard let live,live.reusable else {message="Не удаётся сохранить копию";return}
        change=board.changeCount
        remember(live)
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
        let pb = board
        pb.clearContents()
        guard pb.setString(str,forType:.string) else {message="Буфер недоступен";return}
        change = pb.changeCount
        if observers>0 {refreshBoard()}
        if prefs.bool(forKey:"capture") && !WingPrivacy.blocked(1){add(Clip(text:str))}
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
