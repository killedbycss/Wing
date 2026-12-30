import SwiftUI

func boardChecks(_ memory:Memory){
    let board=memory.board
    let target=NSPasteboard.withUniqueName()
    defer {target.releaseGlobally()}
    func write(_ values:[[NSPasteboard.PasteboardType:Data]]) {
        board.clearContents()
        let items=values.map{dict in
            let item=NSPasteboardItem()
            for (key,data) in dict {precondition(item.setData(data,forType:key))}
            return item
        }
        precondition(board.writeObjects(items))
    }
    let photo=try! Data(contentsOf:URL(fileURLWithPath:"Assets/Day.png"))
    write([[.png:photo],[.png:photo]])
    let pictures=BoardRecord.capture(board)!
    precondition(pictures.kind == .pictures && pictures.payload.count==2 && pictures.preview() != nil)
    precondition(pictures.restore(to:target))
    precondition(target.pasteboardItems?.count==2 && target.pasteboardItems?.last?.data(forType:.png)==photo)
    memory.remember(pictures)
    memory.remember(pictures)
    precondition(memory.objects.count==1)
    let figma=NSPasteboard.PasteboardType("com.figma.clipboard")
    write([[figma:Data([1,2,3]),.string:Data("Frame".utf8)]])
    let obj=BoardRecord.capture(board)!
    precondition(obj.kind == .figma && obj.restore(to:target) && target.data(forType:figma)==Data([1,2,3]))
    memory.remember(obj)
    write([[.string:Data("Макет".utf8),.html:Data("<b>Макет</b>".utf8)]])
    let rich=BoardRecord.capture(board)!
    precondition(rich.kind == .formatted && rich.restore(to:target))
    precondition(target.string(forType:.html)=="<b>Макет</b>")
    write([[.string:Data("Visible".utf8)],[.init("org.nspasteboard.ConcealedType"):Data([1])]])
    precondition(BoardRecord.capture(board)==nil)
    let files=["README.md","Assets/MenuWing.svg"].map{URL(fileURLWithPath:$0).absoluteURL}
    write(files.map{[.fileURL:Data($0.absoluteString.utf8)]})
    let list=BoardRecord.capture(board)!
    precondition(list.files==files && list.restore(to:target))
    precondition(BoardRecord.capture(target)?.files==files)
    let old=target.changeCount
    write([[.fileURL:Data("file:///Wing-Missing-762394".utf8)]])
    precondition(BoardRecord.capture(board)?.restore(to:target)==false && target.changeCount==old)
    memory.remember(list)
    write([[.string:Data("https://t.me/example_channel/42".utf8)]])
    memory.watchBoard(true)
    memory.pins=["Проверить прототип"]
    precondition(memory.rows.first?.plain=="https://t.me/example_channel/42")
    write([[.string:Data("14:30".utf8)]])
    memory.poll()
    precondition(memory.rows.first?.plain=="14:30")
    memory.watchBoard(false)
    print("Multi-image, Figma, HTML, file group, missing files, private data and live updates OK")
}

func scheduleChecks()->Reminder {
    let cal=Calendar.current
    func date(_ d:Int,_ h:Int,_ m:Int)->Date {
        cal.date(from:DateComponents(year:2030,month:1,day:d,hour:h,minute:m))!
    }
    var item=Reminder(name:"Командный созвон",address:"https://example.zoom.us/j/123456789",start:date(4,10,0))
    precondition(item.due(date(4,9,59),last:0)==nil)
    precondition(item.due(date(4,10,1),last:0)==item.start)
    precondition(item.due(date(4,10,1),last:item.start.timeIntervalSince1970)==nil)
    precondition(item.due(date(4,10,11),last:0)==nil)
    item.repeatMode = .weekdays
    precondition(item.next(after:item.start)==date(7,10,0))
    item.repeatMode = .daily
    precondition(item.next(after:item.start)==date(5,10,0))
    item.repeatMode = .weekly
    precondition(item.next(after:item.start)==date(11,10,0))
    item.enabled=false
    precondition(item.due(item.start,last:0)==nil)
    item.enabled=true
    precondition(Reminder(address:"file:///tmp/file").link==nil)
    print("Clock, recurrence, catch-up, duplicate suppression and pause OK")
    return item
}
