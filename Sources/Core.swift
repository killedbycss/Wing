import Foundation
import CryptoKit

struct Clip: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var date = Date()
    var deleted = false
    var title: String {
        if let invite=zoomInvite {
            if let id=invite.zoomID {return "Zoom · Встреча "+id}
            return "Zoom · Личная комната"
        }
        if let link=webLink,let u=link.url {
            if let name=link.meeting {return name+" · Встреча"}
            if link.route?.0=="Telegram" {return "Telegram · "+(u.path.hasPrefix("/+") || u.path.hasPrefix("/joinchat/") ? "Приглашение":String(u.path.dropFirst().prefix(38)))}
            if link.route?.0=="Figma" {return "Figma · "+(u.pathComponents.count>3 ? u.lastPathComponent:"Файл")}
            return (u.host ?? "Ссылка")+String(u.path.prefix(40))
        }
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
    for c in clips.reversed() where !c.deleted {
        if let link=c.webLink, let url=link.url,
           url.query != nil || url.fragment != nil || link.route != nil || link.meeting != nil {continue}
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
