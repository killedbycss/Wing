import SwiftUI

extension Reminder {
    var calendar:Calendar {
        var cal=Calendar.current
        if let zone,let tz=TimeZone(identifier:zone){cal.timeZone=tz}
        return cal
    }
    func localAndRemote(_ date:Date)->String {
        let here=date.formatted(date:.abbreviated,time:.shortened)
        guard let zone,zone != TimeZone.current.identifier else{return here}
        let formatter=DateFormatter()
        formatter.timeZone=calendar.timeZone
        formatter.dateFormat="dd.MM HH:mm"
        return here+" · "+(zone.split(separator:"/").last.map(String.init) ?? zone)+" "+formatter.string(from:date)
    }
    static func invitation(_ text:String,now:Date=Date())->Reminder? {
        guard let url=Clip(text:text).webLink?.url else{return nil}
        let raw=text.replacingOccurrences(of:url.absoluteString,with:"").trimmingCharacters(in:.whitespacesAndNewlines)
        var item=Reminder()
        item.name=String((raw.components(separatedBy:.newlines).first ?? "").prefix(70))
        item.address=url.absoluteString
        if case let .event(date,_)?=DataAction.detect(raw){item.start=date}
        else {item.start=now.addingTimeInterval(3600)}
        return item
    }
    func clashes(with other:Reminder,now:Date=Date())->Bool {
        var cursor=max(now,max(start,other.start).addingTimeInterval(-60))
        for _ in 0..<56 {
            guard let a=next(after:cursor),let b=other.next(after:cursor) else{return false}
            if abs(a.timeIntervalSince(b))<60 {return true}
            cursor=min(a,b)
        }
        return false
    }
}

struct RepeatOptions:View {
    @Binding var item:Reminder
    @State private var search=""
    func day(_ title:String,_ path:WritableKeyPath<Reminder,Date?>)->some View {
        HStack{
            Toggle(title,isOn:Binding(get:{item[keyPath:path] != nil},set:{on in item[keyPath:path]=on ? max(item.start,Date()):nil}))
            Spacer()
            if item[keyPath:path] != nil {
                DatePicker(title,selection:Binding(get:{item[keyPath:path] ?? item.start},set:{item[keyPath:path]=$0}),displayedComponents:.date).labelsHidden().environment(\.timeZone,item.calendar.timeZone)
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            TextField("Ссылка на повестку или макет",text:Binding(get:{item.agenda ?? ""},set:{item.agenda=$0.isEmpty ? nil:$0}))
            HStack{
                Text("Часовой пояс")
                Spacer()
                TextField("Поиск города",text:$search).frame(width:117)
                Menu(item.zone ?? "Местный"){
                    Button("Местный"){item.zone=nil}
                    ForEach(TimeZone.knownTimeZoneIdentifiers.filter{search.isEmpty || $0.localizedCaseInsensitiveContains(search)},id:\.self){zone in
                        Button(zone){item.zone=zone}
                    }
                }.frame(width:210)
            }
            if item.repeatMode != .once {
                day("Закончить после",\.endDay)
                day("Пауза с",\.pauseFrom)
                day("Пауза по",\.pauseUntil)
            }
        }.controlSize(.regular)
    }
}
extension Wing:NSMenuDelegate {
    @objc func privacyPause(){WingPrivacy.toggle()}
    @objc func goAccess(){showAccess()}
    @objc func nextPaste(){DispatchQueue.main.async {self.memory.advanceQueue()}}
    @objc func openScheduled(_ sender:NSMenuItem){
        guard let id=sender.representedObject as? UUID,let link=memory.reminders.first(where:{$0.id==id})?.link else{return}
        LinkOpener.follow(link)
    }
    func menuNeedsUpdate(_ menu:NSMenu){
        guard menu===status?.menu else{return}
        for item in menu.items where item.tag==701 {menu.removeItem(item)}
        var index=1
        func add(_ label:String,_ action:Selector,_ id:UUID?=nil){
            let item=NSMenuItem(title:label,action:action,keyEquivalent:"")
            item.tag=701;item.target=self;item.representedObject=id
            menu.insertItem(item,at:index);index+=1
        }
        if memory.locked {add("Архив закрыт · Открыть…",#selector(openStorage))}
        if !AXIsProcessTrusted(){add("Включить Универсальный доступ…",#selector(goAccess))}
        add(WingPrivacy.paused ? "Завершить показ экрана":"Режим показа экрана",#selector(privacyPause))
        if !memory.queue.isEmpty {add("Следующий из очереди · \(memory.queue.count)",#selector(nextPaste))}
        if !WingPrivacy.paused {
            let now=Date()
            let dates=memory.reminders.compactMap{item in item.next(after:now).map{(item,$0)}}
            for (item,date) in dates.filter({Calendar.current.isDateInToday($0.1)}).sorted(by:{$0.1<$1.1}).prefix(3) {
                add("\(item.title) · через \(Int(ceil(date.timeIntervalSince(now)/60))) мин",#selector(openScheduled(_:)),item.id)
            }
        }
    }
}

extension LinkOpener {
    static func preferBrowser(_ link:Clip)->Bool {
        guard let host=link.url?.host?.lowercased() else{return false}
        return prefs.stringArray(forKey:"browserDomains")?.contains(host)==true
    }
    static func setBrowser(_ use:Bool,for link:Clip) {
        guard let host=link.url?.host?.lowercased() else{return}
        var list=Set(prefs.stringArray(forKey:"browserDomains") ?? [])
        if use {list.insert(host)} else {list.remove(host)}
        prefs.set(Array(list),forKey:"browserDomains")
    }
    static func follow(_ link:Clip){system.open(link,browserOnly:preferBrowser(link))}
}

struct CleanPreview:View {
    let link:Clip
    let result:String
    let memory:Memory
    static func show(_ link:Clip,_ memory:Memory){
        guard let clean=link.clean else{return}
        Flyout.show(CleanPreview(link:link,result:clean,memory:memory),height:289,at:NSEvent.mouseLocation)
    }
    func copy(){Flyout.active?.dismiss();memory.copy(result)}
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            FlyoutHeader(icon:"link",title:"Убрать метки")
            ScrollView{
                VStack(alignment:.leading,spacing:7){
                    if let query=URLComponents(string:link.text)?.percentEncodedQuery {
                        ForEach(query.components(separatedBy:"&").filter{Clip(text:"https://example.org/?"+$0).clean != nil},id:\.self){item in
                            Text(verbatim:item).strikethrough().foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    Text(verbatim:result).textSelection(.enabled)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            HStack{Spacer();Button("Скопировать",action:copy).keyboardShortcut(.defaultAction)}
        }.padding(16).onAppear{Flyout.active?.confirm=copy}
    }
}
