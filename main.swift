import AppKit
import CryptoKit

func run() throws {
    let args=CommandLine.arguments
    guard args.count>=3,["--check","--run","--resume"].contains(args[1]) else {throw Problem("studio --check|--run|--resume card.json")}
    let data=try Data(contentsOf:URL(fileURLWithPath:args[2]))
    let jobs=try plan(data)
    let count=jobs.filter{$0.name=="text"}.count
    print("도형 \(jobs.count-count)개 + 텍스트 \(count)개, 총 \(jobs.count)개, 동작 및 검사 \(jobs.flatMap{$0.actions}.count)개")
    if args[1]=="--check" {return}
    let hash=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
    let file=URL(fileURLWithPath:args[0]).deletingLastPathComponent().appendingPathComponent(hash+".progress")
    let resume=args[1]=="--resume"
    var start=0
    if resume {
        guard let s=try? String(contentsOf:file,encoding:.utf8),let n=Int(s),jobs.indices.contains(n) else {throw Problem("재개할 기록이 없거나 이미 완료됐습니다.")}
        start=n
        print("중간에 추가된 미완성 항목을 제거하고 정확히 \(start)개만 남긴 뒤 도형 목록을 여세요.")
    } else {print("빈 카드에서 도형 목록을 여세요. 기존 카드는 자동으로 삭제하지 않습니다.")}
    guard CGPreflightPostEventAccess() || CGRequestPostEventAccess(),
          CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {throw Problem("터미널의 손쉬운 사용과 화면 기록 권한을 확인하세요.")}
    print("실행하려면 y 입력 후 7초 안에 게임 창을 선택하세요. 다른 앱으로 전환하면 중단합니다.")
    guard readLine()=="y" else {return}
    sleep(7)
    let game=try Game.current()
    try game.expect(start==0 ? "empty":"menu")
    try String(start).write(to:file,atomically:true,encoding:.utf8)
    for k in start..<jobs.count {
        print("\(k+1)/\(jobs.count) \(jobs[k].name)")
        for action in jobs[k].actions {try game.execute(action)}
        try game.verify()
        try String(k+1).write(to:file,atomically:true,encoding:.utf8)
    }
    print("전체 입력 전송 완료. 게임 저장은 직접 진행하세요.")
}
setbuf(stdout,nil)
do {try run()} catch {print("중단 —",error);exit(1)}
