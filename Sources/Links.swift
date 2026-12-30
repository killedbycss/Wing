import AppKit

// Resolve locally. Only LinkOpener.open, called after confirmation, contacts an app.
extension Clip {
    private static let webLinks = try? NSRegularExpression(pattern:#"(?i)https?://[^\s<>"']+"#)
    var url:URL? {
        let value=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.contains(where:{$0.isWhitespace || $0.isNewline || $0=="\\"}),
              !value.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains),
              var c=URLComponents(string:value),let scheme=c.scheme?.lowercased(),["http","https"].contains(scheme),
              c.user==nil,c.password==nil,let host=c.host,!host.isEmpty,
              !(c.percentEncodedHost?.contains("%") ?? false) else{return nil}
        c.scheme=scheme
        return c.url
    }

    // A caption may contain a meeting link and unrelated help links. Never
    // interpret a redirect's query string as the destination of a new link.
    var webLink:Clip? {
        guard text.localizedCaseInsensitiveContains("http") else{return nil}
        if let url {return Clip(text:url.absoluteString)}
        guard let links=Self.webLinks else{return nil}
        var first:Clip?
        for match in links.matches(in:text,range:NSRange(text.startIndex...,in:text)) {
            guard let r=Range(match.range,in:text) else{continue}
            if r.lowerBound != text.startIndex {
                let before=text[text.index(before:r.lowerBound)]
                if !before.isWhitespace && !"<([«“\"".contains(before) {continue}
            }
            var value=String(text[r]).trimmingCharacters(in:CharacterSet(charactersIn:".,;:!]}»”"))
            if value.hasSuffix(")") && value.filter({$0==")"}).count>value.filter({$0=="("}).count {value.removeLast()}
            let link=Clip(text:value)
            guard link.url != nil else{continue}
            if link.meeting != nil {return link}
            if first==nil || (first?.route==nil && link.route != nil) {first=link}
        }
        return first
    }
    var zoomInvite:Clip? {
        guard text.localizedCaseInsensitiveContains("zoom."),let link=webLink,link.meeting=="Zoom" else{return nil}
        return link
    }
    private var serviceURL:URL? {
        guard let url,url.scheme=="https",url.port==nil,let h=url.host,h.count<254,
              h.split(separator:".",omittingEmptySubsequences:false).allSatisfy({ label in
                  !label.isEmpty && label.first != "-" && label.last != "-" && label.count<=63 &&
                  label.allSatisfy({$0.isASCII && ($0.isLetter || $0.isNumber || $0=="-")})
              }) else{return nil}
        return url
    }
    var zoomID:String? {
        guard let u=serviceURL,let h=u.host?.lowercased(),
              ["zoom.us","zoom.com"].contains(where:{h==$0 || h.hasSuffix("."+$0)}) else{return nil}
        let path=u.pathComponents
        guard (path.count==3 && path[1]=="j") || (path.count==4 && path[1]=="wc" && path[2]=="join"),
              let id=path.last,id.range(of:"^[0-9]{9,11}$",options:.regularExpression) != nil else{return nil}
        return id
    }
    var meeting:String? {
        guard let u=serviceURL,let h=u.host?.lowercased() else{return nil}
        if zoomID != nil {return "Zoom"}
        let p=u.pathComponents
        guard p.count==3 else{return nil}
        if p[1]=="my",p[2].range(of:"^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$",options:.regularExpression) != nil,
           ["zoom.us","zoom.com"].contains(where:{h==$0 || h.hasSuffix("."+$0)}) {return "Zoom"}
        if ["my.mts-link.ru","my.webinar.ru","events.webinar.ru","events.mts-link.ru","mts-link.ru"].contains(h),
           p[1]=="link",p[2].range(of:"^[a-zA-Z0-9_-]{1,128}$",options:.regularExpression) != nil {return "МТС Линк"}
        if ["telemost.yandex.ru","telemost.yandex.com","telemost.360.yandex.ru","telemost.yandex.kz"].contains(h),
           p[1]=="j",p[2].range(of:"^[0-9]{3,20}$",options:.regularExpression) != nil {return "Телемост"}
        return nil
    }
    var route:(String,URL)? {
        guard let u=serviceURL,let host=u.host?.lowercased(),
              var parts=URLComponents(url:u,resolvingAgainstBaseURL:false) else{return nil}
        let p=u.pathComponents
        if let id=zoomID {
            var dest=URLComponents(string:"zoommtg://zoom.us/join")!
            var items=[URLQueryItem(name:"confno",value:id)]
            if let pwd=parts.queryItems?.first(where:{$0.name=="pwd"}) {items.append(pwd)}
            dest.queryItems=items
            return dest.url.map{("Zoom",$0)}
        }
        if ["t.me","telegram.me","www.t.me"].contains(host),p.count>=2 {
            return Self.telegram(Array(p.dropFirst()),parts.queryItems ?? []).map{("Telegram",$0)}
        }
        if ["figma.com","www.figma.com"].contains(host),p.count>=3,
           ["design","file","proto","board","slides","make","deck","draw","site"].contains(p[1]),
           p[2].range(of:"^[A-Za-z0-9_-]+$",options:.regularExpression) != nil {
            parts.scheme="figma"
            parts.host="www.figma.com"
            return parts.url.map{("Figma",$0)}
        }
        return nil
    }
    private static func telegram(_ path:[String],_ query:[URLQueryItem])->URL? {
        func numeric(_ value:String)->Bool {value.range(of:"^[1-9][0-9]{0,18}$",options:.regularExpression) != nil}
        var target=URLComponents()
        target.scheme="tg"
        var items=[URLQueryItem]()
        let p=path.first=="s" && path.count>1 ? Array(path.dropFirst()):path
        let first=p[0]
        if (p.count==1 && first.first=="+") || (p.count==2 && first=="joinchat") {
            let hash=first=="joinchat" ? p[1]:String(first.dropFirst())
            guard hash.range(of:"^[A-Za-z0-9_-]{5,128}$",options:.regularExpression) != nil,
                  !hash.allSatisfy(\.isNumber) else{return nil}
            target.host="join"
            items=[.init(name:"invite",value:hash)]
        } else {
            if p.count==3 && first=="c" && numeric(p[1]) && numeric(p[2]) {
                target.host="privatepost"
                items=[.init(name:"channel",value:p[1]),.init(name:"post",value:p[2])]
            } else {
                let reserved=["joinchat","share","proxy","socks","login","addstickers","addemoji","confirmphone","contact","invoice","boost","giftcode","settings","addlist","setlanguage","iv"]
                guard first.range(of:"^[A-Za-z][A-Za-z0-9_]{3,31}$",options:.regularExpression) != nil,
                      !reserved.contains(first.lowercased()),p.count<=3,p.dropFirst().allSatisfy(numeric) else{return nil}
                target.host="resolve"
                items=[.init(name:"domain",value:first)]
                if p.count==3 {items.append(.init(name:"thread",value:p[1]))}
                if p.count>=2 {items.append(.init(name:"post",value:p[p.count-1]))}
            }
            let allowed=["start","startgroup","startapp","thread","comment","single","t","profile","text","livestream","videochat"]
            for item in query where allowed.contains(item.name) && !items.contains(where:{$0.name==item.name}) {items.append(item)}
        }
        target.queryItems=items
        return target.url
    }
}

