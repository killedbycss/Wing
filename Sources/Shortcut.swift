import Carbon
import AppKit

final class Shortcut {
    private var ref:EventHotKeyRef?
    private var observer:NSObjectProtocol?
    static let keys=[kVK_ANSI_W,kVK_ANSI_J,kVK_ANSI_K]
    static var index:Int { min(2,max(0,prefs.integer(forKey:"hotKey"))) }
    static var label:String { ["⌥⌘W","⌥⌘J","⌥⌘K"][index] }
    private var installed = -1
    func start(){
        var spec=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),{_,event,_ in
            var id=EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)==noErr,id.signature==0x57696e67 else{return OSStatus(eventNotHandledErr)}
            (NSApp.delegate as? Wing)?.toggle()
            return noErr
        },1,&spec,nil,nil)
        observer=NotificationCenter.default.addObserver(forName:UserDefaults.didChangeNotification,object:prefs,queue:.main){[weak self] _ in self?.update()}
        update()
    }
    func update(){
        let requested=prefs.integer(forKey:"trigger")==3 ? Self.index:-1
        guard requested != installed else{return}
        if let ref {UnregisterEventHotKey(ref);self.ref=nil}
        installed=requested
        guard requested>=0 else{return}
        let result=RegisterEventHotKey(UInt32(Self.keys[requested]),UInt32(cmdKey|optionKey),EventHotKeyID(signature:0x57696e67,id:1),GetApplicationEventTarget(),0,&ref)
        if result != noErr {
            prefs.set(2,forKey:"trigger")
            Quick.feedback("Клавиши заняты · вызов из меню")
        }
    }
}
