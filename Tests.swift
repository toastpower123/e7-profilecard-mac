import Foundation
import CoreGraphics
@main struct Tests {
    static func main() throws {
        func viewport(_ w:Int, _ h:Int, _ content:CGRect) throws -> Viewport {
            var gray = [UInt8](repeating:20,count:w*h)
            for y in Int(content.minY)..<Int(content.maxY) {
                for x in Int(content.minX)..<Int(content.maxX) {
                    gray[y*w+x] = UInt8(60 + (x+y)%150)
                }
            }
            let view = try Viewport(width:w,height:h,gray:gray)
            precondition(view.area == content)
            return view
        }
        let base = try viewport(2426,1410,CGRect(x:0,y:64,width:2426,height:1346))
        precondition(base.pixel(origin) == origin)
        let small = try viewport(1093,745,CGRect(x:0,y:81,width:1093,height:615))
        let retina = try viewport(2186,1490,CGRect(x:0,y:162,width:2186,height:1230))
        let frame = CGRect(x:-1200,y:30,width:1093,height:745)
        for p in [origin,point(1708,503),point(2230,1048),point(20,100),point(2390,1398)] {
            precondition(small.screen(p,in:frame) == retina.screen(p,in:frame))
            precondition(frame.contains(small.screen(p,in:frame)))
        }
        let circle = small.pixel(point(1708,503))
        precondition(abs(circle.x-766)<7 && abs(circle.y-281)<2)
        let wide = try viewport(1440,740,CGRect(x:90,y:32,width:1260,height:708))
        precondition(wide.pixel(point(1213,737)) == point(720,386))
        do {
            _ = try Viewport(width:800,height:600,gray:Array(repeating:20,count:480000))
            fatalError("blank capture accepted")
        } catch is Problem {}
        print("기준 좌표, 창 여백, 1x/2x 배율 및 빈 화면 거부 검증 통과")
        let shape:[String:Any]=["type":"square","x":0.5,"y":0.5,"width":1,"height":1,"rotation":0,"opacity":1,"color":"#586a8b"]
        let text:[String:Any]=["text":"〃","size":20,"bold":false,"after":1,"x":0.3,"y":0.4,"rotation":331,"color":"#000000","opacity":0.57]
        typealias Fields = [String:Any]
        func changed(_ original:Fields, _ patch:Fields) -> Fields {
            original.merging(patch) { _, new in new }
        }
        func make(_ layers:[Fields], _ texts:[Fields] = [], _ overrides:Fields = [:]) throws -> [Job] {
            let json:Fields = ["application":"epic-seven-profile-card-studio", "version":1,
                               "layers":layers, "texts":texts]
            return try plan(JSONSerialization.data(withJSONObject:changed(json, overrides)))
        }
        func reject(_ layers:[Fields], _ texts:[Fields] = [], _ overrides:Fields = [:]) throws {
            do {
                _ = try make(layers, texts, overrides)
                fatalError("invalid card accepted: \(layers.first ?? [:]) \(texts.first ?? [:]) \(overrides)")
            } catch is Problem {}
        }

        let kinds = ["circle","square","roundedSquare","triangle","star","heart","cross","balloon","halfCircle","moonCurve","moonEdge","pill","glow"]
        let supported = try make(kinds.map { changed(shape, ["type":$0]) })
        precondition(supported.map { $0.name } == kinds)
        guard case .drag(let start, let end) = supported[0].actions.last else {
            fatalError("missing placement")
        }
        precondition(start == origin && end == point(830,800))
        let normal = InputTiming.standard, stable = InputTiming.stable
        precondition(normal.delay(.click(origin)) == 280 && stable.delay(.click(origin)) == 730)
        precondition(normal.delay(.drag(origin,origin)) == 457 && stable.delay(.drag(origin,origin)) == 1162)
        precondition(normal.delay(.click(confirmText)) == 730 && normal.delay(.paste("가")) == 970)
        let first = changed(text, ["after":0, "text":"가"])
        var last = changed(text, ["text":"끝"])
        last.removeValue(forKey:"after")
        let jobs = try make([shape,shape], [first,text,changed(text, ["text":"나"]),last])
        precondition(jobs.map { $0.name } == ["text","square","text","text","square","text"])
        let pasted = jobs.flatMap { $0.actions }.compactMap { action -> String? in
            if case .paste(let value) = action { return value }
            return nil
        }
        precondition(pasted == ["가","〃","나","끝"])
        let mixed = try make([changed(shape,["type":"moonCurve","height":1.685,"rotation":101])],
                             [changed(text,["text":"★　　　★","size":56,"bold":true])])
        precondition(mixed[1].actions.contains { if case .click(let p)=$0 {return p == boldControl};return false })
        precondition(mixed[1].actions.contains { if case .paste(let s)=$0 {return s == "★　　　★"};return false })
        precondition(validText("〃　            〃") && !validText("한"+String(repeating:"a",count:14)))
        let limit = try make(Array(repeating:shape,count:110), Array(repeating:text,count:20))
        precondition(limit.count == 130)
        _ = try make([changed(shape, ["x":0,"y":1,"opacity":0.01,"color":"#586A8B"])])
        try reject([])
        try reject([shape], [], ["version":2])
        try reject([shape], [], ["application":"other"])
        try reject(Array(repeating:shape,count:130), [text])
        try reject([shape], Array(repeating:text,count:21))
        let invalidShapes:[Fields] = [["width":10],["width":0],["height":-1],["color":"#111111"],
                                      ["type":"unknown"],["x":-0.01],["y":1.01],["opacity":0],["opacity":1.01]]
        for patch in invalidShapes { try reject([changed(shape, patch)]) }
        let invalidTexts:[Fields] = [["size":19],["size":141],["text":String(repeating:"a",count:16)],["text":" "],
                                     ["text":"😀"],["text":"\u{1}"],["after":-1],["after":2]]
        for patch in invalidTexts { try reject([shape], [changed(text, patch)]) }
        print("도형, 배치 좌표, 텍스트 순서, 수량 경계 및 잘못된 카드 22종 검증 통과")
        if CommandLine.arguments.count==3 {
            let planned=try plan(Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
            let expected=try String(contentsOfFile:CommandLine.arguments[2],encoding:.utf8).split(separator:"\n").dropFirst()
            precondition(planned.count==expected.count)
            for (job,line) in zip(planned,expected) {
                let raw=String(line[line.firstIndex(of:"[")!...line.lastIndex(of:"]")!]).replacingOccurrences(of:"&quot;",with:"\"")
                let fields=try JSONSerialization.jsonObject(with:Data(raw.utf8)) as! [Any]
                let pos=point(fields[1] as! Double, fields[2] as! Double)
                if case .drag(let from,let to)=job.actions.last, from==origin {precondition(to==pos)}
                else {precondition(pos==origin)}
                if let kind=fields[0] as? Int {precondition(shapes[kind]==job.name)}
                else {precondition(job.actions.contains{if case .paste(let s)=$0 {return s==fields[0] as? String};return false})}
            }
            print(planned.count,"개 종류·문자 및 중심 위치 일치")
        }
    }
}
