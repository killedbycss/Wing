import SwiftUI

struct PinDetails:Codable {
    var name="",group=""
}
extension Memory {
    func name(_ r:BoardRecord)->String {
        if let value=labels[r.key]?.name,!value.isEmpty,pinned(r) {return value}
        return r.title
    }
    func group(_ r:BoardRecord)->String {
        pinned(r) ? labels[r.key]?.group ?? "":""
    }
    func search(_ r:BoardRecord,_ query:String)->Bool {
        r.matches(query) || name(r).localizedCaseInsensitiveContains(query) || group(r).localizedCaseInsensitiveContains(query)
    }
    func label(_ r:BoardRecord,as info:PinDetails){
        guard !locked else{return}
        var next=labels
        next[r.key]=info
        next=next.filter{pair in pins.contains{BoardRecord.string($0).key==pair.key} || pinnedObjects.contains{$0.key==pair.key}}
        do{
            let data=try Vault.seal(JSONEncoder().encode(next),storageKey(),"metadata")
            prefs.set(data,forKey:"sealedMetadata")
            labels=next
        }catch{Quick.feedback("Не удалось сохранить название")}
    }
    func enqueue(_ values:[BoardRecord]){
        queue=values.filter{$0.reusable}
    }
    func advanceQueue(){
        guard let next=queue.first,!WingPrivacy.blocked(4) else{return}
        let focus=Focus.read(beforeCaret:true)
        guard !focus.secure else{return}
        if select(next,focus:focus) {queue.removeFirst()}
    }
    func repair(_ r:BoardRecord){
        guard let i=r.files.firstIndex(where:{!FileManager.default.fileExists(atPath:$0.path)}) else{return}
        Flyout.active?.dismiss()
        let panel=NSOpenPanel()
        let file=r.files[i]
        panel.message="Найди "+file.lastPathComponent
        NSApp.activate(ignoringOtherApps:true)
        guard panel.runModal() == .OK,let url=panel.url else{return}
        guard file.lastPathComponent==url.lastPathComponent else{Quick.feedback("Имя файла отличается");return}
        if let sizes=r.sizes,sizes.indices.contains(i),let old=sizes[i] {
            guard BoardRecord.size(url)==old else {Quick.feedback("Размер файла отличается");return}
        } else {
            let a=NSAlert()
            a.messageText="Размер оригинала неизвестен"
            a.informativeText=url.path
            a.addButton(withTitle:"Использовать файл");a.addButton(withTitle:"Отмена")
            guard a.runModal() == .alertFirstButtonReturn else{return}
        }
        var paths=r.files;paths[i]=url
        guard let replacement=BoardRecord.parts(paths.map{[NSPasteboard.PasteboardType.fileURL.rawValue:Data($0.absoluteString.utf8)]}) else{return}
        if pinned(r) {
            let metadata=labels[r.key]
            guard !pinned(replacement) else{return}
            var next=pinnedObjects
            if let index=next.firstIndex(where:{$0.id==r.id}) {next[index]=replacement}
            guard writeObjects(next) else{return}
            if let metadata {label(replacement,as:metadata)}
        }
        if let j=objects.firstIndex(where:{$0.id==r.id}) {objects[j]=replacement}
        if !pinned(replacement) && !objects.contains(where:{$0.id==replacement.id}) {remember(replacement)}
        Quick.feedback("Путь обновлён")
    }
}

struct BatchView:View {
    @Binding var values:[BoardRecord]
    let memory:Memory
    var back:()->Void
    @State private var separator="\n"
    @State private var merging=false
    var joined:String {values.compactMap(\.plain).joined(separator:separator)}
    var body:some View {
        VStack(spacing:12){
            HStack{
                Button(action:back){Image(systemName:"chevron.left")}
                Text(merging ? "Итоговый текст":"Порядок вставки").font(.headline)
                Spacer()
                Button("Очистить"){values=[];back()}
            }
            if merging {
                Picker("Разделитель",selection:$separator){
                    Text("Строка").tag("\n");Text("Абзац").tag("\n\n");Text("Пробел").tag(" ");Text("Запятая").tag(", ")
                }.labelsHidden().pickerStyle(.segmented)
                ScrollView{Text(verbatim:joined).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
                Spacer()
                HStack{Button("Порядок"){merging=false};Spacer();Button("Копировать"){memory.copy(joined);Flyout.active?.dismiss()}}
            } else {
                ScrollView {
                    VStack(spacing:9){
                        ForEach(Array(values.enumerated()),id:\.element.id){i,r in
                            HStack{
                                Text("\(i+1)").foregroundStyle(.secondary)
                                Text(memory.name(r)).lineLimit(1);Spacer()
                                Button{if i>0 && values.indices.contains(i){values.swapAt(i,i-1)}}label:{Image(systemName:"chevron.up")}.disabled(i==0)
                                Button{values.removeAll{$0.id==r.id};if values.isEmpty{back()}}label:{Image(systemName:"minus")}
                            }
                        }
                    }
                }
                Spacer()
                Text("После запуска выбирай «Следующий из очереди» в строке меню Wing.").font(.caption).foregroundStyle(.secondary)
                HStack{
                    Button("Объединить"){merging=true}.disabled(values.contains{$0.plain==nil})
                    Spacer()
                    Button("В очередь"){memory.enqueue(values);Flyout.active?.dismiss()}.disabled(values.isEmpty)
                }
            }
        }.padding(15)
    }
}

struct PinEditor:View {
    var record:BoardRecord
    let memory:Memory
    var close:()->Void
    @State var info=PinDetails()
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            Text("Закрепление").font(.headline)
            Text(record.title).lineLimit(1).foregroundStyle(.secondary)
            TextField("Короткое название",text:$info.name)
            TextField("Коллекция или проект",text:$info.group)
            HStack{Button("Отмена",action:close);Spacer();Button("Сохранить"){
                memory.label(record,as:info);close()
            }.keyboardShortcut(.defaultAction)}
        }.padding(18).onAppear{info=memory.labels[record.key] ?? PinDetails()}
    }
}
