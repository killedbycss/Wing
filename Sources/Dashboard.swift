import SwiftUI

struct Dashboard:View {
    @ObservedObject var memory:Memory
    let open:(Bool)->Void
    @AppStorage("intro07") var ready=false
    @AppStorage("windowStyle") var windowStyle=0
    @AppStorage("dockIcon") var dockIcon=0
    @AppStorage("snow") var snow=false
    @State var autoIcon=Paint.autoIcon
    var theme:Int {dockIcon==0 ? autoIcon:dockIcon-1}
    @AppStorage("haptic") var haptic=true
    @AppStorage("offerShelf") var offerShelf=false
    @AppStorage("capture") var capture=false
    @AppStorage("persist") var persist=false
    @AppStorage("offerTranslate") var offer=false
    @AppStorage("deletions") var deletions=false
    @AppStorage("reverse") var reverse=true
    @AppStorage("qr") var qr=false
    @State var tab=0
    @State var query=""
    @State var clearing=false
    @State var trusted=AXIsProcessTrusted()
    @State var tested=false
    var tint:Color {.primary}
    let tabs=["Жест","Буфер","Оформление","Доступ","Команды"]
    let icons=["hand.draw","doc.on.clipboard","paintpalette","lock.shield","slider.horizontal.3"]
    var body:some View {
        Group {
            if ready { settings } else { intro }
        }.frame(width:750,height:518)
            .onReceive(NotificationCenter.default.publisher(for:Notification.Name("WingAccess"))){_ in ready=true;tab=3;trusted=AXIsProcessTrusted()}
            .onChange(of:tab){memory.lesson.resetKey();prefs.set($0,forKey:"activeTab")}
            .onAppear{prefs.set(0,forKey:"activeTab")}
            .background(Color(nsColor:.windowBackgroundColor))
            .tint(.primary)
            .onChange(of:windowStyle){_ in apply()}
            .onChange(of:dockIcon){_ in apply()}
            .onChange(of:autoIcon){_ in apply()}
            .onAppear{apply()}
            .onReceive(Timer.publish(every:3,on:.main,in:.common).autoconnect()){_ in
                if tab==3 {trusted=AXIsProcessTrusted()}
                if dockIcon==0 && autoIcon != Paint.autoIcon {autoIcon=Paint.autoIcon}
            }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in trusted=AXIsProcessTrusted()}
    }
    func apply(){
        NSApp.appearance=windowStyle==0 ? nil:NSAppearance(named:windowStyle==1 ? .aqua:.darkAqua)
        NSApp.applicationIconImage = theme==0 && dockIcon==0 ? nil:Paint.windows[theme]
    }
    var picker:some View {
        HStack(spacing:8){
            ForEach(0..<4,id:\.self){i in
                Button {withAnimation(.easeInOut(duration:0.22)){dockIcon=i}} label:{
                    VStack(spacing:8){
                        if i==0 {Image(systemName:"circle.lefthalf.filled").font(.system(size:23)).frame(width:46,height:46)}
                        else {Porthole(theme:i-1).frame(width:46,height:46)}
                        Text(i==0 ? "Авто":Paint.names[i-1]).font(.system(size:11,weight:.medium))
                    }.frame(width:72,height:84)
                        .background(dockIcon==i ? Color.primary.opacity(0.055):.clear,in:RoundedRectangle(cornerRadius:12))
                        .overlay(RoundedRectangle(cornerRadius:12).stroke(dockIcon==i ? Color.primary.opacity(0.45):.clear))
                }.buttonStyle(.plain)
            }
        }
    }
    func title(_ s:String)->some View {
        Text(s).font(.system(size:24,weight:.semibold)).fixedSize(horizontal:false,vertical:true)
    }
    func note(_ s:String)->some View {
        Text(s).font(.system(size:14)).foregroundStyle(.secondary).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
    }
    var intro:some View {
        LessonView(lesson:memory.lesson){ready=true;tab=AXIsProcessTrusted() ? 0:3;memory.lesson.reset()}
    }
    var settings:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                ForEach([0,4,1,2,3],id:\.self){i in
                    Button {tab=i} label:{
                        VStack(spacing:4){Image(systemName:icons[i]).font(.system(size:19)).frame(height:23);Text(tabs[i]).font(.system(size:12,weight:.medium))}
                            .frame(width:102,height:54).foregroundStyle(i==tab ? tint:Color.secondary)
                            .background(i==tab ? tint.opacity(0.11):.clear,in:RoundedRectangle(cornerRadius:11))
                    }.buttonStyle(.plain)
                }
            }.padding(.top,16).padding(.bottom,9).frame(maxWidth:.infinity)
                .background {if snow {Snow()}}
            Divider()
            HStack(spacing:32){
                switch tab {
                case 0:
                    GesturePage(lesson:memory.lesson,haptic:$haptic,demo:{open(true)},result:memory.practice)
                case 1:history
                case 2:
                    VStack{
                        Porthole(theme:theme).id(theme).frame(width:222,height:222)
                        Text(Paint.names[theme]).foregroundStyle(.secondary)
                    }.frame(width:284)
                    VStack(alignment:.leading,spacing:14){
                        Text("Оформление окна").font(.headline)
                        Picker("Окно",selection:$windowStyle){
                            Text("Как в macOS").tag(0);Text("Светлое").tag(1);Text("Тёмное").tag(2)
                        }.labelsHidden().pickerStyle(.segmented)
                        Divider()
                        Text("Значок в Dock").font(.headline)
                        picker
                        Text("«Авто» следует за стилем значков macOS независимо от цвета окна.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        Divider()
                        Toggle("Новогодний режим · снег в меню",isOn:$snow).toggleStyle(.switch).controlSize(.small)
                        Button("Повторить знакомство"){ready=false}
                    }
                case 4:ActionPage()
                default:access
                }
            }.padding(tab==0 ? 0:30).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
    var history:some View {
        Group {
            VStack(spacing:9){
                TextField("Поиск в буфере",text:$query).textFieldStyle(.roundedBorder).controlSize(.large)
                let filtered = (memory.pins.map{Clip(text:$0)} + memory.items.filter{!memory.pins.contains($0.text)}).filter{query.isEmpty || $0.text.localizedCaseInsensitiveContains(query)}
                if filtered.isEmpty {
                    VStack(spacing:14){
                        Image(systemName:"square.on.square.dashed").font(.system(size:36)).foregroundStyle(tint)
                        Text(query.isEmpty ? "Буфер пока пуст":"Совпадений нет").font(.headline)
                        if query.isEmpty {Button("Взять из буфера macOS"){memory.read()}}
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing:0){
                            ForEach(filtered){c in
                                HStack{
                                    Image(systemName:c.deleted ? "delete.left":c.url==nil ? "text.alignleft":"link").foregroundStyle(tint).frame(width:22)
                                    VStack(alignment:.leading){
                                        Text(c.title).lineLimit(1)
                                        if memory.pins.contains(c.text){Text("Закреплено").font(.caption)}else{Text(c.date,style:.time).font(.caption).foregroundStyle(.secondary)}
                                    }
                                    Spacer()
                                    Button{memory.togglePin(c.text)} label:{Image(systemName:memory.pins.contains(c.text) ? "pin.fill":"pin")}.help("Закрепить или открепить")
                                    Button{memory.copy(c.text)} label:{Image(systemName:"doc.on.doc")}.help("Копировать")
                                    Button{memory.items.removeAll{$0.id==c.id};memory.save()} label:{Image(systemName:"xmark.circle")}.help("Забыть").disabled(memory.pins.contains(c.text))
                                }.buttonStyle(.borderless).padding(10)
                                Divider()
                            }
                        }
                    }
                }
                Divider()
                HStack {Button("Добавить копию"){memory.read()};Spacer();Button("Очистить"){clearing=true}.disabled(memory.items.isEmpty)}
            }.padding(12).background(.background,in:RoundedRectangle(cornerRadius:16)).frame(width:380)
                .confirmationDialog("Забыть всю историю Wing?",isPresented:$clearing){Button("Забыть всё",role:.destructive){memory.items=[];memory.save();memory.message=""}}
            VStack(alignment:.leading,spacing:15){
                
                title("Буфер")
                if memory.locked {Button("Разблокировать архив…"){memory.unlock()}}
                Toggle("Запоминать копии",isOn:$capture).toggleStyle(.switch)
                Toggle("Подсказка после копирования",isOn:$offerShelf).toggleStyle(.switch)
                note("В меню Wing нажми Tab для поиска. До 40 записей. Хранение — в «Доступе».")
                Button("Вызвать Wing"){open(false)}.controlSize(.large)
                note("↑ ↓  выбор    →  выполнить\n←  отмена    ↩  выполнить    esc  выход")

                HStack{Button("Экспорт…"){memory.backup(false)};Button("Импорт…"){memory.backup(true)}}
                Text(memory.message).font(.caption).foregroundStyle(tint)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    var access:some View {
        HStack(alignment:.top,spacing:27){
            VStack(alignment:.leading,spacing:15){
                title("Работа с текстом")
                Text("Версия 0.1 · Сборка "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—")).font(.caption).foregroundStyle(.secondary)
                Label(trusted ? "Доступ включён":"Доступ выключен",systemImage:trusted ? "checkmark.circle.fill":"lock")
                    .font(.headline)
                note(trusted ? "Все строки доступны через меню «Перевести всё поле…»." : "Для чтения поля и быстрой вставки добавь эту копию Wing в «Универсальный доступ».")
                if !trusted {
                    HStack{
                        Button("Разрешить…"){
                            trusted=AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
                            if !trusted {NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)}
                        }
                        Button("Показать Wing"){NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])}
                    }
                    Text("После обновления удали старую запись Wing в списке доступа и добавь файл из Finder, если переключатель уже включён.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                HStack {
                    Button("Проверить доступ"){trusted=AXIsProcessTrusted();tested=true}
                    Button("Проверить ввод…"){(NSApp.delegate as? Wing)?.showProbe()}
                }
                if tested {Text(trusted ? "macOS подтвердила доступ":"macOS не подтвердила доступ").font(.caption)}
                Divider()
                note("Без разрешения выдели текст в редакторе и выбери «Службы» → «Wing» в меню приложения.")
            }.frame(width:315,alignment:.leading)
            Divider()
            VStack(alignment:.leading,spacing:14){
                title("Память и перевод")
                Toggle("Перевод при смене раскладки",isOn:$offer).disabled(!trusted && !offer)
                note("Предлагать перевод выделения или строки перед курсором.")
                Toggle("Хранить после выхода",isOn:$persist).disabled(memory.locked).onChange(of:persist){_ in memory.save()}
                note("История зашифрована на Mac. Выключение удаляет архив.")
                Toggle("Удалённое в TextEdit",isOn:$deletions).disabled(!trusted && !deletions).onChange(of:deletions){v in if !v {memory.items.removeAll{$0.deleted}}}
                note("Удерживай выделение секунду перед удалением. Wing сохранит его на 10 минут.")
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.font(.system(size:13))
    }
}
