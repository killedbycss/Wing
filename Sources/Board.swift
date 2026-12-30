import SwiftUI
import UniformTypeIdentifiers
import CryptoKit
import ImageIO

// One row corresponds to one copy operation, including multi-item copies.
// Files remain references. No file contents are archived by Wing.
struct BoardRecord: Codable, Identifiable {
    enum Kind:String,Codable { case text, formatted, files, pictures, figma, object, unavailable }
    let id:String
    let kind:Kind
    let title:String
    let info:String
    let plain:String?
    let payload:[[String:Data]]
    let files:[URL]
    let date:Date
    var sizes:[Int?]?=nil

    static let limit=24*1024*1024
    var bytes:Int {payload.reduce(0){$0+$1.values.reduce(0){$0+$1.count}}}
    var reusable:Bool {kind != .unavailable}
    var isText:Bool {kind == .text}
    var symbol:String {
        switch kind {
        case .text: return ClipboardKind.icon(plain ?? "")
        case .formatted:return "textformat"
        case .pictures:return "photo.on.rectangle"
        case .files:return "doc.on.doc"
        case .figma:return "square.on.square.dashed"
        case .object:return "cube"
        case .unavailable:return "exclamationmark.circle"
        }
    }
    func matches(_ query:String)->Bool {
        query.isEmpty || [title,info,plain ?? ""].contains{$0.localizedCaseInsensitiveContains(query)}
            || files.contains{$0.lastPathComponent.localizedCaseInsensitiveContains(query)}
    }

    static func string(_ text:String,date:Date=Date())->Self {
        let clip=Clip(text:text)
        let label=clip.webLink?.url?.host ?? (DataAction.detect(text)?.title ?? "Текст")
        return Self(id:"text:"+text,kind:.text,title:clip.title,info:label,plain:text,payload:[],files:[],date:date)
    }

    static func capture(_ board:NSPasteboard)->Self? {
        let version=board.changeCount
        guard Memory.readable(board),let items=board.pasteboardItems,!items.isEmpty else{return nil}
        let unavailable=Self(id:"live-\(version)",kind:.unavailable,title:"Оригинал в macOS",
                             info:"Для вставки нажми ⌘V",plain:nil,payload:[],files:[],date:Date())
        guard items.count<=128 else{return unavailable}
        var data=[[String:Data]](), files=[URL](), size=0
        var images=0, figma=false, rich=false, custom=false
        let text=items.count==1 ? Memory.clip(from:board)?.text:nil
        var hash=SHA256()
        for item in items {
            var representations=[String:Data]()
            let types=item.types
            if types.contains(where:{Memory.hidden($0)}) {return nil}
            let file=item.string(forType:.fileURL).flatMap(URL.init(string:))
            if let file,file.isFileURL {files.append(file)}
            if types.contains(where:{$0.rawValue.lowercased().contains("figma")}) {figma=true}
            if types.contains(where:{UTType($0.rawValue)?.conforms(to:.image)==true}) {images+=1}
            for type in types.sorted(by:{$0.rawValue<$1.rawValue}) {
                let key=type.rawValue
                if key.localizedCaseInsensitiveContains("promise") || key.contains("NSPasteboardItem") {continue}
                if file?.isFileURL == true && type != .fileURL {continue}
                if type == .html || type == .rtf || type == .rtfd {rich=true}
                if ![NSPasteboard.PasteboardType.string,.URL].contains(type),
                   !key.hasPrefix("public.utf"),!key.hasPrefix("com.apple."),!key.hasPrefix("dyn.") {
                    custom=true
                }
                guard let value=item.data(forType:type) else{continue}
                size+=value.count
                guard size<=limit else{return unavailable}
                representations[key]=value
                hash.update(data:Data("\(data.count):\(key.utf8.count):\(key):\(value.count):".utf8))
                hash.update(data:value)
                if type == .html && value.count<8*1024*1024 &&
                    value.range(of:Data("<!--(figma".utf8)) != nil {figma=true}
            }
            guard !representations.isEmpty else{return unavailable}
            data.append(representations)
        }
        guard version==board.changeCount else{return nil}
        let id=Data(hash.finalize()).base64EncodedString()
        let kind:Kind, title:String, info:String
        let amount:String
        if size<1024 {amount=String(size)+" Б"}
        else {
            let divisor:Double=size<1024*1024 ? 1024:1048576
            amount=(Double(size)/divisor).formatted(.number.precision(.fractionLength(0...1)))+(divisor==1024 ? " КБ":" МБ")
        }
        if !files.isEmpty {
            kind = .files
            let allImages=files.allSatisfy{UTType(filenameExtension:$0.pathExtension)?.conforms(to:.image)==true}
            title=files[0].lastPathComponent+(files.count>1 ? "  +\(files.count-1)":"")
            info=files.count>1 ? (allImages ? "Изображений":"Файлов")+" · \(files.count)" :
                (UTType(filenameExtension:files[0].pathExtension)?.localizedDescription ?? "Файл")
        } else if figma {
            kind = .figma;title="Объект Figma";info="Figma · "+amount
        } else if images>0 {
            kind = .pictures
            title=images==1 ? "Изображение":"Изображений · \(images)"
            info=amount
        } else if let text {
            if !rich && !custom {return .string(text)}
            kind = .formatted;title=Clip(text:text).title;info="С оформлением · "+amount
        } else {
            kind = .object
            title=items.count==1 ? "Объект":"Объектов · \(items.count)"
            let name=items.first?.types.first?.rawValue ?? ""
            info=(UTType(name)?.localizedDescription ?? name)+" · "+amount
        }
        return Self(id:id,kind:kind,title:title,info:info,plain:kind == .formatted ? text:nil,
                    payload:data,files:files,date:Date(),sizes:files.map(Self.size))
    }