struct LinkOpener {
    enum Destination:Equatable {case application(URL),universal(URL),browser(URL)}
    var handles:(URL)->Bool
    var launch:(Destination,@escaping (Bool)->Void)->Void

    func preferred(_ clip:Clip)->Destination? {
        guard let url=clip.url else{return nil}
        if let (name,route)=clip.route {
            if handles(route) {return .application(route)}
            if name=="Figma",var beta=URLComponents(url:route,resolvingAgainstBaseURL:false) {
                beta.scheme="figma-beta"
                if let alternate=beta.url,handles(alternate){return .application(alternate)}
            }
        }
        if clip.meeting != nil || clip.route != nil {return .universal(url)}
        return .browser(url)
    }

    func open(_ clip:Clip,browserOnly:Bool=false){
        guard let url=clip.url,let first=browserOnly ? .browser(url):preferred(clip) else{return}
        launch(first){success in
            guard !success else{return}
            if case .browser=first {Quick.feedback("Браузер недоступен");return}
            launch(.browser(url)){if !$0 {Quick.feedback("Не удалось открыть ссылку")}}
        }
    }
    static let system=LinkOpener(handles:{NSWorkspace.shared.urlForApplication(toOpen:$0) != nil}) {destination,finished in
        let config=NSWorkspace.OpenConfiguration()
        let workspace=NSWorkspace.shared
        let completion:(NSRunningApplication?,Error?)->Void={app,error in
            DispatchQueue.main.async {finished(app != nil && error==nil)}
        }
        switch destination {
        case .application(let url):
            workspace.open(url,configuration:config,completionHandler:completion)
        case .universal(let url):
            config.requiresUniversalLinks=true
            workspace.open(url,configuration:config,completionHandler:completion)
        case .browser(let url):
            let probe=URL(string:"https://example.org")!
            guard let handler=workspace.urlForApplication(toOpen:probe) ?? workspace.urlForApplication(withBundleIdentifier:"com.apple.Safari") else{finished(false);return}
            workspace.open([url],withApplicationAt:handler,configuration:config,completionHandler:completion)
        }
    }
}
