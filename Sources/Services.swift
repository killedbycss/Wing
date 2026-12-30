import AppKit

extension Wing {
    @objc func fixWingLayout(_ p:NSPasteboard,userData:String?,error:AutoreleasingUnsafeMutablePointer<NSString?>){
        guard let s=p.string(forType:.string),valid(s) else{error.pointee="Выдели текст до 32 КБ";return}
        let value=Glossary.current.protect(s,Quick.layout(s))
        p.clearContents()
        if !p.setString(value,forType:.string){error.pointee="Не удалось передать текст редактору"}
    }
    @objc func translateWingSelection(_ p:NSPasteboard,userData:String?,error:AutoreleasingUnsafeMutablePointer<NSString?>){
        guard let s=p.string(forType:.string),valid(s) else{error.pointee="Выдели текст до 32 КБ";return}
        LanguageTool.run(s,memory)
    }
}
