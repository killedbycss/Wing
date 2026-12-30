import AppKit
import CoreImage

enum Quick {
    static let common:Set<String>=["привет","спасибо","дела","тебя","пишу","проверяю","сообщение","раскладка","день","добрый","всем","завтра","сейчас","время","могу","вечер","приложение","очень","world","there","good","what","this","from","пожалуйста","здравствуйте","хорошо","просто","сегодня","работа","встреча","проверка","пока","текст","hello","thanks","thank","please","morning","meeting","work","test","text","today","tomorrow"]
    static func layout(_ source:String)->String {
        let en=Array("qwertyuiop[]asdfghjkl;'zxcvbnm,.\u{60}QWERTYUIOP{}ASDFGHJKL:\"ZXCVBNM<>~")
        let ru=Array("йцукенгшщзхъфывапролджэячсмитьбюёЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮЁ")
        let letters=source.filter{$0.isLetter}
        guard let last=letters.last,ru.contains(last) || en.contains(last) else{return source}
        let isRussian=ru.contains(last)
        let mixed=letters.contains{ru.contains($0) != isRussian}
        let dict=Dictionary(uniqueKeysWithValues:isRussian ? zip(ru,en):zip(en,ru))
        if mixed {
            let tail=source.reversed().drop(while:{!$0.isLetter}).prefix(while:{$0.isLetter && dict[$0] != nil})
            let end=source.lastIndex(where:{$0.isLetter})!
            let start=source.index(end,offsetBy:1-tail.count)
            return source[..<start]+String(tail.reversed().map{dict[$0]!})+source[source.index(after:end)...]
        }
        return String(source.map{dict[$0] ?? $0})
    }
    static func likelyMistake(_ value:String)->Bool {
        guard (4...40).contains(value.count),value.allSatisfy({$0.isLetter}),
              value.range(of:"^([A-Za-z]+|[А-Яа-яЁё]+)$",options:.regularExpression) != nil else{return false}
        let original=value.lowercased(),candidate=layout(original)
        guard candidate != original,candidate.allSatisfy({$0.isLetter}) else{return false}
        // Offline fallback for installations without both spelling dictionaries.
        if common.contains(original){return false}
        if common.contains(candidate){return true}
        let checker=NSSpellChecker.shared
        let from=original.first!.isASCII ? "en":"ru"
        let to=from=="en" ? "ru":"en"
        func dictionary(_ code:String)->String? {
            checker.availableLanguages.first{$0==code || $0.hasPrefix(code+"_") || $0.hasPrefix(code+"-")}
        }
        guard let a=dictionary(from),let b=dictionary(to) else{return false}
        func misspelled(_ s:String,_ lang:String)->Bool {
            checker.checkSpelling(of:s,startingAt:0,language:lang,wrap:false,inSpellDocumentWithTag:0,wordCount:nil).location != NSNotFound
        }
        return misspelled(original,a) && !misspelled(candidate,b)
    }
    static func code(_ text:String)->NSImage? {
        guard text.utf8.count<1900,let f=CIFilter(name:"CIQRCodeGenerator") else{return nil}
        f.setValue(Data(text.utf8),forKey:"inputMessage")
        guard let img=f.outputImage else{return nil}
        let padded=img.composited(over:CIImage(color:.white).cropped(to:img.extent.insetBy(dx:-4,dy:-4)))
        let big=padded.transformed(by:CGAffineTransform(scaleX:9,y:9))
        guard let cg=CIContext(options:[.useSoftwareRenderer:true]).createCGImage(big,from:big.extent) else{return nil}
        return NSImage(cgImage:cg,size:big.extent.size)
    }
    static var sampler:NSColorSampler?
    static func color(_ m:Memory) {
        sampler=NSColorSampler()
        sampler?.show {color in
            defer {sampler=nil}
            guard let c=color?.usingColorSpace(.sRGB) else{return}
            m.copy(String(format:"#%02X%02X%02X",Int(round(c.redComponent*255)),Int(round(c.greenComponent*255)),Int(round(c.blueComponent*255))))
        }
    }
    static func feedback(_ text:String) {
        let font=NSFont.systemFont(ofSize:14,weight:.medium)
        let width=min(510,max(210,ceil((text as NSString).size(withAttributes:[.font:font]).width)+32))
        let pop=NSPanel(contentRect:NSRect(x:0,y:0,width:width,height:42),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        pop.backgroundColor = .clear;pop.isOpaque=false;pop.level = .popUpMenu;pop.ignoresMouseEvents=true
        let label=NSTextField(labelWithString:text)
        label.alignment = .center;label.textColor = .white;label.font = font
        label.frame=NSRect(x:0,y:12,width:width,height:20)
        let v=NSView(frame:NSRect(x:0,y:0,width:width,height:42))
        v.wantsLayer=true;v.layer?.backgroundColor=NSColor(white:0.11,alpha:0.96).cgColor;v.layer?.cornerRadius=21;v.addSubview(label)
        pop.contentView=v
        pop.center();pop.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline:.now()+1.25){pop.orderOut(nil)}
    }
}
