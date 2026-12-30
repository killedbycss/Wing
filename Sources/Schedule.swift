import SwiftUI

struct Reminder: Identifiable, Codable, Equatable {
    enum Frequency: String, Codable, CaseIterable {
        case once="Один раз", daily="Каждый день", weekdays="По будням", weekly="Каждую неделю"
    }
    var id=UUID()
    var name=""
    var address=""
    var start=Date().addingTimeInterval(3600)
    var repeatMode=Frequency.once
    var enabled=true
    var link:Clip? {
        guard address.utf8.count<=4096,let url=Clip(text:address).url else{return nil}
        return Clip(text:url.absoluteString)
    }
    var title:String {name.isEmpty ? (link?.url?.host ?? "Встреча"):name}
    func next(after now:Date, calendar:Calendar = .current)->Date? {
        guard enabled else{return nil}
        let first=calendar.dateInterval(of:.minute,for:start)?.start ?? start
        if repeatMode == .once {return first>now ? first:nil}
        let base=max(now,first.addingTimeInterval(-1))
        var values=calendar.dateComponents([.hour,.minute],from:start)
        if repeatMode == .weekly {values.weekday=calendar.component(.weekday,from:start)}
        var cursor=base
        for _ in 0..<4 {
            guard let date=calendar.nextDate(after:cursor,matching:values,matchingPolicy:.nextTime,
                                             repeatedTimePolicy:.first) else{return nil}
            if repeatMode != .weekdays || (2...6).contains(calendar.component(.weekday,from:date)) {return date}
            cursor=date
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
        guard !reminders.isEmpty,now>=nextCheck || nextCheck.timeIntervalSince(now)>3 else{return}
        nextCheck=now.addingTimeInterval(2)
        guard Notice.active==nil,Flyout.active==nil,(NSApp.delegate as? Wing)?.panel?.isVisible != true else{return}
        var log=prefs.dictionary(forKey:"reminderLog") ?? [:]
        for item in reminders {
            let key=item.id.uuidString
            guard let time=item.due(now,last:log[key] as? Double ?? 0),
                  let link=item.link,let url=link.url else{continue}
            log[key]=time.timeIntervalSince1970
            prefs.set(log,forKey:"reminderLog")
            let choice=Wheel.application(link,url)
            let label=choice?.title ?? "Открыть в браузере"
            let art=choice?.artwork ?? (choice==nil ? LinkOpener.icon(LinkOpener.browser):nil)
            Notice.show(label,detail:time.formatted(date:.omitted,time:.shortened)+" · "+item.title,
                        symbol:"calendar",artwork:art,kind:.meeting){
                if let choice {choice.run()} else {Wheel.browser(url)}
            }
            return
        }
    }
}

struct SchedulePage: View {
    @ObservedObject var memory:Memory
    @State var draft:Reminder?
    @State private var issue=""
    @State private var remove:Reminder?
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text("Ссылки по времени").font(.system(size:22,weight:.semibold))
                Spacer()
                if draft==nil {
                    Button {issue="";draft=Reminder()} label:{Label("Добавить",systemImage:"plus")}
                        .controlSize(.large).disabled(memory.locked)
                }
            }
            if memory.locked {
                Button("Разблокировать архив…"){memory.unlock()}
            }
            if let value=draft {
                editor(value)
            } else {
                if memory.reminders.isEmpty {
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
        .confirmationDialog("Удалить напоминание?",isPresented:Binding(get:{remove != nil},set:{if !$0 {remove=nil}}),presenting:remove){item in
            Button("Удалить",role:.destructive){commit(memory.reminders.filter{$0.id != item.id})}
        }
    }

    func row(_ item:Reminder)->some View {
        HStack(spacing:13){
            Text(item.start,style:.time).font(.system(size:19,weight:.medium).monospacedDigit()).frame(width:92)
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
            Button{draft=item;issue=""}label:{Image(systemName:"pencil")}.help("Изменить")
            Button{remove=item}label:{Image(systemName:"trash")}.help("Удалить")
        }.padding(.vertical,13)
    }
    func editor(_ value:Reminder)->some View {
        let binding=Binding<Reminder>(get:{draft ?? value},set:{draft=$0;issue=""})
        return VStack(alignment:.leading,spacing:14) {
            TextField("Название, например «Планёрка»",text:binding.name)
            TextField("https://…",text:binding.address)
            DatePicker("Первый показ",selection:binding.start,displayedComponents:[.date,.hourAndMinute])
            Picker("Повторять",selection:binding.repeatMode){
                ForEach(Reminder.Frequency.allCases,id:\.self){option in Text(option.rawValue).tag(option)}
            }.pickerStyle(.menu)
            if let next=value.next(after:Date()),let host=value.link?.url?.host {
                Label(host+" · "+next.formatted(date:.abbreviated,time:.shortened),systemImage:"bell")
                    .foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            HStack {
                Button("Отмена"){draft=nil;issue=""}.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Сохранить"){
                    guard let link=value.link else{issue="Вставь ссылку с http:// или https://";return}
                    var copy=value
                    copy.address=link.text
                    copy.name=String(copy.name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(90))
                    if copy.enabled && copy.next(after:Date())==nil {issue="Выбери время в будущем";return}
                    var list=memory.reminders
                    if let i=list.firstIndex(where:{$0.id==copy.id}) {list[i]=copy} else {list.append(copy)}
                    commit(list)
                }.keyboardShortcut(.defaultAction)
            }
        }.controlSize(.large)
    }
    func commit(_ list:[Reminder]) {
        if memory.saveSchedule(list){issue="";draft=nil}
        else {issue="Не удалось сохранить. Проверь доступ к архиву и лимит в 100 ссылок."}
    }
}
