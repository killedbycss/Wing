import SwiftUI
import PDFKit
import Vision
import CryptoKit
import UniformTypeIdentifiers

extension BoardRecord {
    var key:String {Data(SHA256.hash(data:Data(id.utf8))).base64EncodedString()}
    static func size(_ file:URL)->Int? {try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize}
    var picture:Bool {kind == .pictures || files.first.map{UTType(filenameExtension:$0.pathExtension)?.conforms(to:.image)==true} == true}
    var category:String {
        if picture {return "Фото"}
        if !files.isEmpty {return "Файлы"}
        if let plain {return Clip(text:plain).webLink==nil ? "Текст":"Ссылки"}
        return "Объекты"
    }
    var pictureData:Data? {
        guard picture else{return nil}
        if let file=files.first {return try? Data(contentsOf:file,options:.mappedIfSafe)}
        return payload.first?.first{UTType($0.key)?.conforms(to:.image)==true}?.value
    }
    var pdf:PDFDocument? {
        if let file=files.first,file.pathExtension.lowercased()=="pdf"{return PDFDocument(url:file)}
        if let data=payload.first?[NSPasteboard.PasteboardType.pdf.rawValue]{return PDFDocument(data:data)}
        return nil
    }
    func provider()->NSItemProvider {
        Flyout.active?.startDrag()
        if let file=files.first,let p=NSItemProvider(contentsOf:file){return p}
        if let data=pictureData,let image=NSImage(data:data){return NSItemProvider(object:image)}
        return NSItemProvider(object:(plain ?? title) as NSString)
    }
    static func parts(_ payload:[[String:Data]])->BoardRecord? {
        let pb=NSPasteboard.withUniqueName()
        defer{pb.releaseGlobally()}
        let items=payload.map{pair -> NSPasteboardItem in
            let item=NSPasteboardItem()
            for (key,value) in pair {item.setData(value,forType:.init(key))}
            return item
        }
        guard pb.writeObjects(items) else{return nil}
        return capture(pb)
    }
    func component(_ i:Int)->BoardRecord? {
        guard payload.indices.contains(i) else{return nil}
        return Self.parts([payload[i]])
    }
}

struct DocumentPreview:NSViewRepresentable {
    let doc:PDFDocument
    func makeNSView(context:Context)->PDFView {
        let view=PDFView();view.autoScales=true;view.document=doc;return view
    }
    func updateNSView(_ nsView:PDFView,context:Context){}
}
struct SelectableText:NSViewRepresentable {
    let content:String
    @Binding var selection:String
    func makeNSView(context:Context)->NSScrollView {
        let scroll=NSTextView.scrollableTextView()
        let text=scroll.documentView as! NSTextView
        text.isEditable=false;text.isSelectable=true;text.font=NSFont.systemFont(ofSize:15)
        text.string=content;text.delegate=context.coordinator
        return scroll
    }
    func updateNSView(_ scroll:NSScrollView,context:Context){}
    func makeCoordinator()->Delegate {Delegate($selection)}
    final class Delegate:NSObject,NSTextViewDelegate {
        var selected:Binding<String>
        init(_ value:Binding<String>){selected=value}
        func textViewDidChangeSelection(_ notification:Notification){
            guard let v=notification.object as? NSTextView else{return}
            selected.wrappedValue=(v.string as NSString).substring(with:v.selectedRange())
        }
    }
}
struct Scan {
    static func read(_ data:Data,qr:Bool)throws->String {
        let handler=VNImageRequestHandler(data:data)
        if qr {
            let request=VNDetectBarcodesRequest()
            request.symbologies=[.qr]
            try handler.perform([request])
            return request.results?.first?.payloadStringValue ?? ""
        }
        let request=VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage=true
        try handler.perform([request])
        return request.results?.compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n") ?? ""
    }
}

struct Inspector:View {
    let record:BoardRecord
    @ObservedObject var memory:Memory
    var close:()->Void
    @State private var part=0
    @State private var result=""
    @State private var selection=""
    @State private var qr=false
    @State private var working=false
    @State private var details=false
    @State private var item:BoardRecord?
    var current:BoardRecord {item ?? record}
    @ViewBuilder var content:some View{
        if working {ProgressView()}
        else if !result.isEmpty {
            if qr,let url=Clip(text:result).url,let host=url.host {
                VStack(alignment:.leading,spacing:10) {
                    Text("Проверь адрес").foregroundStyle(.secondary)
                    ScrollView{Text(verbatim:host).bold().textSelection(.enabled);Text(verbatim:result).textSelection(.enabled)}.frame(maxWidth:.infinity)
                    Button("Открыть в браузере"){Flyout.active?.dismiss();Wheel.browser(url)}
                }
            } else {
                SelectableText(content:result,selection:$selection)
            }
        } else if let data=current.pictureData,let image=NSImage(data:data) {
            VStack{
                Image(nsImage:image).resizable().scaledToFit().onDrag{current.provider()}
                DisclosureGroup("Сведения",isExpanded:$details){
                    if let rep=NSBitmapImageRep(data:data) {
                        Text("\(rep.pixelsWide) × \(rep.pixelsHigh) · "+(rep.colorSpace.localizedName ?? rep.colorSpaceName.rawValue)).font(.caption)
                    }
                }
            }
        } else if let doc=current.pdf {DocumentPreview(doc:doc).id(part)}
        else if let text=current.plain {ScrollView{Text(verbatim:text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}}
        else {VStack{BoardIcon(record:current);Text(current.title);Text(current.info).foregroundStyle(.secondary)}.onDrag{current.provider()}}
    }
    func scan(_ isQR:Bool){
        guard let data=current.pictureData else{return}
        working=true;qr=isQR;selection=""
        Task{
            let value=await Task.detached(priority:.userInitiated){try? Scan.read(data,qr:isQR)}.value
            if let value,!value.isEmpty {result=value}
            else {WingPrivacy.error(.media);Quick.feedback("Не удалось распознать "+(isQR ? "QR-код":"текст"))}
            working=false
        }
    }
    var body:some View {
        VStack(spacing:10){
            HStack {
                Button(action:close){Image(systemName:"chevron.left")}.accessibilityLabel("Назад")
                Text(current.title).font(.headline).lineLimit(1)
                Spacer()
                if record.payload.count>1 {
                    Menu("\(part+1) из \(record.payload.count)"){
                        ForEach(record.payload.indices,id:\.self){i in
                            Button(record.files.indices.contains(i) ? record.files[i].lastPathComponent:"Объект \(i+1)"){
                                part=i;item=record.component(i);result="";selection=""
                            }
                        }
                    }.fixedSize().disabled(working)
                }
            }
            content.frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack{
                if result.isEmpty {
                    if current.picture {
                        Button("Текст"){scan(false)};Button("QR-код"){scan(true)}
                    }
                    Spacer()
                    Button("В буфер"){Flyout.active?.dismiss();memory.select(current)}
                } else {
                    Button("Назад"){result="";selection=""}
                    Spacer()
                    if !qr {
                        Button(selection.isEmpty ? "Перевести":"Перевести выбор"){LanguageTool.run(selection.isEmpty ? result:selection,memory)}
                    }
                    Button("Копировать"){memory.copy(selection.isEmpty ? result:selection)}
                }
            }.controlSize(.small).disabled(working)
        }.padding(15).onAppear{if record.payload.count>1 {item=record.component(0)}}
    }
}
