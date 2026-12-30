import SwiftUI

struct Welcome:View {
    @ObservedObject var lesson:Lesson
    var done:()->Void
    @AppStorage("trigger") var trigger=0
    @AppStorage("disableQuick") var disableQuick=false
    @State var page=0
    @State var selection=0
    @Environment(\.accessibilityReduceMotion) var reduce
    let examples=[
        ("keyboard","Раскладка","ghbdtn vbh","привет мир","Дважды нажми ⌘ после фразы с ошибкой в раскладке. В поддерживаемом поле продолжай печатать с того же места."),
        ("character.bubble","Перевод","До встречи!","See you!","Выдели текст и выбери перевод. Проверь результат и подтверди замену свайпом."),
        ("doc.on.clipboard","Буфер","Tab в крыле","Найти и вставить","Открой буфер, начни печатать для поиска и выбери фрагмент. Историю можно включить в настройках."),
        ("video","Контекст","Ссылка Zoom","Войти во встречу","Скопируй приглашение и вызови Wing. Для адресов и дат доступны Карты и Календарь."),
        ("iphone","С iPhone","Скопировать на iPhone","Вставить на Mac","Скопируй текст на iPhone и открой буфер Wing на Mac. Нужен настроенный Универсальный буфер обмена Apple.")
    ]
    var body:some View {
        Group {
            if page==3 {AccessStep{page=1}} else if page==1 {
                LessonView(lesson:lesson,done:done,next:{page=2})
            } else {
                VStack(alignment:.leading,spacing:22){
                    WingSignature(title:page==0 ? "ЗНАКОМСТВО":"ВОЗМОЖНОСТИ")
                    Spacer()
                    if page==0 {opening} else {features}
                    Spacer()
                    HStack(spacing:22) {
                        Button(page==0 ? "Настроить доступ":"Готово"){
                            if page==0 {page=3} else {done()}
                        }.buttonStyle(.plain).font(.system(size:14,weight:.semibold)).foregroundStyle(.black)
                            .padding(.horizontal,20).frame(height:40).background(.white,in:RoundedRectangle(cornerRadius:11))
                        if page==0 {Button("Пропустить",action:done).buttonStyle(.plain).foregroundStyle(.secondary)}
                    }
                }.padding(.horizontal,40).padding(.top,44).padding(.bottom,37)
            }
        }.frame(width:750,height:518).background(Horizon(hero:page==0)).environment(\.colorScheme,.dark)
        .animation(reduce ? nil:.easeOut(duration:0.18),value:page)
    }
    var opening:some View {
        HStack(spacing:36){
            VStack(alignment:.leading,spacing:18){
                Text("Команды рядом\nс курсором").font(.system(size:36,weight:.semibold)).tracking(-1)
                Text("Wing подбирает действия для текста, ссылок и буфера обмена рядом с курсором. Для замены текста включи Универсальный доступ.").font(.system(size:18)).lineSpacing(4).foregroundStyle(.secondary)
            }.frame(width:308,alignment:.leading)
            WingSample()
        }
    }
    var features:some View {
        let item=examples[selection]
        return HStack(spacing:32){
            VStack(alignment:.leading,spacing:5){
                ForEach(examples.indices,id:\.self){i in
                    Button{selection=i} label:{
                        Label(examples[i].1,systemImage:examples[i].0).padding(.horizontal,14)
                            .frame(width:184,height:42,alignment:.leading)
                            .background(selection==i ? Color.white.opacity(0.14):.clear,in:RoundedRectangle(cornerRadius:11))
                    }.buttonStyle(.plain)
                }
            }
            VStack(alignment:.leading,spacing:16){
                Text(item.1).font(.system(size:29,weight:.semibold))
                Text(selection==0 && (trigger != 0 || disableQuick) ? "Вызови Wing и выбери «Исправить». Проверь подсказку и подтверди команду.":item.4).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                VStack(alignment:.leading,spacing:7){
                    Text(item.2).foregroundStyle(.secondary)
                    Label(item.3,systemImage:"arrow.turn.down.right").fontWeight(.medium)
                }.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:13))
            }.font(.system(size:16)).frame(maxWidth:.infinity,alignment:.leading)
                .id(selection).transition(.opacity)
        }.animation(reduce ? nil:.easeOut(duration:0.16),value:selection)
    }
}
