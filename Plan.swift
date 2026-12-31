import Foundation
import AppKit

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
let boldControl = point(1790,1242)
let origin = point(836,794)
let confirmText = point(1395,1040)

// Milliseconds. Keep clipboard and dialog timing independent of pointer speed.
struct InputTiming: Equatable {
    let move, clickHold, dragHold, steps, stepDelay, clickWait, dragWait: UInt32
    static let standard = InputTiming(move:40, clickHold:65, dragHold:80, steps:12, stepDelay:16, clickWait:175, dragWait:145)
    static let stable = InputTiming(move:90, clickHold:120, dragHold:120, steps:24, stepDelay:18, clickWait:520, dragWait:520)

    func clickTiming(_ p:CGPoint) -> InputTiming {
        p == confirmText ? .stable : self
    }
    static let pasteHold: UInt32 = 450
    static let pasteWait: UInt32 = 520

    func delay(_ action:Action) -> UInt32 {
        switch action {
        case .click(let p):
            let t = clickTiming(p)
            return t.move + t.clickHold + t.clickWait
        case .drag: return move + dragHold + steps*stepDelay + dragWait
        case .paste: return Self.pasteHold + Self.pasteWait
        case .check: return 0 // Screen checks depend on game response.
        }
    }
}
// Studio measures ordinary spaces as 0.2 em and full-width spaces as 1 em.
func textLayout(_ text:String, size:Double, bold:Bool) -> [(glyph:NSAttributedString?,width:CGFloat)] {
    let font = NSFont.systemFont(ofSize:size,weight:bold ? .bold : .regular)
    var parts:[(NSAttributedString?,CGFloat)] = []
    var run = ""
    func flush() {
        guard !run.isEmpty else { return }
        let glyph = NSAttributedString(string:run,attributes:[.font:font])
        parts.append((glyph,glyph.size().width))
        run = ""
    }
    for c in text {
        if c.isWhitespace {
            flush()
            parts.append((nil, size * ("\u{2001}\u{2003}\u{3000}".contains(c) ? 1 : 0.2)))
        } else { run.append(c) }
    }
    flush()
    while let last = parts.last, last.0 == nil { parts.removeLast() }
    return parts
}

func validText(_ s:String) -> Bool {
    let values = s.unicodeScalars
    guard !s.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
          values.allSatisfy({$0.value <= 65535 && !CharacterSet.controlCharacters.contains($0)}) else { return false }
    let korean = values.filter { (0xac00...0xd7a3).contains($0.value) || (0x3131...0x318e).contains($0.value) }.count
    return values.count <= (korean > 0 && korean < values.count ? 14 : 15)
}

