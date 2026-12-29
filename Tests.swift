import Foundation
import CoreGraphics
@main struct Tests {
    static func main() throws {
        let shape:[String:Any]=["type":"square","x":0.5,"y":0.5,"width":1,"height":1,"rotation":0,"opacity":1,"color":"#586a8b"]
        let text:[String:Any]=["text":"〃","size":20,"bold":false,"after":1,"x":0.3,"y":0.4,"rotation":331,"color":"#000000","opacity":0.57]
        func make(_ layers:[[String:Any]],_ texts:[[String:Any]]) throws ->[Job] {
            let json:[String:Any]=["application":"epic-seven-profile-card-studio","version":1,"layers":layers,"texts":texts]
            return try plan(JSONSerialization.data(withJSONObject:json))
        }
        let jobs=try make([shape,shape],[text])
        precondition(jobs.map{$0.name}==["square","text","square"])
        for (layers,ts) in [([],[]),([shape], [text.merging(["size":21]){_,b in b}]),(Array(repeating:shape,count:130),[text]),([shape.merging(["width":10]){_,b in b}],[]),([shape.merging(["color":"#111111"]){_,b in b}],[])] {
            do {_ = try make(layers,ts);fatalError("invalid card accepted")} catch is Problem {}
        }
        print("순서 및 잘못된 입력 5종 검증 통과")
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