    func restore(to board:NSPasteboard)->Bool {
        guard reusable,files.allSatisfy({$0.isFileURL && FileManager.default.fileExists(atPath:$0.path)}) else{return false}
        if isText,let plain {
            board.clearContents()
            return board.setString(plain,forType:.string)
        }
        guard !payload.isEmpty else{return false}
        var output=[NSPasteboardItem]()
        for values in payload {
            let item=NSPasteboardItem()
            for (type,data) in values {
                guard item.setData(data,forType:.init(type)) else{return false}
            }
            output.append(item)
        }
        board.clearContents()
        return board.writeObjects(output)
    }

    func preview()->NSImage? {
        if let file=files.first {
            if UTType(filenameExtension:file.pathExtension)?.conforms(to:.image)==true,
               (try? file.resourceValues(forKeys:[.isUbiquitousItemKey,.isRegularFileKey]).isRegularFile)==true,
               (try? file.resourceValues(forKeys:[.isUbiquitousItemKey]).isUbiquitousItem) != true,
               let src=CGImageSourceCreateWithURL(file as CFURL,nil),
               let thumb=CGImageSourceCreateThumbnailAtIndex(src,0,[
                kCGImageSourceThumbnailMaxPixelSize:108,
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary){
                return NSImage(cgImage:thumb,size:.zero)
            }
            return NSWorkspace.shared.icon(forFile:file.path)
        }
        for (key,value) in payload.first ?? [:] where UTType(key)?.conforms(to:.image)==true {
            let options:[CFString:Any]=[kCGImageSourceThumbnailMaxPixelSize:108,
                                       kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceCreateThumbnailWithTransform:true]
            if let src=CGImageSourceCreateWithData(value as CFData,nil),
               let thumb=CGImageSourceCreateThumbnailAtIndex(src,0,options as CFDictionary) {
                return NSImage(cgImage:thumb,size:.zero)
            }
        }
        return nil
    }
}

struct BoardIcon:View {
    let record:BoardRecord
    @State private var preview:NSImage?
    var body:some View {
        Group {
            if let preview {
                Image(nsImage:preview).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:4))
            } else {
                Image(systemName:record.symbol).font(.system(size:16,weight:.medium))
            }
        }.frame(width:28,height:28).onAppear{preview=record.preview()}.id(record.id)
    }
}

