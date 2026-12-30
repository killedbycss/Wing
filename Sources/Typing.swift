import AppKit

extension Quick {
    // Preserve separators and punctuation. Only translate a contiguous run
    // of recognizable mistyped words, ending at the insertion point.
    static let shortWords:Set<String> = [
        "я","и","в","мир","как","что","всё","все","это","мой","вам","кто","она","тут","так",
        "там","где","ещё","еще","вас","его","он","не","по","да","нет","за","из","до","на",
        "мы","ты","ну","and","are","you","the","a","an","on","to","in","at","is","of","my"
    ]
    static func typedPhrase(_ text:String)->String? {
        guard valid(text) else{return nil}
        let words=text.split(whereSeparator:{$0.isWhitespace})
        var latin:Bool?
        var changes=[(Range<String.Index>,String)]()
        var confident=false
        var cache=[String:Bool]()
        for token in words.reversed() {
            guard !token.contains("@"),!token.contains("/"),!token.contains("_") else{break}
            guard let first=token.firstIndex(where:{$0.isLetter}),
                  let last=token.lastIndex(where:{$0.isLetter}) else{
                if token.allSatisfy({$0.isPunctuation || $0.isNumber || $0.isSymbol}) {continue}
                break
            }
            let range=first..<text.index(after:last)
            let word=String(text[range])
            let isLatin=text[first].isASCII
            guard latin==nil || latin==isLatin,word.count<=48,
                  word.allSatisfy({$0.isLetter && $0.isASCII==isLatin}) else{break}
            let replacement=layout(word)
            guard replacement != word else{break}
            let simple=word.count<4 && shortWords.contains(replacement.lowercased())
            let key=word.lowercased()
            let likely=cache[key] ?? likelyMistake(word)
            cache[key]=likely
            guard likely || simple else{break}
            latin=isLatin
            confident = confident || likely || (simple && word.count==3 && !changes.isEmpty)
            changes.append((range,replacement))
        }
        guard confident else{return nil}
        var result=""
        var cursor=text.startIndex
        for (range,replacement) in changes.reversed() {
            result+=text[cursor..<range.lowerBound]
            result+=replacement
            cursor=range.upperBound
        }
        result+=text[cursor...]
        return result
    }
}

extension Focus {
    // A single snapshot is used for preview, validation and replacement.
    // Do not synthesize keystrokes, select a word or overwrite the pasteboard.
    static func patched(_ original:String,range:CFRange,expected:String,value:String)->String? {
        let ns=original as NSString
        guard valid(original),valid(value),range.location>=0,range.length>=0,
              range.location<=ns.length,range.length<=ns.length-range.location else{return nil}
        let span=NSRange(location:range.location,length:range.length)
        guard ns.substring(with:span).utf16.elementsEqual(expected.utf16) else{return nil}
        return ns.replacingCharacters(in:span,with:value)
    }

    var automaticCorrection:String? {
        guard canWrite,let text=clip?.text,clip?.url==nil else{return nil}
        let source=inferred ? typedPrefix ?? text:text
        guard let mapped=Quick.typedPhrase(source) else{return nil}
        let value=Glossary.current.protect(source,mapped)
        return value==source ? nil:value
    }

    @discardableResult
    func directCorrection(_ value:String)->Bool {
        guard canWrite,let expected=typedPrefix ?? clip?.text,valid(value),
              expected.utf16.count==value.utf16.count,expected != value else{return false}
        let span=typedPrefix==nil ? range:CFRange(location:0,length:expected.utf16.count)
        var cursor=CFRange(location:target.location+target.length,length:0)
        if let local {
            let r=local.selectedRange()
            guard local.window?.isVisible==true,local.window?.firstResponder===local,
                  r.location==target.location,r.length==target.length,
                  Self.patched(local.string,range:span,expected:expected,value:value) != nil else{return false}
            local.insertText(value,replacementRange:NSRange(location:span.location,length:span.length))
            local.setSelectedRange(NSRange(location:cursor.location,length:0))
            return true
        }
        guard let el=element,sameContext(Focus.read(beforeCaret:true,whole:whole)) else{return false}
        var raw:CFTypeRef?
        var writable=DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(el,kAXValueAttribute as CFString,&writable) == .success,writable.boolValue,
              AXUIElementCopyAttributeValue(el,kAXValueAttribute as CFString,&raw) == .success,
              let original=raw as? String,
              let next=Self.patched(original,range:span,expected:expected,value:value),
              next.utf16.count==original.utf16.count,valid(next) else{return false}
        if let pos=AXValueCreate(.cfRange,&cursor) {
            if cursor.location != next.utf16.count {
                guard AXUIElementIsAttributeSettable(el,kAXSelectedTextRangeAttribute as CFString,&writable) == .success,
                      writable.boolValue else{return false}
            }
            guard let now=Self.selection(el),now.location==target.location,now.length==target.length,
                  AXUIElementCopyAttributeValue(el,kAXValueAttribute as CFString,&raw) == .success,
                  let current=raw as? String,current.utf16.elementsEqual(original.utf16),
                  AXUIElementSetAttributeValue(el,kAXValueAttribute as CFString,next as CFString) == .success else{return false}
            AXUIElementSetAttributeValue(el,kAXSelectedTextRangeAttribute as CFString,pos)
            return true
        }
        return false
    }
}
