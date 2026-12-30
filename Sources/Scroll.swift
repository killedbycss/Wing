import AppKit
import UniformTypeIdentifiers

struct Stroke {
    var direction=0, rise=0
    var sustained=0.0
    var last = -1.0, since = -1.0, travel=0.0, peak=0.0, valley=Double.infinity, previous=0.0, other=0.0
    mutating func feed(x:Double,y:Double,time:Double,threshold:Double,begin:Bool=false,discrete:Bool=false,momentum:Bool=false,list:Bool=false)->Dial.Event? {
        if momentum {return nil}
        let gap=time-last
        if begin || discrete || gap>0.082 {self=Stroke()}
        let ax=abs(x),ay=abs(y),amount=max(ax,ay)
        guard amount>=0.5 else{return nil}
        last=time
        let d=ax>ay*1.6 ? (x>0 ? 2:-2):ay>ax*1.25 ? (y>0 ? 1:-1):0
        guard d != 0 else{return nil}
        let horizontal=abs(d)==2
        if horizontal && discrete {return nil}
        let limit=threshold*(horizontal ? 1.4:1)
        if direction != 0 && d != direction {
            if abs(d) != abs(direction) && gap<0.048 && !discrete {
                other=other*0.72+amount
                if other<max(14,limit*0.64){return nil}
            }
            self=Stroke();last=time
        }
        direction=d;other=0
        if since>=0 {
            let elapsed=time-since
            rise=amount>=previous+0.8 ? rise+1:0
            let fresh=elapsed>=0.065 && amount>=max(3,valley*1.65) && (rise>=2 || amount>=previous+4)
            // Require continued travel after the initial flick. Ignore its decaying tail.
            if !horizontal && elapsed>0.055 {
                if amount+0.25<previous {sustained=0}
                else {sustained+=min(amount,limit*0.5)}
                let delay=list ? max(0.075,0.17-amount*0.006):0.225
                if elapsed>=delay && sustained>=limit {
                    self=Stroke()
                    direction=d;last=time;since=time;previous=amount;peak=amount;valley=amount
                    return .turn(d)
                }
            }
            if !fresh {peak=max(peak,amount);valley=min(valley,amount);previous=amount;return nil}
            sustained=0
            since = -1;peak=0;rise=0
        }
        previous=amount;peak=max(peak,amount);travel+=amount
        if !discrete && travel<limit{return nil}
        since=time;valley=amount;travel=0
        return horizontal ? (d>0 ? .accept:.cancel):.turn(d)
    }
}
extension Clip {
    var meeting:String? {
        guard let u=url,u.scheme=="https",let h=u.host?.lowercased(),u.port==nil,u.path.count>1 else{return nil}
        let path=u.pathComponents
        guard path.count==3 else{return nil}
        if ["my.mts-link.ru","my.webinar.ru","events.webinar.ru","events.mts-link.ru","mts-link.ru"].contains(h),path[1]=="link" {return "МТС Линк"}
        if ["telemost.yandex.ru","telemost.yandex.com","telemost.360.yandex.ru","telemost.yandex.kz"].contains(h),path[1]=="j",path[2].allSatisfy(\.isNumber){return "Телемост"}
        if route?.0=="Zoom" {return "Zoom"}
        return nil
    }
}
struct Backup:Codable {
    var version=1
    var pins:[String]
    var threshold:Double
    var inverse:Bool
    var icon:Int
    var style:Int
    var snow:Bool
    var haptic:Bool
    var qr:Bool
    var hotKey:Int?
    var trigger:Int?
    var gap:Double?
    var external:Bool?
    var orders:[String]?
    var validProfile:Bool { (0...2).contains(hotKey ?? 0) && (0...3).contains(trigger ?? 0) && (0.2...0.6).contains(gap ?? 0.34) && (orders?.count ?? 3)==3 && (orders ?? []).allSatisfy{$0.count<128} && version==1 && pins.count<=30 && pins.allSatisfy(valid) && Set(pins).count==pins.count && (10...60).contains(threshold) && (0...3).contains(icon) && (0...2).contains(style)}
}
extension Memory {
    func togglePin(_ s:String){
        var pins=self.pins
        if pins.contains(s){pins.removeAll{$0==s}}
        else if pins.count<30 && valid(s){pins.insert(s,at:0)}
        else {Quick.feedback("Лимит закреплений");return}
        do {try storePins(pins)} catch {Quick.feedback("Не удалось сохранить");return}
        Quick.feedback(pins.contains(s) ? "Закреплено":"Откреплено")
    }
    func backup(_ importing:Bool){
        do {
            if importing {
                let p=NSOpenPanel();p.allowedContentTypes=[.json]
                guard p.runModal() == .OK,let url=p.url else{return}
                guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<6000000 else{throw CocoaError(.fileReadCorruptFile)}
                let b=try JSONDecoder().decode(Backup.self,from:Data(contentsOf:url))
                guard b.validProfile else{throw CocoaError(.fileReadCorruptFile)}
                let a=NSAlert();a.messageText="Заменить настройки и закрепления?";a.informativeText="В профиле закреплений — \(b.pins.count). История останется на месте."
                a.addButton(withTitle:"Заменить");a.addButton(withTitle:"Отмена")
                guard a.runModal() == .alertFirstButtonReturn else{return}
                try storePins(b.pins)
                if let key=b.hotKey {prefs.set(key,forKey:"hotKey")}
                if let mode=b.trigger {prefs.set(mode,forKey:"trigger")}
                if let gap=b.gap {prefs.set(gap,forKey:"tapGap")}
                if let external=b.external {prefs.set(external,forKey:"externalPad")}
                for (i,v) in (b.orders ?? []).enumerated(){prefs.set(v,forKey:"actions"+String(i))}
                prefs.set(b.threshold,forKey:"sensitivity");prefs.set(b.inverse,forKey:"reverse")
                prefs.set(b.icon,forKey:"dockIcon");prefs.set(b.style,forKey:"windowStyle");prefs.set(b.snow,forKey:"snow")
                prefs.set(b.haptic,forKey:"haptic");prefs.set(b.qr,forKey:"qr")
            }else{
                let p=NSSavePanel();p.nameFieldStringValue="Wing.json";p.message="Закрепления будут сохранены открытым текстом. Проверь, нет ли в них личных данных."
                guard p.runModal() == .OK,let url=p.url else{return}
                let b=Backup(pins:pins,threshold:prefs.double(forKey:"sensitivity"),inverse:prefs.bool(forKey:"reverse"),icon:prefs.integer(forKey:"dockIcon"),style:prefs.integer(forKey:"windowStyle"),snow:prefs.bool(forKey:"snow"),haptic:prefs.bool(forKey:"haptic"),qr:prefs.bool(forKey:"qr"),hotKey:prefs.integer(forKey:"hotKey"),trigger:prefs.integer(forKey:"trigger"),gap:prefs.double(forKey:"tapGap"),external:prefs.bool(forKey:"externalPad"),orders:(0..<3).map{prefs.string(forKey:"actions"+String($0)) ?? ""})
                try JSONEncoder().encode(b).write(to:url,options:.atomic)
            }
            Quick.feedback(importing ? "Профиль восстановлен":"Профиль сохранён")
        }catch{NSAlert(error:error).runModal()}
    }
}
