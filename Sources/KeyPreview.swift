import SwiftUI

// Physical positions, independent of the active input language. All lights
// expire inside the practice view. Never read the event's characters.
enum KeyPreview {
    static let positions:[String:UInt16] = [
        "Q":12,"W":13,"E":14,"R":15,"T":17,"Y":16,"U":32,"I":34,"O":31,
        "A":0,"S":1,"D":2,"F":3,"G":5,"H":4,"J":38,"K":40,"L":37,
        "Z":6,"X":7,"C":8,"V":9,"B":11,"N":45,"M":46,",":43,".":47,
        "⇧":56,"option":58,"control":59,"command":55,"":49
    ]
    static let codes=Set(positions.values)
    static func position(_ code:UInt16)->UInt16 {
        [54:55,60:56,61:58,62:59,76:36][code] ?? code
    }
}

extension Lesson {
    func light(_ code:UInt16){
        let position=KeyPreview.position(code)
        guard KeyPreview.codes.contains(position) else{return}
        let now=Date.timeIntervalSinceReferenceDate
        lights[position]=now
        DispatchQueue.main.asyncAfter(deadline:.now()+0.32){[weak self] in
            guard self?.lights[position]==now else{return}
            self?.lights.removeValue(forKey:position)
        }
    }
}
extension KeyPreview {
    static func intensity(_ start:Double?,at time:Double,still:Bool)->Double {
        guard let start else{return 0}
        let age=max(0,time-start)
        if still {return age<0.18 ? 1:0}
        let a=0.23+0.77*min(1,age/0.045)
        let b=min(1,max(0,(age-0.065)/0.255))
        return a*(1-b*b*(3-2*b))
    }
}
