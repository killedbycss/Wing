import SwiftUI

struct Dashboard:View {
    @ObservedObject var memory:Memory
    @AppStorage("autoOpenWingArchive") var autoArchive=false
    @AppStorage("intro07") var ready=false
    @AppStorage("windowStyle") var windowStyle=0
    @AppStorage("dockIcon") var dockIcon=0
    @AppStorage("snow") var snow=false
    @State var autoIcon=Paint.autoIcon
    var theme:Int {dockIcon==0 ? autoIcon:dockIcon-1}
    @AppStorage("haptic") var haptic=true
    @AppStorage("offerZoom") var offerZoom=true
    @AppStorage("offerShelf") var offerShelf=false
    @AppStorage("capture") var capture=false
    @AppStorage("persist") var persist=false
    @AppStorage("offerTranslate") var offer=false
    @AppStorage("deletions") var deletions=false
    @AppStorage("reverse") var reverse=true
    @AppStorage("qr") var qr=false
    @AppStorage("muteCopy") var muteCopy=true
    @AppStorage("silentUndo") var silentUndo=true
    @AppStorage("hideSuccess") var hideSuccess=true
    @State var training=false
    @State var tab=AXIsProcessTrusted() ? 0:3
    @State var privacy=false
    @State var appearanceMore=false
    @State var dictionary=false
    @State var query=""
    @State var clearing=false
    @State var trusted=AXIsProcessTrusted()
    @State var tested=false
    var tint:Color {.primary}
    let tabs=["Жест","Буфер","Оформление","Доступ","Команды","Расписание"]
    let icons=["hand.draw","doc.on.clipboard","paintpalette","lock.shield","slider.horizontal.3","calendar.badge.clock"]
    var body:some View {
        Group {
            if training {LessonView(lesson:memory.lesson,done:{training=false})} else if ready { settings } else { intro }
        }.frame(width:750,height:518)
            .onReceive(NotificationCenter.default.publisher(for:Notification.Name("WingAccess"))){_ in ready=true;training=false;tab=3;trusted=AXIsProcessTrusted()}
            .onChange(of:memory.incoming){v in if v != nil {ready=true;training=false;tab=5}}
            .onChange(of:tab){memory.lesson.resetKey();prefs.set($0,forKey:"activeTab")}
            .onAppear{prefs.set(tab,forKey:"activeTab")}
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
        Welcome(lesson:memory.lesson){ready=true;tab=AXIsProcessTrusted() ? 0:3;memory.lesson.reset()}
    }
    var settings:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                ForEach([3,0,4,1,5,2],id:\.self){i in
                    Button {tab=i} label:{
                        VStack(spacing:4){Image(systemName:i==3 && !trusted ? "exclamationmark.circle.fill":icons[i]).foregroundStyle(i==3 && !trusted ? Color.orange:Color.primary).font(.system(size:19)).frame(height:23);Text(tabs[i]).font(.system(size:12,weight:.medium))}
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
                    GesturePage(lesson:memory.lesson,haptic:$haptic,demo:{training=true})
                case 1:history
                case 2:
                    VStack(spacing:16){
                        Text("Оформление окна").font(.headline)
                        Picker("Окно",selection:$windowStyle){
                            Text("Как в macOS").tag(0);Text("Светлое").tag(1);Text("Тёмное").tag(2)
                        }.labelsHidden().pickerStyle(.segmented)
                        Divider()
                        Text("Значок в Dock").font(.headline)
                        picker
                        Text("«Авто» подбирает значок под стиль macOS.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        Divider()
                        Button("Размер, сторона и подсказки…"){appearanceMore=true}.sheet(isPresented:$appearanceMore){DisplayOptions()}
                        Toggle("Снег в панели настроек",isOn:$snow).toggleStyle(.switch).controlSize(.small)
                    }.frame(width:390).multilineTextAlignment(.center)
                case 4:VStack(spacing:5){ActionPage();Button("Словарь и защищённые термины…"){dictionary=true}.sheet(isPresented:$dictionary){GlossaryView()}}
                case 5:SchedulePage(memory:memory)
                default:access
                }
            }.padding(tab==0 ? 0:30).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
    var history:some View {
        Group {
            VStack(spacing:9){
                TextField("Поиск в буфере",text:$query).textFieldStyle(.roundedBorder).controlSize(.large)
                let filtered=memory.rows.filter{memory.search($0,query)}
                if filtered.isEmpty {
                    VStack(spacing:12){
                        Image(systemName:"doc.on.clipboard").font(.system(size:31))
                        Text(query.isEmpty ? "Скопируй текст, фото или файл":"Совпадений нет")
                    }.foregroundStyle(.secondary).frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing:0){
                            ForEach(filtered){r in boardRow(r);Divider()}
                        }
                    }
                }
                Divider()
                HStack {
                    Button("Открыть буфер"){Flyout.history(memory,Focus())}
                    Spacer()
                    Button("Очистить историю"){clearing=true}.disabled(memory.items.isEmpty && memory.objects.isEmpty)
                }
            }.padding(12).background(.background,in:RoundedRectangle(cornerRadius:16)).frame(width:376)
            .onAppear{memory.watchBoard(true)}.onDisappear{memory.watchBoard(false)}
            .onReceive(NotificationCenter.default.publisher(for:NSWindow.didBecomeKeyNotification)){note in
                guard let window=note.object as? NSWindow,window === (NSApp.delegate as? Wing)?.win else{return}
                memory.refreshBoard()
            }
            .confirmationDialog("Забыть историю Wing? Закрепления и буфер macOS сохранятся.",isPresented:$clearing){
                Button("Очистить",role:.destructive){memory.items=[];memory.objects=[];memory.save();memory.message=""}
            }
            VStack(alignment:.leading,spacing:11){
                title("Буфер")
                if memory.locked {Button("Разблокировать архив…"){memory.requestUnlock()}}
                Toggle("Запоминать копии",isOn:$capture)
                Text("Метка macOS у текущей копии. Для файлов сохраняется путь к оригиналу.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Divider()
                Toggle("Подсказки при копировании",isOn:Binding(get:{!muteCopy},set:{muteCopy = !$0;Notice.dismiss(.copy)}))
                if !muteCopy {
                    Toggle("Ссылки и другие копии",isOn:$offerShelf).onChange(of:offerShelf){_ in Notice.dismiss(.copy)}
                    Toggle("Встречи Zoom",isOn:$offerZoom).onChange(of:offerZoom){_ in Notice.dismiss(.copy)}
                }
                Toggle("Возврат после замены",isOn:Binding(get:{!silentUndo},set:{silentUndo = !$0}))
                Toggle("Подтверждения действий",isOn:Binding(get:{!hideSuccess},set:{hideSuccess = !$0}))
                Divider()
                HStack{Button("Экспорт…"){memory.backup(false)};Button("Импорт…"){memory.backup(true)}}
                if !memory.message.isEmpty {Text(memory.message).font(.caption).foregroundStyle(.secondary).lineLimit(2)}
            }.toggleStyle(.switch).controlSize(.small).frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    func boardRow(_ r:BoardRecord)->some View {
        HStack(spacing:9){
            BoardIcon(record:r).onDrag{r.provider()}
            VStack(alignment:.leading,spacing:4){
                Text(verbatim:memory.name(r)).lineLimit(1).truncationMode(.middle)
                Text(verbatim:memory.subtitle(r)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Button{memory.pin(r)}label:{Image(systemName:memory.pinned(r) ? "pin.fill":"pin")}.disabled(!r.reusable).help("Закрепить или открепить")
            Button{memory.select(r)}label:{Image(systemName:"doc.on.doc")}.help("Скопировать в macOS")
            Button{memory.forget(r)}label:{Image(systemName:"xmark.circle")}.disabled(memory.pinned(r) || r.id==memory.live?.id).help("Забыть")
        }.buttonStyle(.borderless).padding(.vertical,9).padding(.horizontal,4)
    }
    var access:some View {
        HStack(alignment:.top,spacing:27){
            VStack(alignment:.leading,spacing:15){
                title("Универсальный доступ")
                Text("Версия 0.1 · Сборка "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—")).font(.caption).foregroundStyle(.secondary)
                Label(trusted ? "Доступ включён":"Доступ выключен",systemImage:trusted ? "checkmark.circle.fill":"lock")
                    .font(.headline)
                note(trusted ? "В поддерживаемых редакторах выбери в меню «Перевести всё поле…»." : "Включи Wing в системных настройках. macOS может попросить подтвердить изменение. Повторить можно здесь.")
                if !trusted {
                    HStack{
                        Button("Включить доступ…"){
                            WingPrivacy.request()
                            trusted=AXIsProcessTrusted()
                        }
                        Button("Показать Wing"){NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])}
                    }
                    Text("Если доступ уже включён, удали старую запись Wing и добавь установленную копию заново.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                HStack {
                    Button("Проверить доступ"){trusted=AXIsProcessTrusted();tested=true}
                    Button("Проверить ввод…"){(NSApp.delegate as? Wing)?.showProbe()}
                }
                if tested {Text(trusted ? "macOS подтвердила доступ":"macOS не подтвердила доступ").font(.caption)}
                Divider()
                note("Без доступа выдели текст и выбери «Службы» → «Wing» в меню редактора.")
            }.frame(width:315,alignment:.leading)
            Divider()
            VStack(alignment:.leading,spacing:14){
                HStack{title("Память");Spacer();Button("Приватность…"){privacy=true}.sheet(isPresented:$privacy){PrivacyView()}}
                Toggle("Перевод при смене раскладки",isOn:$offer).disabled(!trusted && !offer)
                note("Предлагать перевод выделения или строки перед курсором.")
                if memory.locked {Button("Открыть архив…"){memory.requestUnlock()}}
                else if memory.hasArchive {Toggle("Открывать архив при запуске",isOn:$autoArchive)}
                Toggle("Хранить после выхода",isOn:$persist).disabled(memory.locked).onChange(of:persist){_ in memory.save()}
                note("До 40 текстовых копий. Закрепления хранятся отдельно. Остальные файлы и фото забываются при выходе.")
                Toggle("Удалённое в TextEdit",isOn:$deletions).disabled(!trusted && !deletions).onChange(of:deletions){v in if !v {memory.removal=nil;memory.watcher=DeletionWatch()}}
                note("Удерживай выделение секунду перед удалением. Wing сохранит его на 10 минут.")
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.font(.system(size:13))
    }
}