func job(_ l:Layer, text:Bool) throws ->Job {
    guard (0...1).contains(l.x), (0...1).contains(l.y), (0.01...1).contains(l.opacity),
          let c=colors.firstIndex(of:l.color.lowercased()) else {throw Problem("좌표, 불투명도 또는 색상 오류")}
    let target=point(476+708*l.x,278+1044*l.y)
    let angle=l.rotation.truncatingRemainder(dividingBy:360) * .pi / 180
    var actions=[Action]()
    func turn(_ u:Double,_ v:Double, scale:Double=1, cy:Double=794) {
        guard angle != 0 else {return}
        let dx = -u*cos(angle)-v*sin(angle), dy = v*cos(angle)-u*sin(angle)
        let k = min(scale, (dy > 0 ? 1380-cy : cy-120)/max(1,abs(dy)), 700/max(1,abs(dx)))
        actions.append(.drag(point(836-u,cy+v),point(836+k*dx,cy+k*dy)))
    }
    func style() {
        actions.append(.click(point(Double(1665+112*(c%7)),Double(620+107*(c/7)))))
        if text, let size=l.size {
            if size != 80 {
                let x = size == 20 ? 1785 : 1791 + Double(size-20)*430/120
                actions.append(.drag(point(2017,950),point(x,950)))
            }
            if l.bold == true { actions.append(.click(boldControl)) }
        }
        let percent=(l.opacity*100).rounded()
        if percent<100 { actions.append(.drag(point(2230,1048),point(1806+4.26*percent,1048))) }
    }
    let name:String
    if text {
        guard let s=l.text, let size=l.size, let bold=l.bold else { throw Problem("텍스트 속성 오류") }
        name="text"
        actions += [.click(point(2314,340)),.check("textTab"),.click(point(1999,482)),.check("dialog"),
                    .click(point(1190,693)),.paste(s),.click(confirmText),.check("text")]
        style()
        let width = textLayout(s,size:Double(size),bold:bold).reduce(0.0) { $0 + $1.width }
        let halfWidth = s.utf16.count == 1 && size == 20 ? 37 : (width+20)*708/756
        turn(halfWidth,(Double(size)+20)*1044/1116,scale:2)
    } else {
        guard let kind=l.type, let idx=shapes.firstIndex(of:kind),
              let width=l.width,let height=l.height,width>0,height>0 else {throw Problem("지원하지 않는 도형 또는 크기")}
        name=kind
        // Native mask side length scaled to the reference game canvas, plus handle margin.
        let nativeSide: Double
        switch kind {
        case "square", "circle", "roundedSquare": nativeSide=216
        case "triangle": nativeSide=266
        case "heart": nativeSide=254
        case "cross": nativeSide=294
        default: nativeSide=240
        }
        let d = 56 + (nativeSide * 0.9375).rounded()
        let u=56+(708*width).rounded()/2, v=56+(1044*height).rounded()/2
        actions += [.click(point(2187,340)),.check("menu"),
                    .click(point([1708,1903,2097,2292][idx%4],[503,689,877,1063][idx/4])),.check("shape")]
        style()
        actions.append(.drag(point(836-d,794),point(836-u,794)))
        // Move the centre temporarily to keep both the top resize handle
        // and the lower-left rotation handle inside the game window.
        let resizeY = max(794, v+110)
        let turnY = angle == 0 ? resizeY : min(794, 1380-v)
        if resizeY != 794 { actions.append(.drag(origin,point(836,resizeY))) }
        actions.append(.drag(point(836,resizeY-d),point(836,resizeY-v)))
        if resizeY != turnY { actions.append(.drag(point(836,resizeY),point(836,turnY))) }
        turn(u,v,cy:turnY)
        if turnY != 794 { actions.append(.drag(point(836,turnY),origin)) }
    }
    if target != origin {actions.append(.drag(origin,target))}
    for action in actions {
        let points:[CGPoint]
        switch action {
        case .drag(let a,let b): points=[a,b]
        case .click(let p): points = p == boldControl ? [] : [p]
        default: continue
        }
        guard points.allSatisfy({(20...2390).contains($0.x) && (100...1398).contains($0.y) && ($0.x<1580 || $0.y<1120)}) else {throw Problem("조절점이 편집 영역을 벗어납니다.")}
    }
    return Job(name:name,actions:actions)
}
func plan(_ data:Data) throws -> [Job] {
    return try plan(validatedCard(data))
}
func validatedCard(_ data:Data) throws -> Card {
    let card=try JSONDecoder().decode(Card.self,from:data)
    let texts=card.texts ?? [], n=card.layers.count
    guard card.version==1,card.application=="epic-seven-profile-card-studio",n>0,
          texts.count<=20,n+texts.count<=130,texts.allSatisfy({(0...n).contains($0.after ?? n)}) else {throw Problem("카드 형식, 수량 또는 텍스트 순서 오류")}
    for (i,l) in (card.layers+texts).enumerated() {
        guard (0...1).contains(l.x), (0...1).contains(l.y), (0.01...1).contains(l.opacity),
              colors.contains(l.color.lowercased()) else { throw Problem("\(i+1)번째 항목의 좌표, 불투명도 또는 색상 오류") }
        if i<n {
            guard let kind=l.type, shapes.contains(kind), let w=l.width, let h=l.height,
                  w>0,h>0,w<=10,h<=10 else {throw Problem("\(i+1)번째 도형 종류 또는 크기 오류")}
        } else {
            guard let s=l.text, validText(s), let size=l.size, (20...140).contains(size), l.bold != nil else {
                throw Problem("\(i-n+1)번째 텍스트 내용 또는 크기 오류")
            }
        }
    }
    return card
}
func plan(_ card:Card) throws -> [Job] {
    let texts=card.texts ?? [], n=card.layers.count
    var jobs=[Job]()
    for i in 0...n {
        do {
            for t in texts where (t.after ?? n)==i {jobs.append(try job(t,text:true))}
            if i<n {jobs.append(try job(card.layers[i],text:false))}
        } catch {throw Problem("\(jobs.count+1)번째 항목 오류 — \(error)")}
    }
    return jobs
}

// Plan coordinates are pixels in the original 2426 × 1410 capture.
// The game draws around the centre of its content, below the title bar.
struct Viewport {
    let area: CGRect
    let pixels: CGSize

    init(width: Int, height: Int, gray: [UInt8]) throws {
        guard width >= 480, height >= 270, gray.count == width * height else {
            throw Problem("게임 화면이 너무 작습니다.")
        }
        // Scan from the game outwards. Stop at a flat dark letterbox bar
        // or a flat title bar. Ignore rounded corners and window controls.
        func extent(_ length: Int, _ cross: Int, _ vertical: Bool) -> Range<Int> {
            func border(_ i: Int) -> Bool {
                var low = 255, high = 0
                for j in stride(from: cross/5, to: cross*4/5, by: max(1,cross/100)) {
                    let value = Int(gray[vertical ? i*width+j : j*width+i])
                    low = min(low,value)
                    high = max(high,value)
                    if high-low > 5 { return false }
                }
                return high < 48 || (vertical && low > 195)
            }
            var lo = length/2, hi = lo
            while lo > 0 && !border(lo-1) { lo -= 1 }
            while hi < length && !border(hi) { hi += 1 }
            return lo..<hi
        }
        let x = extent(width,height,false), y = extent(height,width,true)
        let ratio = Double(x.count)/Double(max(1,y.count))
        guard x.count >= 480, (1.73...1.83).contains(ratio) else {
            throw Problem("게임 영역을 확인할 수 없습니다. 도형 목록을 열고 창 크기를 조절해 주세요.")
        }
        area = CGRect(x:x.lowerBound,y:y.lowerBound,width:x.count,height:y.count)
        pixels = CGSize(width:width,height:height)
    }
    func pixel(_ p: CGPoint) -> CGPoint {
        let scale = min(area.width/2400,area.height/1346)
        return CGPoint(x:area.midX + (p.x-1213)*scale, y:area.midY + (p.y-737)*scale)
    }
    func screen(_ p: CGPoint, in frame: CGRect) -> CGPoint {
        let q = pixel(p)
        return CGPoint(x:frame.minX+q.x*frame.width/pixels.width,
                       y:frame.minY+q.y*frame.height/pixels.height)
    }
}
