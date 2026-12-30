import SwiftUI

struct DeviceView:View {
    @ObservedObject var model:Lesson
    let stage:Int
    let hero:Bool
    @AppStorage("trigger") var trigger=0
    @AppStorage("reverse") var reverse=true
    @State private var previousTrigger=0
    @State private var switchedAt = -10.0
    @AppStorage("hotKey") var hotKey=0
    @AppStorage("externalPad") var external=false
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.controlActiveState) var activeState
    @Environment(\.colorScheme) var colors
    var ink:Color {hero || colors == .dark ? .white:.black}
    var body:some View {
        let lights=model.lights
        let inactive=activeState == .inactive || stage==4
        return TimelineView(.animation(minimumInterval:hero ? 1.0/60.0:1.0/30.0,paused:reduce || inactive)){ t in
            Canvas{ctx,size in
                let seconds=t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:3.6)
                let scale=size.width/405
                ctx.scaleBy(x:scale,y:scale)
                ctx.translateBy(x:0,y:(size.height/scale-518)/2)
                let focusKey=stage==0 && hero && trigger != 2
                if trigger != 2 && (focusKey || !external || !hero || trigger==3) {
                    keyboard(&ctx,focus:focusKey,time:seconds,lights:lights)
                }
                if !focusKey {pad(&ctx,time:seconds)}
            }
        }
        .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.black,location:0.14),.init(color:.black,location:0.88),.init(color:.clear,location:1)],startPoint:.top,endPoint:.bottom))
        .onAppear{previousTrigger=trigger}
        .onChange(of:trigger){ newValue in
            previousTrigger=newValue==0 ? 1:0
            switchedAt=Date.timeIntervalSinceReferenceDate
        }
        .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.black,location:0.13),.init(color:.black,location:0.87),.init(color:.clear,location:1)],startPoint:.leading,endPoint:.trailing))
        .clipped().allowsHitTesting(false)
    }
    func keyboard(_ c:inout GraphicsContext,focus:Bool,time:Double,lights:[UInt16:Double]){
        let dt=max(0,Date.timeIntervalSinceReferenceDate-model.changed)
        let progress=model.pressed ? min(1,dt/0.075):max(0,1-dt/0.18)
        let real=progress*progress*(3-2*progress)
        let phase=time.truncatingRemainder(dividingBy:0.34)
        let demo = !model.visible && !model.finished && !model.first && time<(trigger==3 ? 0.34:0.68) ? pow(sin(phase * .pi/0.34),2):0
        let amount=reduce ? (model.pressed ? 1.0:0.0):max(real,dt<0.7 ? 0:demo)
        let now=Date.timeIntervalSinceReferenceDate
        if trigger==3 {
            let size:CGFloat=focus ? 82:51
            for (i,key) in ["⌥","⌘",["W","J","K"][min(2,max(0,hotKey))]].enumerated(){
                let x=202.5+CGFloat(i-1)*(size+9)-size/2
                let keyCode:UInt16=[58,55,UInt16(Shortcut.keys[min(2,max(0,hotKey))])][i]
                let level=max(amount,KeyPreview.intensity(lights[keyCode],at:now,still:reduce)*0.45)
                let rect=CGRect(x:x,y:(focus ? 220:118)+(reduce ? 0:level*3),width:size,height:size)
                let path=Path(roundedRect:rect,cornerRadius:12)
                c.fill(path,with:.color(ink.opacity(0.16+level*0.77)))
                c.stroke(path,with:.color(ink.opacity(0.25)))
                let label=Text(key).font(.system(size:size*0.39,weight:.medium)).foregroundColor(level>0.54 ? (ink == .white ? Color.black:.white):ink)
                c.draw(label,at:CGPoint(x:rect.midX,y:rect.midY))
            }
            return
        }
        let size:CGFloat=focus ? 87:49
        let t=reduce ? 1:min(1,max(0,(Date.timeIntervalSinceReferenceDate-switchedAt)/0.25))
        let mix=t*t*(3-2*t)
        func offset(_ mode:Int)->CGFloat {
            focus ? (mode==1 ? 61:-112):(mode==1 ? 128:24)
        }
        let left=offset(previousTrigger)+(offset(trigger)-offset(previousTrigger))*mix
        let y:CGFloat=focus ? 253:134
        let active=trigger==1 ? "control":"command"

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
                let code=KeyPreview.positions[name]
                let echo=code.map{KeyPreview.intensity(lights[$0],at:now,still:reduce)} ?? 0
                let level=hot ? amount:echo*0.47
                let rect=CGRect(x:x,y:y-size*CGFloat(r)+(reduce ? 0:level*3),width:size*width-6,height:size-6)
                if rect.maxX<0 || rect.minX>405 {continue}
                let path=Path(roundedRect:rect,cornerRadius:size*0.135)
                let strength:Double=hot ? 1:(r==0 ? 0.53:r==1 ? 0.34:0.19)
                if hot {
                    var glow=c
                    glow.addFilter(.blur(radius:15))
                    glow.fill(path,with:.color(ink.opacity(0.085+0.23*level)))
                }
                let bright=hot && level>0.53
                let fill:Double=hot ? 0.21+0.65*level:0.073*strength+level*0.34
                c.fill(path,with:.linearGradient(Gradient(colors:[ink.opacity(fill),ink.opacity(fill*0.64)]),startPoint:CGPoint(x:rect.midX,y:rect.minY),endPoint:CGPoint(x:rect.midX,y:rect.maxY)))
                c.stroke(path,with:.color(ink.opacity(0.25*strength+level*0.19)),lineWidth:1)
                let text=bright ? (ink == .white ? Color.black:.white):ink.opacity(min(1,strength+level*0.94))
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
                let lit=i==0 ? model.first || model.pressed:model.first && model.pressed
                c.fill(Path(roundedRect:CGRect(x:164+i*35,y:366,width:27,height:4),cornerRadius:2),with:.color(ink.opacity(lit ? 0.98:0.18)))
            }
        }
    }
    func pad(_ c:inout GraphicsContext,time:Double){
        let rect=CGRect(x:33,y:(external && hero && trigger != 3) || trigger==2 ? 143:198,width:339,height:224)
        let path=Path(roundedRect:rect,cornerRadius:external ? 20:13)
        c.fill(path,with:.linearGradient(Gradient(colors:[ink.opacity(0.09),ink.opacity(0.018)]),startPoint:CGPoint(x:203,y:rect.minY),endPoint:CGPoint(x:203,y:rect.maxY)))
        c.stroke(path,with:.color(ink.opacity(0.18)),lineWidth:1)
        c.clip(to:path)
        let p=reduce || stage==4 ? 0:sin(time*Double.pi/1.8)
        let live=model.direction
        let hint=stage==2 ? -1.0:stage==3 ? 1.0:0
        let x=live==0 ? hint*max(0,p)*62:abs(live)==2 ? Double(live)*35:0
        let sign=reverse ? 1.0:-1.0
        let travel=hero ? max(0,p)*48 : p*37
        let y=live==0 ? (stage==1 ? sign*travel:0):abs(live)==1 ? Double(live)*44*sign:0
        let point=CGPoint(x:rect.midX+x,y:rect.midY+y-13)
        for side:CGFloat in [-1,1] {
            let pt=CGPoint(x:point.x+side*22,y:point.y-side*7)
            let finger=Path(roundedRect:CGRect(x:pt.x-17,y:pt.y-17,width:34,height:113),cornerRadius:17)
            let bottom=CGPoint(x:pt.x,y:min(rect.maxY-2,pt.y+92))
            c.fill(finger,with:.linearGradient(Gradient(colors:[ink.opacity(live==0 ? 0.6:0.99),ink.opacity(0)]),startPoint:pt,endPoint:bottom))
            c.fill(Path(ellipseIn:CGRect(x:pt.x-7,y:pt.y-7,width:14,height:14)),with:.color(.black.opacity(0.62)))
        }
    }
}
