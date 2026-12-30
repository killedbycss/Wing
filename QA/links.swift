import AppKit

func checkLinks() {
    let samples:[(String,String)] = [
        ("https://us02web.zoom.us/j/123456789?pwd=sample","Zoom"),
        ("https://zoom.com/wc/join/123456789","Zoom"),
        ("https://zoom.us/my/room.test","Zoom"),
        ("https://t.me/example_channel","Telegram"),
        ("https://telegram.me/example_channel/123?comment=5","Telegram"),
        ("https://t.me/+Sample_Test","Telegram"),
        ("https://t.me/c/123456/42","Telegram"),
        ("https://t.me/ExampleBot?start=abc_123","Telegram"),
        ("https://t.me/s/example_channel/145","Telegram"),
        ("https://www.figma.com/design/abc123/Demo?node-id=1-2#anchor","Figma"),
        ("https://figma.com/board/abc123/Board","Figma"),
        ("https://figma.com/proto/abc123/Prototype?node-id=2-3","Figma"),
        ("https://figma.com/file/abc123/Beta","Figma"),
        ("https://figma.com/slides/abc123/Slides","Figma"),
        ("https://telemost.yandex.ru/j/1111111111","Телемост"),
        ("https://telemost.360.yandex.ru/j/1111111111","Телемост"),
        ("https://my.mts-link.ru/link/test_123","МТС Линк"),
        ("https://events.webinar.ru/link/test-123","МТС Линк")
    ]
    var paths=[LinkOpener.Destination]()
    let runtime=LinkOpener(handles:{_ in true}){plan,done in paths.append(plan);done(true)}
    let launchFails: (LinkOpener.Destination,@escaping(Bool)->Void)->Void = { plan,finish in
        paths.append(plan)
        if case .browser=plan {finish(true)} else {finish(false)}
    }
    let noHandler=LinkOpener(handles:{_ in false},launch:launchFails)
    let refused=LinkOpener(handles:{_ in true},launch:launchFails)
    var handlers=Set<String>()
    for (s,name) in samples {
        let raw=Clip(text:s)
        let link=Clip(text:"Материалы и встреча\n"+s+"\nКонец").webLink!
        let url=URL(string:s)!
        precondition(raw.url==url && link.url==url)
        precondition(link.meeting==name || link.route?.0==name)
        paths=[]
        runtime.open(link)
        precondition(paths.count==1)
        paths=[]
        runtime.open(link,browserOnly:true)
        precondition(paths==[.browser(url)])
        paths=[]
        noHandler.open(link)
        precondition(paths==[.universal(url),.browser(url)])
        paths=[]
        refused.open(link)
        if let route=link.route {
            precondition(paths==[.application(route.1),.browser(url)])
        } else {precondition(paths==[.universal(url),.browser(url)])}
        switch LinkOpener.system.preferred(link) {
        case .application(let u):handlers.insert(name+" · "+(u.scheme ?? ""))
        case .universal:handlers.insert(name+" · Universal Link")
        default:preconditionFailure("Missing service routing")
        }
    }
    print("Local handlers:",handlers.sorted())
    let fake=["https://zoom.us.invalid/j/123456789","https://zoom.us/pricing","https://t.me/share/url?url=x","https://figma.com/community/file/123","https://telemost.yandex.ru/j/invalid","https://my.mts-link.ru.invalid/link/test","https://t.me/username?domain=evil#top"]
    for invalid in fake.dropLast() {
        let clip=Clip(text:invalid)
        precondition(clip.meeting==nil && clip.route==nil)
        paths=[];runtime.open(clip)
        precondition(paths==[.browser(clip.url!)])
    }
    for invalid in ["file:///tmp/x","javascript:test","https://user@zoom.us/j/123456789","tg://join?invite=demo"] {
        paths=[]
        runtime.open(Clip(text:invalid))
        precondition(paths.isEmpty)
    }
    let telegram=Clip(text:"https://t.me/channel/42?comment=5&utm_source=x")
    precondition(telegram.route?.1.absoluteString=="tg://resolve?domain=channel&post=42&comment=5")
    precondition(Clip(text:fake.last!).route?.1.absoluteString=="tg://resolve?domain=username")
    precondition(Clip(text:"https://t.me/+Sample_Test").route?.1.absoluteString=="tg://join?invite=Sample_Test")
    let beta=LinkOpener(handles:{$0.scheme=="figma-beta"},launch:launchFails)
    paths=[]
    let figma=Clip(text:"https://www.figma.com/design/abc/Demo?node-id=1%3A2#here")
    beta.open(figma)
    precondition(paths==[.application(URL(string:"figma-beta://www.figma.com/design/abc/Demo?node-id=1%3A2#here")!),.browser(figma.url!)])
    print("Link routing and fallback OK:",samples.count,"positive samples")
}
