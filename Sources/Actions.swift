import AppKit

enum DataAction {
    case mail(String), map(String), event(Date,TimeInterval)

    static let detector=try? NSDataDetector(types:NSTextCheckingResult.CheckingType.date.rawValue | NSTextCheckingResult.CheckingType.address.rawValue)
    static func detect(_ input:String)->DataAction? {
        let s=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard s.utf16.count<=500,!s.isEmpty else{return nil}
        if s.range(of:"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+[.][A-Za-z]{2,}$",options:.regularExpression) != nil {return .mail(s)}
        if s.range(of:#"^(?:[01]?\d|2[0-3]):[0-5]\d$"#,options:.regularExpression) != nil {
            let parts=s.split(separator:":").compactMap{Int($0)}
            if parts.count==2,let date=Calendar.current.nextDate(after:Date(),matching:DateComponents(hour:parts[0],minute:parts[1]),matchingPolicy:.nextTime) {return .event(date,3600)}
        }
        if let match=detector?.firstMatch(in:s,range:NSRange(s.startIndex...,in:s)){
            if let date=match.date {return .event(date,match.duration>0 ? match.duration:3600)}
            if match.resultType == .address,let range=Range(match.range,in:s){return .map(String(s[range]))}
        }
        if s.range(of:#"(?i)(улица|ул\.|проспект|переулок|шоссе|набережная)\s+.+\d"#,options:.regularExpression) != nil {return .map(s)}
        return nil
    }
    var symbol:String {
        switch self {
        case .mail:return "envelope"
        case .map:return "map"
        case .event:return "calendar"
        }
    }
    var title:String {
        switch self {
        case .mail:return "Написать письмо…"
        case .map:return "Открыть в Картах"
        case .event(let date,_):return "Календарь · "+date.formatted(date:.numeric,time:.shortened)
        }
    }
    var url:URL? {
        switch self {
        case .mail(let s):return URL(string:"mailto:"+s.replacingOccurrences(of:"%",with:"%25"))
        case .map(let s):
            var parts=URLComponents(string:"https://maps.apple.com/")
            parts?.queryItems=[URLQueryItem(name:"q",value:s)]
            return parts?.url
        case .event:return nil
        }
    }
    static func calendarFile(_ date:Date,_ duration:TimeInterval)->Data {
        let format=DateFormatter()
        format.locale=Locale(identifier:"en_US_POSIX")
        format.timeZone=TimeZone(secondsFromGMT:0)
        format.dateFormat="yyyyMMdd'T'HHmmss'Z'"
        let lines=["BEGIN:VCALENDAR","VERSION:2.0","PRODID:-//Wing//Calendar//RU","BEGIN:VEVENT",
                   "UID:"+UUID().uuidString+"@wing.local","DTSTAMP:"+format.string(from:Date()),
                   "DTSTART:"+format.string(from:date),"DTEND:"+format.string(from:date.addingTimeInterval(duration)),
                   "SUMMARY:Встреча","END:VEVENT","END:VCALENDAR",""]
        return Data(lines.joined(separator:"\r\n").utf8)
    }
    func open(){
        if let url {
            if !NSWorkspace.shared.open(url){Quick.feedback("Нет приложения для ссылки")}
        } else if case let .event(date,duration)=self {
            let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".ics")
            do {
                try Self.calendarFile(date,duration).write(to:file,options:.atomic)
                if !NSWorkspace.shared.open(file){Quick.feedback("Не удалось открыть календарь")}
                DispatchQueue.global().asyncAfter(deadline:.now()+600){try? FileManager.default.removeItem(at:file)}
            } catch {Quick.feedback("Не удалось создать событие")}
        }
    }
}
