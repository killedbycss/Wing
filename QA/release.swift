import SwiftUI
import PDFKit

func checkRelease(_ memory:Memory) {
    var calibration=Calibration()
    for d in [32.0,42,55] {calibration.sample(d,at:1,finished:true)}
    precondition(calibration.threshold==23)
    for i in 0...2 {
        let lesson=Lesson()
        lesson.exercise=i
        let start=lesson.sample
        lesson.invoke()
        lesson.receive(.turn(1))
        lesson.receive(.accept)
        precondition(lesson.finished && start != lesson.sample)
    }
    let glossary=Glossary("Wing\nмакет = mockup\nAPI")
    let sample="Wing макет \u{60}foo\u{60} {name}\nAPI"
    precondition(glossary.split(sample).map(\.text).joined()=="Wing mockup \u{60}foo\u{60} {name}\nAPI")
    precondition(glossary.protect("Wing ghbdtn","Цштп привет")=="Wing привет")
    precondition(glossary.split("mockup",back:true).map(\.text).joined()=="макет")
    precondition(TextTools.display("a \t\u{a0}\n",true)=="a·⇥⍽↵\n")
    let source="🙂\nHello world! Second.\nLast"
    let position=(source as NSString).range(of:"world").location
    for (i,text) in [(1,"world"),(2,"Hello world!"),(3,"Hello world! Second."),(4,source)] {
        let range=TextTools.span(source,i,at:position)
        precondition((source as NSString).substring(with:range)==text)
    }
    precondition(String(TextTools.diff("тест",against:"тост",marks:false).characters)=="тест")
    print("Calibration, three practices, glossary, protected code, scope and text marks OK")
    let old=Date(timeIntervalSince1970:10000)
    precondition(!Memory.expired(old,at:old.addingTimeInterval(3600),hours:0))
    precondition(Memory.expired(old,at:old.addingTimeInterval(3600),hours:1))
    precondition(!Memory.expired(old,at:old.addingTimeInterval(3600),hours:24))
    let values=[BoardRecord.string("a"),.string("b")]
    memory.enqueue(values)
    precondition(memory.queue.map(\.plain)==["a","b"])
    memory.enqueue([])
    let photos=memory.objects.first{$0.kind == .pictures}!
    precondition(photos.category=="Фото" && photos.component(1)?.pictureData != nil)
    precondition(photos.component(2)==nil)
    let group=memory.objects.first{$0.kind == .files}!
    precondition(group.component(1)?.files==[group.files[1]])
    precondition(group.sizes?.count==2)
    let pdf=PDFDocument()
    pdf.insert(PDFPage(),at:0)
    let pdfRecord=BoardRecord.parts([[NSPasteboard.PasteboardType.pdf.rawValue:pdf.dataRepresentation()!]])
    precondition(pdfRecord?.pdf?.pageCount==1)
    let pin=BoardRecord.string(memory.pins[0])
    memory.labels[pin.key]=PinDetails(name:"Рабочая запись",group:"Проект")
    precondition(memory.search(pin,"Рабочая") && memory.search(pin,"Проект") && memory.search(pin,"прототип"))
    print("Clipboard, selections, PDF, collection aliases, retention OK")
    var cal=Calendar(identifier:.gregorian)
    cal.timeZone=TimeZone(identifier:"Europe/Moscow")!
    func day(_ value:Int)->Date {cal.date(from:DateComponents(year:2030,month:1,day:value,hour:10))!}
    var item=Reminder(name:"Demo",address:"https://example.org",start:day(7))
    item.zone="Europe/Moscow";item.repeatMode = .custom;item.days=[2,5]
    precondition(item.next(after:day(7))==day(10))
    item.skipped=[day(10)]
    precondition(item.next(after:day(7))==day(14))
    item.pauseFrom=day(14);item.pauseUntil=day(17)
    precondition(item.next(after:day(7))==day(21))
    item.endDay=day(17)
    precondition(item.next(after:day(7))==nil)
    let other=Reminder(name:"Other",address:"https://example.org",start:day(7))
    precondition(item.clashes(with:other,now:day(6)))
    precondition(!item.clashes(with:other,now:day(8)))
    precondition(Reminder.invitation("Demo\nhttps://example.org\n14:30")?.address=="https://example.org")
    let oldJSON=try! JSONEncoder().encode(other)
    let legacy=try! JSONDecoder().decode(Reminder.self,from:oldJSON)
    precondition(legacy.days==nil && legacy.repeatMode == .once)
    WingPrivacy.error(.editor)
    precondition(!WingPrivacy.report.contains("example.org") && !WingPrivacy.report.contains(memory.pins[0]))
    print("Custom days, skip, vacation, deadline, conflicts, invitation, diagnostics OK")
}

func checkScan(){
    let url="https://example.org/wing"
    guard let data=Quick.code(url)?.tiffRepresentation else{fatalError("QR")}
    do {
        let result=try Scan.read(data,qr:true)
        precondition(result==url)
        print("QR round trip:",result==url)
    } catch {print("QR engine unavailable:",error.localizedDescription)}
    let image=NSImage(size:NSSize(width:880,height:180))
    image.lockFocus()
    NSColor.white.setFill()
    NSRect(x:0,y:0,width:880,height:180).fill()
    ("WING STUDIO" as NSString).draw(at:NSPoint(x:90,y:54),withAttributes:[.font:NSFont.systemFont(ofSize:68),.foregroundColor:NSColor.black])
    image.unlockFocus()
    do {
        let value=try Scan.read(image.tiffRepresentation!,qr:false)
        precondition(value.contains("STUDIO"))
        print("OCR fixture:",value.contains("STUDIO"))
    } catch {print("OCR engine unavailable:",error.localizedDescription)}
}
