import SwiftUI

struct WingSignature:View {
    let title:String
    static let mark:NSImage? = {
        let file=Bundle.main.url(forResource:"MenuWing",withExtension:"svg") ?? URL(fileURLWithPath:"Assets/MenuWing.svg")
        return NSImage(contentsOf:file)
    }()
    var body:some View {
        HStack(spacing:9){
            if let mark=Self.mark {
                Image(nsImage:mark).resizable().scaledToFit().frame(width:23,height:23).accessibilityHidden(true)
            }
            Text("WING").tracking(2)
            Text("/").foregroundStyle(.white.opacity(0.3))
            Text(title).tracking(0.8).foregroundStyle(.white.opacity(0.62))
        }.font(.system(size:12,weight:.medium,design:.monospaced))
    }
}

// A quiet horizon echoing the three porthole icons. No animation loop is
// needed for this background; the menu is the only moving part of the scene.
struct Horizon:View {
    var hero=false
    @Environment(\.accessibilityReduceTransparency) var solid
    var body:some View {
        ZStack {
            Color(red:0.031,green:0.039,blue:0.055)
            if !solid {
                RadialGradient(colors:[Color(red:0.12,green:0.18,blue:0.26).opacity(hero ? 0.9:0.36),.clear],center:UnitPoint(x:0.84,y:0.48),startRadius:0,endRadius:398)
                if hero {
                    Canvas {ctx,size in
                        let center=CGPoint(x:1.35*size.width,y:1.89*size.height)
                        let radius=size.width*1.01
                        let earth=Path(ellipseIn:CGRect(x:center.x-radius,y:center.y-radius,width:2*radius,height:2*radius))
                        for (width,opacity) in [(92.0,0.14),(28,0.27),(8,0.38)] {
                            var light=ctx
                            light.addFilter(.blur(radius:width*0.8))
                            light.stroke(earth,with:.color(Color(red:0.44,green:0.70,blue:1).opacity(opacity)),lineWidth:width)
                        }
                        ctx.fill(earth,with:.radialGradient(Gradient(colors:[Color(red:0.025,green:0.035,blue:0.05),Color(red:0.04,green:0.075,blue:0.12),Color(red:0.14,green:0.25,blue:0.37),Color(red:0.61,green:0.77,blue:0.9)]),center:center,startRadius:radius-67,endRadius:radius+3))
                        ctx.stroke(earth,with:.color(.white.opacity(0.56)),lineWidth:1.1)
                        for i in 0..<104 {
                            let x=(Double(i)*0.618033989).truncatingRemainder(dividingBy:1)*size.width
                            let y=(Double(i*i+3)*0.2443).truncatingRemainder(dividingBy:1)*size.height
                            guard hypot(x-center.x,y-center.y)>radius+6 else{continue}
                            let d=i%11==0 ? 1.8:1.1
                            ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:d,height:d)),with:.color(.white.opacity(0.14+Double(i%7)*0.056)))
                        }
                    }.mask(LinearGradient(colors:[.clear,.white],startPoint:UnitPoint(x:0.33,y:0.5),endPoint:UnitPoint(x:0.85,y:0.5)))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct WingSample:View {
    @State private var active=1
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) var still
    private let commands=["Исправить","Перевести","Закрепить"]
    private let symbols=["keyboard","character.bubble","pin"]
    var body:some View {
        HStack(spacing:9){
            Image(systemName:symbols[active]).font(.system(size:22,weight:.medium)).foregroundStyle(.black)
                .frame(width:48,height:48).background(.white,in:Circle())
            Image(systemName:"arrowtriangle.right.fill").font(.system(size:13))
                .rotationEffect(.degrees(Double(active-1)*32))
            VStack(spacing:0){
                ForEach(commands.indices,id:\.self){i in
                    Button{active=i}label:{
                        Text(commands[i]).font(.system(size:16,weight:.medium))
                            .foregroundStyle(active==i ? Color.black:.white)
                            .padding(.leading,16).frame(width:188,height:42,alignment:.leading)
                            .background{if active==i {Capsule().fill(.white).matchedGeometryEffect(id:"row",in:highlight)}}
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).onHover{if $0 {active=i}}
                    .accessibilityHint("Пример команды")
                }
            }.padding(6).modifier(Shell())
        }.shadow(color:.black.opacity(0.38),radius:21,y:12)
        .animation(still ? nil:.easeOut(duration:0.14),value:active)
    }
}
