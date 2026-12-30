import SwiftUI
import Translation

struct Glossary {
    var terms:[String:String]
    static var current:Glossary {
        let project=prefs.string(forKey:"glossaryProject") ?? "Общий"
        let list=prefs.dictionary(forKey:"glossary") as? [String:String] ?? [:]
        return Glossary((prefs.string(forKey:"keepWords") ?? "")+"\n"+(list[project] ?? ""))
    }
    init(_ raw:String){
        terms=[:]
        for line in raw.split(separator:"\n").prefix(200) {
            let parts=line.split(separator:"=",maxSplits:1).map{$0.trimmingCharacters(in:.whitespaces)}
            guard let key=parts.first,!key.isEmpty,key.count<=128 else{continue}
            terms[key]=parts.count>1 && !parts[1].isEmpty ? parts[1]:key
        }
    }
    struct Piece {let text:String;let fixed:Bool}
    func split(_ source:String,layout:Bool=false,back:Bool=false)->[Piece] {
        var map=terms
        if back {
            map=[:]
            for (k,v) in terms {map[v]=k}
        }
        let words=map.keys.sorted{$0.count>$1.count}.map{NSRegularExpression.escapedPattern(for:$0)}
        var pattern=#"\x60{3}[\s\S]*?\x60{3}|\x60[^\x60]*\x60|\{[^{}]*\}"#
        if !layout {pattern += #"|\r\n|\r|\n"#}
        if !words.isEmpty {pattern += "|(?<![\\p{L}\\p{N}_])(?:"+words.joined(separator:"|")+")(?![\\p{L}\\p{N}_])"}
        let ns=source as NSString
        var result=[Piece](),offset=0
        let regex=try? NSRegularExpression(pattern:pattern)
        func append(_ end:Int){
            guard offset<end else{return}
            let part=ns.substring(with:NSRange(location:offset,length:end-offset))
            result.append(Piece(text:part,fixed:!part.contains{$0.isLetter}))
        }
        for match in regex?.matches(in:source,range:NSRange(location:0,length:ns.length)) ?? [] {
            append(match.range.location)
            let token=ns.substring(with:match.range)
            result.append(Piece(text:layout ? token:map[token] ?? token,fixed:true))
            offset=NSMaxRange(match.range)
        }
        append(ns.length)
        return result
    }
    func protect(_ original:String,_ mapped:String)->String {
        guard original.utf16.count==mapped.utf16.count else{return original}
        let ns=mapped as NSString
        var offset=0,result=""
        for p in split(original,layout:true) {
            let length=p.text.utf16.count
            result+=p.fixed ? p.text:ns.substring(with:NSRange(location:offset,length:length))
            offset+=length
        }
        return result
    }
}

struct GlossaryView:View {
    @Environment(\.dismiss) var dismiss
    @AppStorage("keepWords") var keep=""
    @AppStorage("glossaryProject") var project="Общий"
    @State var lists=prefs.dictionary(forKey:"glossary") as? [String:String] ?? [:]
    @State var name=""
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            HStack{Text("Словарь").font(.title2.bold());Spacer();Button("Готово"){dismiss()}.keyboardShortcut(.defaultAction)}
            Text("Сохранять при переводе и смене раскладки").font(.headline)
            TextEditor(text:$keep).font(.body).frame(height:68).border(.secondary.opacity(0.24))
            Text("Один термин на строку. Регистр учитывается.").font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack{
                Picker("Проект",selection:$project){
                    ForEach(Array(Set(lists.keys).union(["Общий",project])).sorted(),id:\.self){Text($0).tag($0)}
                }
                TextField("Новый проект",text:$name).frame(width:135)
                Button("Создать"){lists[name]=lists[name] ?? "";project=name;name=""}.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty)
            }
            TextEditor(text:Binding(get:{lists[project] ?? ""},set:{lists[project]=$0})).font(.body).frame(height:100).border(.secondary.opacity(0.24))
            Text("Например, «макет = mockup». Активен выбранный проект. Данные хранятся на этом Mac.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(width:500).onChange(of:lists){prefs.set($0,forKey:"glossary")}
    }
}
enum TextTools {
    static func display(_ text:String,_ visible:Bool)->String {
        guard visible else{return text}
        var out=""
        for c in text.unicodeScalars {
            switch c.value {
            case 32:out+="·"
            case 160,8239:out+="⍽"
            case 9:out+="⇥"
            case 10:out+="↵\n"
            case 13:out+="␍"
            case 8203,8204,8205,65279:out+="◌"
            default:out.unicodeScalars.append(c)
            }
        }
        return out
    }
    static func diff(_ text:String,against other:String,marks:Bool)->AttributedString {
        let a=Array(text),b=Array(other)
        var prefix=0,suffix=0
        while prefix<min(a.count,b.count) && a[prefix]==b[prefix]{prefix+=1}
        while suffix<min(a.count,b.count)-prefix && a[a.count-1-suffix]==b[b.count-1-suffix]{suffix+=1}
        var result=AttributedString()
        var run="",changed=false
        func flush(){
            guard !run.isEmpty else{return}
            var part=AttributedString(display(run,marks))
            if changed {part.backgroundColor=Color.blue.opacity(0.48);part.underlineStyle = .single}
            result+=part;run=""
        }
        for (i,c) in a.enumerated(){
            let different=a.count==b.count ? c != b[i] : (i>=prefix && i<a.count-suffix)
            if different != changed {flush();changed=different}
            run.append(c)
        }
        flush()
        return result
    }
    static let scopes=["Исходное","Слово","Предложение","Абзац","Поле"]
    static func span(_ text:String,_ index:Int,at position:Int)->NSRange {
        let ns=text as NSString
        let all=NSRange(location:0,length:ns.length)
        guard index != 4,ns.length>0 else{return all}
        let point=min(ns.length-1,max(0,position))
        let pattern=index==1 ? #"[\p{L}\p{N}_-]+"#:index==2 ? #"[^.!?…\r\n]+[.!?…]*"# : #"[^\r\n]+"#
        let matches=(try? NSRegularExpression(pattern:pattern))?.matches(in:text,range:all) ?? []
        guard let hit=matches.last(where:{$0.range.location<=point}) ?? matches.first else{return all}
        var range=hit.range
        while range.length>1 && ns.character(at:range.location)==32 {range.location+=1;range.length-=1}
        return range
    }
}
struct Changes:View {
    let before:String,after:String
    @State var marks=false
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            Toggle("Показать пробелы и переносы",isOn:$marks).controlSize(.small)
            ScrollView{
                VStack(alignment:.leading,spacing:7){
                    Text("До").font(.caption).foregroundStyle(.secondary)
                    Text(TextTools.diff(before,against:after,marks:marks))
                    Divider()
                    Text("После").font(.caption).foregroundStyle(.secondary)
                    Text(TextTools.diff(after,against:before,marks:marks))
                }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
            }
        }
    }
}
