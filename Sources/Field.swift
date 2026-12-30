import SwiftUI

extension Quick {
    static func fullLayout(_ source:String)->String {
        let en=Array("qwertyuiopasdfghjklzxcvbnmQWERTYUIOPASDFGHJKLZXCVBNM")
        let ru=Array("йцукенгшщзфывапролдячсмитьЙЦУКЕНГШЩЗФЫВАПРОЛДЯЧСМИТЬ")
        let latin=Dictionary(uniqueKeysWithValues:zip(en,ru))
        let cyrillic=Dictionary(uniqueKeysWithValues:zip(ru,en))
        let mixed=source.contains{latin[$0] != nil} && source.contains{cyrillic[$0] != nil}
        if !mixed {return layout(source)}
        return String(source.map{latin[$0] ?? cyrillic[$0] ?? ($0.isLetter ? layout(String($0)).first ?? $0:$0)})
    }
}

struct FieldPreview:View {
    let field:Focus
    let value:String
    let correctionMemory:Memory?
    func apply(){
        Flyout.active?.dismiss()
        if let correctionMemory,let text=field.clip?.text {
            field.correct(text,correctionMemory,prepared:value)
        } else {field.replaceTranslation(value)}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            FlyoutHeader(icon:"text.alignleft",title:"Замена всего поля")
            ScrollView {Text(verbatim:value).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
            HStack {
                Button("Отмена"){Flyout.active?.dismiss()}.buttonStyle(.plain)
                Spacer()
                Button("→  Заменить всё",action:apply).keyboardShortcut(.defaultAction)
            }
        }.padding(16).onAppear{Flyout.active?.confirm=apply}
    }
}
