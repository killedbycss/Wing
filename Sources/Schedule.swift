import SwiftUI

struct Reminder: Identifiable, Codable, Equatable {
    enum Frequency: String, Codable, CaseIterable {
        case once="Один раз", daily="Каждый день", weekdays="По будням", weekly="Каждую неделю", custom="Выбрать дни"
    }
    var id=UUID()
    var name=""
    var address=""
    var start=Date().addingTimeInterval(3600)
    var repeatMode=Frequency.once
    var enabled=true
    var days:Set<Int>?
    var skipped:[Date]?
    var pauseFrom:Date?
    var pauseUntil:Date?
    var endDay:Date?
    var zone:String?
    var agenda:String?
    var link:Clip? {
        guard address.utf8.count<=4096,let url=Clip(text:address).url else{return nil}
        return Clip(text:url.absoluteString)
    }
    var title:String {name.isEmpty ? (link?.url?.host ?? "Встреча"):name}
    func next(after now:Date,calendar override:Calendar?=nil)->Date? {
        guard enabled else{return nil}
        let cal=override ?? calendar
        let first=cal.dateInterval(of:.minute,for:start)?.start ?? start
        if repeatMode == .once {return first>now ? first:nil}
        let hm=cal.dateComponents([.hour,.minute],from:first)
        var cursor=max(now,first.addingTimeInterval(-1))
        for _ in 0..<(15+7*(skipped?.count ?? 0)) {
            guard let d=cal.nextDate(after:cursor,matching:hm,matchingPolicy:.nextTime,repeatedTimePolicy:.first) else{return nil}
            cursor=d
            let day=cal.startOfDay(for:d)
            if let endDay,day>cal.startOfDay(for:endDay){return nil}
            if let until=pauseUntil,day>=cal.startOfDay(for:pauseFrom ?? first),day<=cal.startOfDay(for:until) {
                cursor=cal.date(byAdding:.day,value:1,to:cal.startOfDay(for:until))!.addingTimeInterval(-1)
                continue
            }
            let wd=cal.component(.weekday,from:d)
            if repeatMode == .weekly && wd != cal.component(.weekday,from:start){continue}
            if repeatMode == .weekdays && !(2...6).contains(wd){continue}
            if repeatMode == .custom && days?.contains(wd) != true {continue}
            if skipped?.contains(where:{cal.isDate($0,inSameDayAs:d)}) == true {continue}
            return d
        }
        return nil
    }
    func due(_ now:Date,last:Double)->Date? {
        if let date=next(after:now.addingTimeInterval(-600)),date<=now,date.timeIntervalSince1970>last {return date}
        return nil
    }
}

extension Memory {
    @discardableResult func saveSchedule(_ list:[Reminder])->Bool {
        guard !locked,list.count<=100,list.allSatisfy({$0.link != nil}) else{return false}
        do {
            let data=try Vault.seal(JSONEncoder().encode(list),storageKey(),"schedule")
            prefs.set(data,forKey:"sealedSchedule")
            var log=prefs.dictionary(forKey:"reminderLog") ?? [:]
            for old in reminders {
                let new=list.first{$0.id==old.id}
                if new != old {prefs.removeObject(forKey:"snooze."+old.id.uuidString)}
                if new?.start != old.start || new?.repeatMode != old.repeatMode {
                    log.removeValue(forKey:old.id.uuidString)
                }
            }
            prefs.set(log,forKey:"reminderLog")
            reminders=list
            Notice.dismiss(.meeting)
            return true
        } catch {return false}
    }
    func checkSchedule(now:Date=Date()) {
        guard !WingPrivacy.blocked(2),!reminders.isEmpty,now>=nextCheck || nextCheck.timeIntervalSince(now)>3 else{return}
        nextCheck=now.addingTimeInterval(2)
        guard Notice.active==nil,Flyout.active==nil,(NSApp.delegate as? Wing)?.panel?.isVisible != true else{return}
        var log=prefs.dictionary(forKey:"reminderLog") ?? [:]
        for item in reminders {
            let key=item.id.uuidString
            let postpone="snooze."+key
            let until=prefs.object(forKey:postpone) as? Date
            let delayed=until.flatMap{now >= $0 && now.timeIntervalSince($0)<600 ? $0:nil}
            guard item.enabled,let time=delayed ?? item.due(now,last:log[key] as? Double ?? 0),
                  let link=item.link,let url=link.url else{continue}
            if delayed != nil {prefs.removeObject(forKey:postpone)}
            else {log[key]=time.timeIntervalSince1970}
            prefs.set(log,forKey:"reminderLog")
            var extras=[2,5].map{minutes in NoticeExtra(title:"Через \(minutes) мин"){prefs.set(Date().addingTimeInterval(Double(minutes*60)),forKey:postpone)}}
            if let agenda=item.agenda {extras.append(NoticeExtra(title:"Открыть материалы"){LinkOpener.follow(Clip(text:agenda))})}
            let choice=LinkOpener.preferBrowser(link) ? nil:Wheel.application(link,url)
            let label=choice?.title ?? "Открыть в браузере"
            let art=choice?.artwork ?? (choice==nil ? LinkOpener.icon(LinkOpener.browser):nil)
            Notice.show(label,detail:time.formatted(date:.omitted,time:.shortened)+" · "+item.title,
                        symbol:"calendar",artwork:art,kind:.meeting,extras:extras){
                if let choice {choice.run()} else {Wheel.browser(url)}
            }
            return
        }
    }
}

