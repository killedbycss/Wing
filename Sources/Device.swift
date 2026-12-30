import SwiftUI

struct DeviceView:View {
    @ObservedObject var model:Lesson
    let stage:Int
    let hero:Bool
    @AppStorage("trigger") var trigger=0
    @AppStorage("externalPad") var external=false
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.colorScheme) var colors
    var ink:Color {hero || colors == .dark ? .white:.black}
    var body:some View {
        TimelineView(.animation(minimumInterval:1/24,paused:reduce)){ t in
            Canvas{ctx,size in
                let seconds=t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:3.6)
                let scale=size.width/405
                ctx.scaleBy(x:scale,y:scale)
                ctx.translateBy(x:0,y:(size.height/scale-518)/2)
                let focusKey=stage==0 && hero && trigger < 2
                if focusKey || !external {
                    keyboard(&ctx,focus:focusKey,time:seconds)
                }
                if !focusKey {pad(&ctx,time:seconds)}
            }
        }
        .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.black,location:0.14),.init(color:.black,location:0.88),.init(color:.clear,location:1)],startPoint:.top,endPoint:.bottom))
        .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.black,location:0.13),.init(color:.black,location:0.87),.init(color:.clear,location:1)],startPoint:.leading,endPoint:.trailing))
        .clipped().allowsHitTesting(false)
    }
    func keyboard(_ c:inout GraphicsContext,focus:Bool,time:Double){
        let size:CGFloat=focus ? 87:49
        let left:CGFloat=focus ? (trigger==1 ? 61:-128):-165
        let y:CGFloat=focus ? 253:134
        let active=trigger==1 ? "control":"command"
        let pulse = !reduce && !model.visible && !model.first && (time<0.15 || (time>0.26 && time<0.41))
        let rows:[[(String,CGFloat)]]=[
            [("fn",1),("control",1),("option",1),("command",1.3),("",5.1),("command",1.3),("option",1)],
            [("⇧",2.3),("Z",1),("X",1),("C",1),("V",1),("B",1),("N",1),("M",1),(",",1),(".",1)],
            [("⇪",1.8),("A",1),("S",1),("D",1),("F",1),("G",1),("H",1),("J",1),("K",1),("L",1)],
            [("⇥",1.5),("Q",1),("W",1),("E",1),("R",1),("T",1),("Y",1),("U",1),("I",1),("O",1)]]
        for (r,row) in rows.enumerated(){
            var x=left
            for (name,width) in row {
                defer{x+=width*size}
                let hot=name==active && trigger < 2
                let pressed=hot && (model.pressed || pulse)
                let rect=CGRect(x:x,y:y-size*CGFloat(r)+(pressed ? 3:0),width:size*width-6,height:size-6)
                if rect.maxX<0 || rect.minX>405 {continue}
                let path=Path(roundedRect:rect,cornerRadius:size*0.135)
                let strength:Double=hot ? 1:(r==0 ? 0.53:r==1 ? 0.34:0.19)
                if hot {
                    var glow=c
                    glow.addFilter(.blur(radius:15))
                    glow.fill(path,with:.color(ink.opacity(pressed ? 0.32:0.065)))
                }
                let bright=pressed || (hot && model.first)
                let fill:Double=bright ? 0.86:hot ? 0.145:0.073*strength
                c.fill(path,with:.linearGradient(Gradient(colors:[ink.opacity(fill),ink.opacity(fill*0.64)]),startPoint:CGPoint(x:rect.midX,y:rect.minY),endPoint:CGPoint(x:rect.midX,y:rect.maxY)))
                c.stroke(path,with:.color(ink.opacity(0.25*strength)),lineWidth:1)
                let text=bright ? Color.black:ink.opacity(strength)
                let symbol=["control":"⌃","option":"⌥","command":"⌘","fn":"◎"][name]
                if let symbol {
                    c.draw(Text(symbol).font(.system(size:size*0.32,weight:.medium)).foregroundColor(text),at:CGPoint(x:rect.maxX-size*0.11,y:rect.minY+size*0.09),anchor:.topTrailing)
                    c.draw(Text(name).font(.system(size:size*0.15,weight:.medium)).foregroundColor(text),at:CGPoint(x:rect.minX+size*0.1,y:rect.maxY-size*0.1),anchor:.bottomLeading)
                }else {
                    c.draw(Text(name).font(.system(size:size*0.27,weight:.medium)).foregroundColor(text),at:CGPoint(x:rect.midX,y:rect.midY))
                }
            }
        }
        if focus {
            for i in 0...1 {
                let on=model.visible || (model.first && i==0)
                c.fill(Path(roundedRect:CGRect(x:164+i*35,y:366,width:27,height:4),cornerRadius:2),with:.color(ink.opacity(on ? 0.98:0.18)))
            }
        }
    }
    func pad(_ c:inout GraphicsContext,time:Double){
        let rect=CGRect(x:33,y:external ? 143:198,width:339,height:224)
        let path=Path(roundedRect:rect,cornerRadius:external ? 20:13)
        c.fill(path,with:.linearGradient(Gradient(colors:[ink.opacity(0.09),ink.opacity(0.018)]),startPoint:CGPoint(x:203,y:rect.minY),endPoint:CGPoint(x:203,y:rect.maxY)))
        c.stroke(path,with:.color(ink.opacity(0.18)),lineWidth:1)
        let p=reduce ? 0:sin(time*Double.pi/1.8)
        let live=model.direction
        let hint=stage==2 ? -1.0:stage==3 ? 1.0:0
        let x=live==0 ? hint*max(0,p)*62:abs(live)==2 ? Double(live)*35:0
        let y=live==0 ? (model.selection==1 ? (stage==2 ? 0:-p*37):Double(model.selection-1)*40):abs(live)==1 ? Double(live)*44:0
        let point=CGPoint(x:rect.midX+x,y:rect.midY+y-13)
        for side:CGFloat in [-1,1] {
            let pt=CGPoint(x:point.x+side*22,y:point.y-side*7)
            let finger=Path(roundedRect:CGRect(x:pt.x-17,y:pt.y-17,width:34,height:113),cornerRadius:17)
            let bottom=CGPoint(x:pt.x,y:pt.y+92)
            c.fill(finger,with:.linearGradient(Gradient(colors:[ink.opacity(live==0 ? 0.6:0.99),ink.opacity(0)]),startPoint:pt,endPoint:bottom))
            c.fill(Path(ellipseIn:CGRect(x:pt.x-7,y:pt.y-7,width:14,height:14)),with:.color(.black.opacity(0.62)))
        }
    }
}
