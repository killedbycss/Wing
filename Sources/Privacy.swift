import SwiftUI
import UniformTypeIdentifiers

enum WingPrivacy {
    static var paused:Bool { prefs.bool(forKey:"presentation") }
    static var exceptions:[String:Int] {prefs.dictionary(forKey:"exceptions") as? [String:Int] ?? [:]}
    static func blocked(_ flag:Int, id:String?=NSWorkspace.shared.frontmostApplication?.bundleIdentifier)->Bool {
        if flag != 4 && paused {return true}
        guard let id else{return false}
        return ((exceptions[id] ?? 0) & flag) != 0
    }
    static func toggle(){
        prefs.set(!paused,forKey:"presentation")
        Notice.dismiss()
        (NSApp.delegate as? Wing)?.memory.change=NSPasteboard.general.changeCount
    }
    enum Fault:String {case editor="Редактор", storage="Архив", translation="Перевод", board="Буфер", link="Открытие ссылки", media="Распознавание"}
    static var log=[String]()
    static func error(_ code:Fault){
        log=Array((log+[Date().formatted(date:.omitted,time:.shortened)+" · "+code.rawValue]).suffix(8))
    }
    static var report:String {
        let b=Bundle.main
        let version=b.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"
        let access=AXIsProcessTrusted() ? "включён":"отключён"
        return (["Wing 0.1 · "+version, ProcessInfo.processInfo.operatingSystemVersionString,
            "Универсальный доступ · "+access,"Ошибки за сеанс"]+(log.isEmpty ? ["Нет"]:log)).joined(separator:"\n")
    }
    static func request(){
        if !AXIsProcessTrusted(){
            _=AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
}
extension Memory {
    static func expired(_ date:Date,at now:Date,hours:Int)->Bool {
        hours>0 && now.timeIntervalSince(date)>=3600*Double(hours)
    }
    func expire(_ now:Date=Date()){
        let h=prefs.integer(forKey:"lifetime")
        guard h>0 else{return}
        if objects.contains(where:{Self.expired($0.date,at:now,hours:h)}) {objects.removeAll{Self.expired($0.date,at:now,hours:h)}}
        if items.contains(where:{Self.expired($0.date,at:now,hours:h)}) {items.removeAll{Self.expired($0.date,at:now,hours:h)};save()}
    }
}
struct PrivacyView:View {
    @AppStorage("lifetime") var hours=0
    @AppStorage("presentation") var paused=false
    @State var exceptions=WingPrivacy.exceptions
    @State var diagnostics=false
    @State var report=""
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {Text("Приватность").font(.title2.bold());Spacer();Button("Готово"){dismiss()}.keyboardShortcut(.defaultAction)}
            Toggle("Показ экрана · приостановить историю и подсказки",isOn:Binding(get:{paused},set:{_ in WingPrivacy.toggle()}))
            Picker("Хранить историю",selection:$hours){
                Text("Без срока").tag(0);Text("Час").tag(1);Text("День").tag(24);Text("Неделю").tag(168)
            }.pickerStyle(.segmented)
            Text("Старые копии удаляются в течение 10 секунд. Закрепления остаются.").font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {Text("Что отключить для приложений").font(.headline);Spacer()
                Button("Добавить…"){
                    let dialog=NSOpenPanel()
                    dialog.allowedContentTypes=[.applicationBundle];dialog.directoryURL=URL(fileURLWithPath:"/Applications")
                    if dialog.runModal() == .OK,let url=dialog.url,let id=Bundle(url:url)?.bundleIdentifier {exceptions[id]=exceptions[id] ?? 1}
                }
            }
            ScrollView{
                ForEach(exceptions.keys.sorted(),id:\.self){id in
                    HStack{
                        Text(NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)?.deletingPathExtension().lastPathComponent ?? id).lineLimit(1)
                        Spacer()
                        ForEach([1,2,4],id:\.self){bit in
                            Toggle(bit==1 ? "История":bit==2 ? "Подсказки":"Вызов",isOn:Binding(get:{((exceptions[id] ?? 0)&bit) != 0},set:{_ in exceptions[id]=(exceptions[id] ?? 0)^bit}))
                        }
                        Button{exceptions[id]=nil} label:{Image(systemName:"minus.circle")}
                    }
                }
            }.frame(height:94)
            Button("Локальная диагностика…"){report=WingPrivacy.report;diagnostics=true}
        }.padding(25).frame(width:560).onChange(of:exceptions){value in prefs.set(value,forKey:"exceptions");Notice.dismiss()}
        .sheet(isPresented:$diagnostics){
            VStack(alignment:.leading,spacing:16){
                Text("Отчёт за сеанс").font(.headline)
                Text(verbatim:report).textSelection(.enabled).font(.system(.body,design:.monospaced))
                HStack{Button("Сохранить…"){
                    let p=NSSavePanel();p.nameFieldStringValue="Wing.txt"
                    if p.runModal() == .OK,let url=p.url {
                        do {try report.write(to:url,atomically:true,encoding:.utf8)} catch{Quick.feedback("Не удалось записать отчёт")}
                    }
                };Spacer();Button("Закрыть"){diagnostics=false}}
            }.padding(24).frame(width:400)
        }
    }
}

struct AccessStep:View {
    @State var trusted=AXIsProcessTrusted()
    var next:()->Void
    var body:some View{
        VStack(alignment:.leading,spacing:18){
            WingSignature(title:"НАСТРОЙКА")
            Spacer()
            Image(systemName:trusted ? "checkmark.circle":"accessibility").font(.system(size:42,weight:.light))
            Text("Универсальный доступ").font(.system(size:32,weight:.semibold))
            Text(trusted ? "Доступ включён. Wing может работать с текстом в поддерживаемых редакторах." : "Чтобы исправлять и заменять текст прямо в других приложениях, Wing нужно разрешение macOS.").font(.system(size:18)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !trusted {
                Text("1. Открой настройки и включи Wing в списке.\n2. Вернись сюда. Wing проверит доступ автоматически.").lineSpacing(5).font(.system(size:15))
            }
            Spacer()
            HStack(spacing:24){
                Button(trusted ? "Начать тренировку":"Открыть настройки macOS"){
                    if trusted {next()} else {WingPrivacy.request()}
                }.buttonStyle(.plain).foregroundStyle(.black).font(.headline).padding(.horizontal,18).frame(height:40).background(.white,in:RoundedRectangle(cornerRadius:11))
                if !trusted {Button("Тренировка без доступа",action:next).buttonStyle(.plain).foregroundStyle(.secondary)}
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(42)
        .onReceive(Timer.publish(every:1,on:.main,in:.common).autoconnect()){_ in trusted=AXIsProcessTrusted()}
    }
}
enum Spoken {
    static func say(_ message:String) {
        guard NSWorkspace.shared.isVoiceOverEnabled,!WingPrivacy.paused else{return}
        NSAccessibility.post(element:NSApp as Any,notification:.announcementRequested,userInfo:[.announcement:message,.priority:NSAccessibilityPriorityLevel.high.rawValue])
    }
}
