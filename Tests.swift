import Foundation
import CoreGraphics
@main struct Tests {
    static func main() throws {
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

        let kinds = ["circle","square","triangle","balloon","halfCircle","moonCurve","glow"]
        let supported = try make(kinds.map { changed(shape, ["type":$0]) })
        precondition(supported.map { $0.name } == kinds)
        guard case .drag(let start, let end) = supported[0].actions.last else {
            fatalError("missing placement")
        }
        precondition(start == origin && end == point(830,800))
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
        let limit = try make(Array(repeating:shape,count:110), Array(repeating:text,count:20))
        precondition(limit.count == 130)
        _ = try make([changed(shape, ["x":0,"y":1,"opacity":0.01,"color":"#586A8B"])])
        try reject([])
        try reject([shape], [], ["version":2])
        try reject([shape], [], ["application":"other"])
        try reject(Array(repeating:shape,count:130), [text])
        try reject([shape], Array(repeating:text,count:21))
        let invalidShapes:[Fields] = [["width":10],["width":0],["height":-1],["color":"#111111"],
                                      ["type":"star"],["x":-0.01],["y":1.01],["opacity":0],["opacity":1.01]]
        for patch in invalidShapes { try reject([changed(shape, patch)]) }
        let invalidTexts:[Fields] = [["size":21],["bold":true],["text":"ab"],["text":" "],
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