struct SchedulePage: View {
    @ObservedObject var memory:Memory
    @State var draft:Reminder?
    @State var expanded=false
    @State private var conflict:Reminder?
    @State private var candidate:Reminder?
    @State private var issue=""
    @State private var remove:Reminder?
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text("Ссылки по времени").font(.system(size:22,weight:.semibold))
                Spacer()
                if draft==nil {
                    Button {issue="";expanded=false;draft=Reminder()} label:{Label("Добавить",systemImage:"plus")}
                        .controlSize(.large).disabled(memory.locked)
                }
            }
            if memory.locked {
                Button("Разблокировать архив…"){memory.requestUnlock()}
            }
            if let value=draft {
                editor(value)
            } else {
                if memory.locked {Text("Напоминания приостановлены до открытия архива.").foregroundStyle(.secondary);Spacer()} else if memory.reminders.isEmpty {
                    Spacer()
                    VStack(spacing:12){
                        Image(systemName:"calendar.badge.clock").font(.system(size:39,weight:.light))
                        Text("Когда следующий созвон?").font(.title3.weight(.semibold))
                        Text("Добавь ссылку и время. Wing напомнит о встрече\nи предложит открыть ссылку.").multilineTextAlignment(.center).foregroundStyle(.secondary)
                    }.frame(maxWidth:.infinity)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing:0){
                            ForEach(memory.reminders){item in row(item);Divider()}
                        }
                    }
                }
                Text("Напоминания работают, пока запущен Wing. Время местное.").font(.callout).foregroundStyle(.secondary)
            }
            if !issue.isEmpty {Text(issue).foregroundStyle(.red).font(.callout)}
        }.frame(width:560)
        .onAppear{if let item=memory.incoming {draft=item;memory.incoming=nil}}
        .onChange(of:memory.incoming){item in if let item {draft=item;memory.incoming=nil}}
        .alert("В это время уже есть встреча",isPresented:Binding(get:{conflict != nil},set:{if !$0 {conflict=nil}}),presenting:conflict){old in
            Button("Оставить прежнюю"){draft=nil}
            Button("Оставить новую"){if let candidate {place(candidate,replace:old.id)}}
            Button("Обе"){if let candidate {place(candidate,replace:nil)}}
            Button("Изменить",role:.cancel){}
        } message:{old in Text("«"+old.title+"». При выборе новой прежнее напоминание будет приостановлено.")}

        .confirmationDialog("Удалить напоминание?",isPresented:Binding(get:{remove != nil},set:{if !$0 {remove=nil}}),presenting:remove){item in
            Button("Удалить",role:.destructive){commit(memory.reminders.filter{$0.id != item.id})}
        }
    }

    func row(_ item:Reminder)->some View {
        HStack(spacing:13){
            Text(item.next(after:Date()) ?? item.start,style:.time).font(.system(size:19,weight:.medium).monospacedDigit()).frame(width:92)
            VStack(alignment:.leading,spacing:4){
                Text(verbatim:item.title).fontWeight(.semibold).lineLimit(1)
                let date=item.next(after:Date())?.formatted(date:.abbreviated,time:.omitted)
                Text(item.repeatMode.rawValue+" · "+(item.enabled ? date ?? "Завершено":"Пауза")).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Включено",isOn:Binding(get:{item.enabled},set:{enabled in
                var copy=item;copy.enabled=enabled
                commit(memory.reminders.map{$0.id==copy.id ? copy:$0})
            })).toggleStyle(.switch).labelsHidden().controlSize(.small)
            Menu {
                if item.repeatMode != .once,let d=item.next(after:Date()){
                    Button("Пропустить ближайшую"){var copy=item;copy.skipped=(item.skipped ?? [])+[d];commit(memory.reminders.map{$0.id==item.id ? copy:$0})}
                }
                if item.skipped?.isEmpty==false {Button("Вернуть пропущенные дни"){var copy=item;copy.skipped=nil;commit(memory.reminders.map{$0.id==item.id ? copy:$0})}}
                Button("Открыть ссылку"){if let link=item.link {LinkOpener.follow(link)}}
                if let agenda=item.agenda {Button("Материалы"){LinkOpener.follow(Clip(text:agenda))}}
            } label:{Image(systemName:"ellipsis")}.fixedSize().menuStyle(.borderlessButton)
            Button{draft=item;issue="";expanded=false}label:{Image(systemName:"pencil")}.help("Изменить")
            Button{remove=item}label:{Image(systemName:"trash")}.help("Удалить")
        }.padding(.vertical,13)
    }
    func editor(_ value:Reminder)->some View {
        let binding=Binding<Reminder>(get:{draft ?? value},set:{draft=$0;issue=""})
        return VStack(alignment:.leading,spacing:12) {
            ScrollView {VStack(alignment:.leading,spacing:12){
            TextField("Название, например «Планёрка»",text:binding.name)
            TextField("https://…",text:binding.address)
            DatePicker("Первый показ",selection:binding.start,displayedComponents:[.date,.hourAndMinute]).environment(\.timeZone,value.calendar.timeZone)
            Picker("Повторять",selection:binding.repeatMode){
                ForEach(Reminder.Frequency.allCases,id:\.self){option in Text(option.rawValue).tag(option)}
            }.pickerStyle(.menu)
            if value.repeatMode == .custom {
                HStack{ForEach([2,3,4,5,6,7,1],id:\.self){n in
                    Toggle(["Вс","Пн","Вт","Ср","Чт","Пт","Сб"][n-1],isOn:Binding(get:{value.days?.contains(n)==true},set:{on in
                        var days=value.days ?? []
                        if on {days.insert(n)} else {days.remove(n)}
                        binding.days.wrappedValue=days
                    })).toggleStyle(.button).controlSize(.regular)
                }}
            }
            DisclosureGroup("Материалы, часовой пояс и пауза",isExpanded:$expanded){RepeatOptions(item:binding).padding(.top,8)}
            }.padding(4)}
            if let next=value.next(after:Date()),let host=value.link?.url?.host {
                Label(host+" · "+value.localAndRemote(next),systemImage:"bell")
                    .foregroundStyle(.secondary).lineLimit(1)
            }
            HStack {
                Button("Отмена"){draft=nil;issue=""}.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Сохранить"){
                    guard let link=value.link else{issue="Вставь ссылку с http:// или https://";return}
                    var copy=value
                    copy.address=link.text
                    copy.name=String(copy.name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(90))
                    if copy.repeatMode == .custom && copy.days?.isEmpty != false {issue="Отметь хотя бы один день недели";return}
                    if copy.enabled && copy.next(after:Date())==nil {issue="Выбери время в будущем";return}
                    if let agenda=copy.agenda,Clip(text:agenda).url==nil {issue="Проверь ссылку на материалы";return}
                    if let start=copy.pauseFrom,copy.pauseUntil==nil || copy.pauseUntil!<copy.calendar.startOfDay(for:start) {issue="Проверь даты паузы";return}
                    if let other=memory.reminders.first(where:{$0.id != copy.id && copy.clashes(with:$0)}) {
                        conflict=other;candidate=copy
                    } else {place(copy,replace:nil)}
                }.keyboardShortcut(.defaultAction)
            }
        }.controlSize(.large)
    }
    func place(_ copy:Reminder,replace:UUID?){
        var list=memory.reminders
        if let i=list.firstIndex(where:{$0.id==replace}) {list[i].enabled=false}
        if let i=list.firstIndex(where:{$0.id==copy.id}) {list[i]=copy} else {list.append(copy)}
        commit(list)
    }
    func commit(_ list:[Reminder]) {
        if memory.saveSchedule(list){issue="";draft=nil}
        else {issue="Не удалось сохранить. Проверь доступ к архиву и лимит в 100 ссылок."}
    }
}