extension Memory {
    static let mediaURL=archiveURL.deletingLastPathComponent().appendingPathComponent("Objects.wing")
    var rows:[BoardRecord] {
        var seen=Set<String>()
        let history=items.map{BoardRecord.string($0.text,date:$0.date)}+objects
        let pinned=pinnedObjects+pins.map{BoardRecord.string($0)}
        let grouped=pinned.sorted {group($0).localizedStandardCompare(group($1)) == .orderedAscending}
        let merged=[live].compactMap{$0}+grouped+history.sorted{$0.date>$1.date}
        return merged.filter{seen.insert($0.id).inserted}
    }
    func pinned(_ r:BoardRecord)->Bool {
        if r.isText,let text=r.plain{return pins.contains(text)}
        return pinnedObjects.contains{$0.id==r.id}
    }
    func subtitle(_ record:BoardRecord)->String {
        var parts=[String]()
        if live?.id==record.id {parts.append("macOS")}
        if pinned(record) {parts.append(group(record).isEmpty ? "Закреплено":group(record))}
        if parts.isEmpty {parts.append(record.date.formatted(date:.omitted,time:.shortened))}
        parts.append(record.info)
        return parts.joined(separator:" · ")
    }
    func refreshBoard(){
        liveVersion=board.changeCount
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.Passwords" || board !== NSPasteboard.general else {live=nil;return}
        live=BoardRecord.capture(board)
    }
    func remember(_ r:BoardRecord) {
        guard r.reusable else{return}
        if r.isText,let plain=r.plain {add(Clip(text:plain));return}
        var list=objects.filter{$0.id != r.id}
        list.insert(r,at:0)
        var total=0
        objects=Array(list.prefix(40).prefix{total+=$0.bytes;return total<=64*1024*1024})
    }
    func forget(_ r:BoardRecord){
        if r.isText {items.removeAll{$0.text==r.plain};save()}
        else {objects.removeAll{$0.id==r.id}}
    }
    func pin(_ r:BoardRecord){
        if r.isText,let plain=r.plain {togglePin(plain);return}
        guard !locked,r.reusable else{Quick.feedback("Разблокируй архив в настройках");return}
        var next=pinnedObjects.filter{$0.id != r.id}
        let add=next.count==pinnedObjects.count
        if add {next.insert(r,at:0)}
        guard next.count<=30,next.reduce(0,{$0+$1.bytes})<=64*1024*1024 else{
            Quick.feedback("Лимит закреплений · 30 объектов или 64 МБ");return
        }
        if writeObjects(next) {
            if !add && labels[r.key] != nil {label(r,as:PinDetails())}
            Quick.feedback(add ? "Закреплено":"Откреплено")
        }
    }
    func writeObjects(_ next:[BoardRecord])->Bool {
        guard !locked else{return false}
        do {
            let url=Self.mediaURL
            try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let encoder=PropertyListEncoder()
            encoder.outputFormat = .binary
            let data=try Vault.seal(encoder.encode(next),storageKey(),"objects")
            try data.write(to:url,options:.atomic)
            pinnedObjects=next;return true
        } catch {Quick.feedback("Не удалось изменить закрепления");return false}
    }
    @discardableResult func select(_ r:BoardRecord,focus:Focus=Focus())->Bool {
        guard !focus.secure else{return false}
        if liveVersion >= 0 && liveVersion != board.changeCount {
            refreshBoard()
            Quick.feedback("Буфер изменился. Выбери запись ещё раз.")
            return false
        }
        let previous=live ?? (focus.canWrite && r.plain != nil ? BoardRecord.capture(board):nil)
        if live?.id != r.id {
            guard r.restore(to:board) else{Quick.feedback("Объект недоступен. Проверь исходные файлы.");return false}
            change=board.changeCount
            liveVersion=change
            if observers>0 {live=r} else {live=nil;liveVersion = -1}
        }
        if focus.canWrite,let text=r.plain {
            let success=focus.write(text,to:focus.target)
            if success,!prefs.bool(forKey:"silentUndo"),let previous,previous.id != r.id,previous.reusable {
                let generation=board.changeCount
                Notice.show("Вернуть прошлую копию",detail:"Текст вставлен",symbol:"arrow.uturn.backward",kind:.hint){[weak self] in
                    guard let self,self.board.changeCount==generation else{Quick.feedback("Буфер уже изменился");return}
                    if previous.restore(to:self.board){self.change=self.board.changeCount;self.refreshBoard()}
                }
            }
            return success
        }
        if !prefs.bool(forKey:"hideSuccess") {
            Notice.show(r.isText ? "Скопировано":"В буфере macOS · Вставить ⌘V")
        }
        return true
    }
}
