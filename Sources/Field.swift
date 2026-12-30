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
    @State var option=0
    var source:String {field.typedPrefix ?? field.clip?.text ?? ""}
    var variants:[String] {
        guard correctionMemory != nil else{return [value]}
        let g=Glossary.current
        var choices=[g.protect(source,value)]
        if field.inferred {
            let last=Focus.word(source)
            if !last.isEmpty,let range=source.range(of:last,options:.backwards) {
                let tail=source.replacingCharacters(in:range,with:Quick.layout(last))
                for alternative in [tail,Quick.fullLayout(source)] {
                    let proposal=g.protect(source,alternative)
                    if proposal != source && !choices.contains(proposal){choices.append(proposal)}
                }
            }
        }
        return Array(choices.prefix(2))
    }
    var chosen:String {let list=variants;return list.indices.contains(option) ? list[option]:list[0]}
    func apply(){
        Flyout.active?.dismiss()
        if let correctionMemory,let text=field.clip?.text {
            field.correct(text,correctionMemory,prepared:chosen)
        } else {field.replaceTranslation(value)}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            FlyoutHeader(icon:"text.alignleft",title:field.whole ? "Замена всего поля":"Проверить раскладку")
            if variants.count>1 {
                Picker("Вариант",selection:$option) {
                    ForEach(variants.indices,id:\.self){i in Text(String(variants[i].suffix(18))).tag(i)}
                }.labelsHidden().pickerStyle(.segmented)
            }
            Changes(before:source,after:chosen)
            HStack {
                Button("Отмена"){Flyout.active?.dismiss()}.buttonStyle(.plain)
                Spacer()
                Text(field.statusLabel).font(.caption).foregroundStyle(.secondary)
                Button(field.whole ? "Заменить всё":"Заменить",action:apply).disabled(chosen==source).keyboardShortcut(.defaultAction)
            }
        }.padding(16).onAppear{Flyout.active?.confirm=apply}
    }
}
