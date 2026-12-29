import Foundation
import CoreGraphics

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}
struct Layer: Decodable {
    let type: String?
    let x,y,rotation,opacity: Double
    let width,height: Double?
    let color: String
    let text: String?
    let size,after: Int?
    let bold: Bool?
}
struct Card: Decodable {
    let application: String
    let version: Int
    let layers: [Layer]
    let texts: [Layer]?
}
enum Action {
    case click(CGPoint), drag(CGPoint,CGPoint), paste(String), check(String)
}
struct Job {
    let name: String
    let actions: [Action]
}
let colors = "000000 586a8b fe9dbe e43032 fff355 11d4bd 3f48bb ffffff 8649d6 ff65bb fb983b c4e437 26cbf8 99cdff a0a0a0 da80fb e6226e ffc315 009432 0053dd 713e27 eba27f fae6e1 ff35c2 4cfdff 68ff4c".split(separator:" ").map{"#"+$0}
let shapes = ["circle","square","roundedSquare","triangle","star","heart","cross","balloon","halfCircle","moonCurve","moonEdge","pill","glow"]
func point(_ x:Double,_ y:Double)->CGPoint { CGPoint(x:x.rounded(),y:y.rounded()) }
let origin = point(836,794)
func job(_ l:Layer, text:Bool) throws ->Job {
    guard (0...1).contains(l.x), (0...1).contains(l.y), (0.01...1).contains(l.opacity),
          let c=colors.firstIndex(of:l.color.lowercased()) else {throw Problem("좌표, 불투명도 또는 색상 오류")}
    let target=point(476+708*l.x,278+1044*l.y)
    let angle=l.rotation.truncatingRemainder(dividingBy:360) * .pi / 180
    var actions=[Action]()
    func turn(_ u:Double,_ v:Double, scale:Double=1) {
        guard angle != 0 else {return}
        let dx = -u*cos(angle)-v*sin(angle), dy = v*cos(angle)-u*sin(angle)
        let k = min(scale, 580/max(1,abs(dy)), 700/max(1,abs(dx)))
        actions.append(.drag(point(836-u,794+v),point(836+k*dx,794+k*dy)))
    }
    func style() {
        actions.append(.click(point(Double(1665+112*(c%7)),Double(620+107*(c/7)))))
        if text {actions.append(.drag(point(2017,950),point(1785,950)))}
        let percent=(l.opacity*100).rounded()
        if percent<100 { actions.append(.drag(point(2230,1048),point(1806+4.26*percent,1048))) }
    }
    let name:String
    if text {
        guard let s=l.text, !s.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              s.utf16.count==1, s.unicodeScalars.allSatisfy({!CharacterSet.controlCharacters.contains($0)}),
              l.bold==false, l.size==20 else {throw Problem("현재 텍스트는 크기 20, 일반체 한 글자만 지원합니다.")}
        name="text"
        actions += [.click(point(2314,340)),.check("textTab"),.click(point(1999,482)),.check("dialog"),
                    .click(point(1190,693)),.paste(s),.click(point(1395,1040)),.check("text")]
        style()
        turn(37,38,scale:2)
    } else {
        guard let kind=l.type, let idx=shapes.firstIndex(of:kind), [0,1,3,7,8,9,12].contains(idx),
              let width=l.width,let height=l.height,width>0,height>0 else {throw Problem("지원하지 않는 도형 또는 크기")}
        name=kind
        let d:Double = idx==3 ? 305 : (idx<2 ? 259 : 281)
        let u=56+(708*width).rounded()/2, v=56+(1044*height).rounded()/2
        actions += [.click(point(2187,340)),.check("menu"),
                    .click(point([1708,1903,2097,2292][idx%4],[503,689,877,1063][idx/4])),.check("shape")]
        style()
        actions += [.drag(point(836-d,794),point(836-u,794)),.drag(point(836,794-d),point(836,794-v))]
        turn(u,v)
    }
    if target != origin {actions.append(.drag(origin,target))}
    for action in actions {
        let points:[CGPoint]
        switch action {
        case .drag(let a,let b): points=[a,b]
        case .click(let p): points=[p]
        default: continue
        }
        guard points.allSatisfy({(20...2390).contains($0.x) && (100...1398).contains($0.y) && ($0.x<1580 || $0.y<1120)}) else {throw Problem("조절점이 편집 영역을 벗어납니다.")}
    }
    return Job(name:name,actions:actions)
}
func plan(_ data:Data) throws -> [Job] {
    let card=try JSONDecoder().decode(Card.self,from:data)
    let texts=card.texts ?? [], n=card.layers.count
    guard card.version==1,card.application=="epic-seven-profile-card-studio",n>0,
          texts.count<=20,n+texts.count<=130,texts.allSatisfy({(0...n).contains($0.after ?? n)}) else {throw Problem("카드 형식, 수량 또는 텍스트 순서 오류")}
    var jobs=[Job]()
    for i in 0...n {
        do {
            for t in texts where (t.after ?? n)==i {jobs.append(try job(t,text:true))}
            if i<n {jobs.append(try job(card.layers[i],text:false))}
        } catch {throw Problem("\(jobs.count+1)번째 항목 오류 — \(error)")}
    }
    return jobs
}
