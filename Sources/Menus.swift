import AppKit

extension Wing {
    enum Command:Int,CaseIterable {
        case translate,correct,clipboard,pin,open,browser,clean,qr,layout,sampler,downloads,translateAll,correctAll,replaceAll
        var title:String {
            ["Перевести","Исправить раскладку","Буфер…","Закрепить или открепить","Открыть в приложении","Открыть в браузере","Убрать метки из ссылки","QR-код…","Сменить язык ввода","Пипетка","Загрузки","Перевести всё поле…","Исправить раскладку во всём поле","Заменить всё поле из буфера…"][rawValue]
        }
    }
    func applicationDockMenu(_ sender:NSApplication)->NSMenu? {
        let menu=NSMenu()
        guard let source=NSApp.mainMenu?.item(withTitle:"Команды")?.submenu else{return nil}
        for item in source.items {if let copy=item.copy() as? NSMenuItem {menu.addItem(copy)}}
        menu.addItem(withTitle:"Настройки…",action:#selector(show),keyEquivalent:",").target=self
        return menu
    }
    @objc func keysGuide(){
        let alert=NSAlert()
        alert.messageText="Управление Wing"
        let left=prefs.bool(forKey:"confirmLeft")
        alert.informativeText=[
            "Вызов · один вариант в разделе «Жест»","⌘⌘  /  ⌃⌃  /  ⌥⌘W, J или K  /  меню",
            "","Крыло","↑ ↓  Выбор     ↩ → Пробел  Выполнить","Tab  Буфер     L  Язык     Esc  Отмена",
            "","Буфер","Пробел  Просмотр     ⌥Пробел  При поиске","⌘↩  Выбрать     ⇧↩  Без оформления",
            "","Перевод и буфер",left ? "← Свайп влево или ↩  Подтвердить":"Свайп вправо → или ↩  Подтвердить","Обратный свайп или Esc  Отменить",
            "","Окна Wing","⌘,  Настройки     ⌘W  Закрыть     ⌘M  Свернуть","⌘H  Скрыть     ⌥⌘H  Скрыть другие     ⌘Q  Выход","⌘A / C / X / V  Выбор и буфер     ⌘Z / ⇧⌘Z  Отмена и повтор"
        ].joined(separator:"\n")
        NSApp.activate(ignoringOtherApps:true)
        alert.runModal()
    }
    func installMenus(){
        let bar=NSMenu()
        func submenu(_ title:String,_ parent:NSMenu)->NSMenu {
            let child=NSMenu(title:title)
            parent.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu=child
            return child
        }
        func item(_ menu:NSMenu,_ title:String,_ action:Selector,_ key:String="",_ target:AnyObject?=nil){
            menu.addItem(withTitle:title,action:action,keyEquivalent:key).target=target
        }
        func commands(_ menu:NSMenu){
            item(menu,"Сочетания клавиш…",#selector(keysGuide),"/",self)
            item(menu,"Вызвать Wing",#selector(toggle),"",self)
            for c in Command.allCases {
                if [.translate,.open,.layout,.translateAll].contains(c){menu.addItem(.separator())}
                let entry=menu.addItem(withTitle:c.title,action:#selector(command(_:)),keyEquivalent:"")
                entry.tag=c.rawValue;entry.target=self
            }
            menu.addItem(.separator())
            item(menu,"Проверить ввод…",#selector(showProbe),"",self)
        }
        let app=submenu("Wing",bar)
        item(app,"О программе Wing",#selector(NSApplication.orderFrontStandardAboutPanel(_:)),"",NSApp)
        app.addItem(.separator())
        item(app,"Настройки…",#selector(show),",",self)
        commands(submenu("Все команды",app))
        app.addItem(.separator())
        NSApp.servicesMenu=submenu("Службы",app)
        app.addItem(.separator())
        item(app,"Скрыть Wing",#selector(NSApplication.hide(_:)),"h",NSApp)
        item(app,"Скрыть остальные",#selector(NSApplication.hideOtherApplications(_:)),"h",NSApp)
        app.items.last?.keyEquivalentModifierMask=[.option,.command]
        item(app,"Показать все",#selector(NSApplication.unhideAllApplications(_:)),"",NSApp)
        app.addItem(.separator())
        item(app,"Завершить Wing",#selector(quit),"q",self)
        let edit=submenu("Правка",bar)
        for (title,key,action) in [("Отменить","z","undo:"),("Повторить","Z","redo:"),("Вырезать","x","cut:"),("Копировать","c","copy:"),("Вставить","v","paste:"),("Выделить всё","a","selectAll:")] {
            item(edit,title,NSSelectorFromString(action),key)
        }
        commands(submenu("Команды",bar))
        let windows=submenu("Окно",bar)
        item(windows,"Свернуть",#selector(NSWindow.performMiniaturize(_:)),"m")
        item(windows,"Закрыть",#selector(NSWindow.performClose(_:)),"w")
        NSApp.windowsMenu=windows
        NSApp.mainMenu=bar
        let tray=NSMenu()
        let build=Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"
        tray.addItem(withTitle:"Wing 0.1 · Сборка "+build,action:nil,keyEquivalent:"")
        tray.delegate=self
        commands(tray)
        tray.addItem(.separator())
        item(tray,"Настройки…",#selector(show),"",self)
        item(tray,"Завершить Wing",#selector(quit),"",self)
        status?.menu=tray
    }
    @objc func openStorage(){
        guard memory.locked else{return}
        NSApp.activate(ignoringOtherApps:true)
        memory.requestUnlock()
    }
    @objc func command(_ item:NSMenuItem){
        guard let c=Command(rawValue:item.tag) else{return}
        DispatchQueue.main.async {self.performCommand(c)}
    }
    func performCommand(_ c:Command){
        guard !WingPrivacy.blocked(4) else{return}
        switch c {
        case .layout:InputLanguage.select(InputLanguage.next);return
        case .sampler:Quick.color(memory);return
        case .downloads:NSWorkspace.shared.open(FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask)[0]);return
        default:break
        }
        if [.translateAll,.correctAll,.replaceAll].contains(c) {
            let field=Focus.read(beforeCaret:true,whole:true)
            guard field.whole,field.canWrite,let text=field.clip?.text else {
                Quick.feedback(field.secure ? "Защищённое поле":"Поле недоступно, пусто или больше 32 КБ")
                return
            }
            if c == .translateAll {LanguageTool.run(text,memory,focus:field);return}
            let value=c == .correctAll ? Quick.fullLayout(text):memory.current()?.text
            guard let value,value != text else{Quick.feedback("Нет текста для замены");return}
            Flyout.show(FieldPreview(field:field,value:value,correctionMemory:c == .correctAll ? memory:nil),height:390,at:field.anchor)
            return
        }
        let focus=Focus.read(beforeCaret:true)
        if focus.secure {Quick.feedback("Защищённое поле");return}
        if c == .clipboard {Flyout.history(memory,focus);return}
        if [.open,.browser,.clean,.qr].contains(c) {
            guard let link=focus.clip?.webLink ?? memory.current()?.webLink else{Quick.feedback("Нужна ссылка");return}
            switch c {
            case .open,.browser:LinkOpener.system.open(link,browserOnly:c == .browser)
            case .clean:if link.clean != nil {CleanPreview.show(link,memory)} else {Quick.feedback("Нет меток для удаления")}
            case .qr:QRCard.show(link.text)
            default:break
            }
            return
        }
        guard !focus.unknown else {showAccess();return}
        guard let clip=focus.clip ?? (focus.editing ? nil:memory.current()) else{Quick.feedback("Сначала выдели текст");return}
        switch c {
        case .translate:LanguageTool.run(clip.text,memory,focus:focus)
        case .correct:focus.review(clip.text,memory:memory)
        case .pin:memory.togglePin(clip.text)
        default:break
        }
    }
    func showAccess(){
        show()
        NotificationCenter.default.post(name:Notification.Name("WingAccess"),object:nil)
    }
    @objc func showProbe(){
        if probe==nil {probe=InputProbe()}
        NSApp.activate(ignoringOtherApps:true)
        probe?.window.makeKeyAndOrderFront(nil)
        probe?.window.makeFirstResponder(probe?.text)
        probe?.text.currentEditor()?.selectedRange=NSRange(location:probe?.text.stringValue.utf16.count ?? 0,length:0)
    }
}

final class InputProbe {
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:440,height:238),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    let text=NSTextField(string:"ghbdtn")
    let secret=NSSecureTextField()
    init(){
        window.title="Проверка ввода";window.isReleasedWhenClosed=false
        window.center()
        let label=NSTextField(wrappingLabelWithString:"Нажми ⌘ дважды для исправления. Для перевода введи фразу и вызови Wing.")
        let note=NSTextField(wrappingLabelWithString:"В защищённом поле Wing не открывается. Оставь это поле пустым.")
        secret.placeholderString="Защищённое поле"
        for (view,y) in [(label,174),(text,132),(note,65),(secret,23)] {
            view.frame=NSRect(x:24,y:y,width:392,height:view===label || view===note ? 42:30)
            window.contentView?.addSubview(view)
        }
    }
    func focus(whole:Bool=false)->Focus? {
        guard window.isVisible,let editor=window.firstResponder as? NSTextView else{return nil}
        if editor===secret.currentEditor() {return Focus(secure:true)}
        guard editor===text.currentEditor() else{return nil}
        let r=editor.selectedRange()
        var f=Focus.fromValue(editor.string,CFRange(location:r.location,length:r.length),whole:whole)
        f.local=editor
        return f
    }
}
