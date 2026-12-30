import Foundation
import CryptoKit

struct Clip: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var date = Date()
    var deleted = false
    var url: URL? {
        guard !text.contains(where: { $0.isWhitespace }),
              let u = URL(string:text), ["https","http"].contains(u.scheme?.lowercased()),
              u.user == nil, u.password == nil, let host = u.host, !host.isEmpty else { return nil }
        return u
    }
    var route: (String,URL)? {
        guard let u = url, u.scheme == "https", u.port == nil, let host = u.host?.lowercased() else { return nil }
        let path = u.pathComponents
        if (host == "zoom.us" || host.hasSuffix(".zoom.us")), path.count == 3,
           path[1] == "j", path[2].range(of:"^[0-9]{9,11}$",options:.regularExpression) != nil {
            var dest = URLComponents(string:"zoommtg://zoom.us/join")!
            var items = [URLQueryItem(name:"confno",value:path[2])]
            if let pwd = URLComponents(url:u,resolvingAgainstBaseURL:false)?.queryItems?.first(where:{$0.name=="pwd"}) { items.append(pwd) }
            dest.queryItems = items
            if let target = dest.url { return ("Zoom",target) }
        }
        if host == "t.me", path.count == 2, path[1].range(of:"^[A-Za-z][A-Za-z0-9_]{4,31}$",options:.regularExpression) != nil,
           let dest = URL(string:"tg://resolve?domain="+path[1]) { return ("Telegram",dest) }
        if ["figma.com","www.figma.com"].contains(host), path.count >= 3, ["design","file","proto","board"].contains(path[1]),
           var dest = URLComponents(url:u,resolvingAgainstBaseURL:false) {
            dest.scheme = "figma"
            if let target = dest.url { return ("Figma",target) }
        }
        return nil
    }
    var title: String {
        if let u = url { return (route?.0 ?? u.host ?? "Ссылка") + String(u.path.prefix(40)) }
        return text.prefix(65).split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
    }
    var clean: String? {
        guard let u = url, var c = URLComponents(url:u,resolvingAgainstBaseURL:false), let q = c.percentEncodedQuery else {return nil}
        let left = q.components(separatedBy:"&").filter {
            let key = String($0.prefix(while:{$0 != "="})).lowercased()
            return !key.hasPrefix("utm_") && !["fbclid","gclid"].contains(key)
        }.joined(separator:"&")
        guard left != q else {return nil}
        c.percentEncodedQuery = left.isEmpty ? nil : left
        return c.string
    }
}
func valid(_ s:String)->Bool {
    !s.isEmpty && s.utf8.count <= 32768 && !s.allSatisfy(\.isWhitespace)
}
func insert(_ item:Clip, into list:inout [Clip]) {
    guard valid(item.text) else {return}
    list.removeAll{$0.text == item.text}
    list.insert(item,at:0)
    if list.count > 40 { list.removeLast(list.count-40) }
}

// Never persist temporary deletions or links carrying query parameters.
func archive(_ url:URL, data:Data,key:SymmetricKey) throws {
    let clips = try JSONDecoder().decode([Clip].self,from:data)
    var result = [Clip]()
    for c in clips.reversed() where !c.deleted && c.url?.query == nil && c.url?.fragment == nil && c.route == nil {
        insert(c,into:&result)
    }
    let fm = FileManager.default
    if result.isEmpty {
        if fm.fileExists(atPath:url.path) { try fm.removeItem(at:url) }
        return
    }
    try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    try Vault.seal(JSONEncoder().encode(result),key,"history").write(to:url,options:.atomic)
}

enum Dial { enum Event:Equatable { case turn(Int), accept, cancel } }
