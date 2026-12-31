import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

func icon(_ dir: String) throws {
    let folder=URL(fileURLWithPath:dir)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    for size in [16,32,128,256,512] {
        for scale in [1,2] {
            let n=size*scale
            let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            let ctx=NSGraphicsContext(bitmapImageRep:rep)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current=ctx
            let g=ctx.cgContext
            g.scaleBy(x:CGFloat(n)/100,y:CGFloat(n)/100)
            let base=NSBezierPath(roundedRect:CGRect(x:6,y:6,width:88,height:88),xRadius:20,yRadius:20)
            NSGradient(starting:NSColor(red:0.17,green:0.13,blue:0.32,alpha:1),ending:NSColor(red:0.46,green:0.25,blue:0.8,alpha:1))!.draw(in:base,angle:65)
            g.translateBy(x:50,y:50)
            for i in [1,0] {
                g.saveGState()
                g.rotate(by:i==1 ? -0.24:0.14)
                (i==1 ? NSColor.systemPink:NSColor.white).setFill()
                NSBezierPath(roundedRect:CGRect(x:i==1 ? -16:-26,y:-28,width:43,height:56),xRadius:6,yRadius:6).fill()
                if i==0 {
                    NSColor.systemPurple.setFill()
                    let star=NSBezierPath()
                    star.move(to:CGPoint(x:-5,y:18))
                    for p in [point(0,5),point(12,0),point(0,-5),point(-5,-18),point(-10,-5),point(-22,0),point(-10,5)] {star.line(to:p)}
                    star.close();star.fill()
                }
                g.restoreGState()
            }
            NSGraphicsContext.restoreGraphicsState()
            try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent("icon_\(size)x\(size)"+(scale==2 ? "@2x":"")+".png"))
        }
    }
}
func render(_ card:Card) throws -> NSImage {
    let canvas=NSImage(size:NSSize(width:756,height:1116))
    var images=[String:NSImage]()
    for layer in card.layers {
        guard let key=layer.type,let url=Bundle.main.url(forResource:key,withExtension:"png") else {throw Problem("도형 파일 누락")}
        if images[key]==nil {images[key]=NSImage(contentsOf:url)}
        guard images[key] != nil else {throw Problem("도형 읽기 실패")}
    }
    canvas.lockFocus()
    defer {canvas.unlockFocus()}
    let g=NSGraphicsContext.current!.cgContext
    NSColor(white:0.92,alpha:1).setFill()
    g.fill(CGRect(origin:.zero,size:canvas.size))
    func draw(_ l:Layer) {
        g.saveGState()
        defer {g.restoreGState()}
        g.translateBy(x:l.x*756,y:(1-l.y)*1116)
        g.rotate(by: -l.rotation * .pi/180)
        let rgb=Int(l.color.dropFirst(),radix:16)!
        let tint=NSColor(srgbRed:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,alpha:l.opacity)
        if let kind=l.type,let mask=images[kind]?.cgImage(forProposedRect:nil,context:nil,hints:nil),let width=l.width,let height=l.height {
            let rect=CGRect(x:-378*width,y:-558*height,width:756*width,height:1116*height)
            g.clip(to:rect,mask:mask)
            tint.setFill();g.fill(rect)
        } else if let text=l.text {
            let layout = textLayout(text, size:Double(l.size ?? 20)*2, bold:l.bold == true)
            var x = -layout.reduce(0) { $0 + $1.width }/2
            for part in layout {
                if let glyph = part.glyph {
                    let run = NSMutableAttributedString(attributedString:glyph)
                    run.addAttribute(.foregroundColor,value:tint,range:NSRange(location:0,length:run.length))
                    run.draw(at:CGPoint(x:x,y: -run.size().height/2))
                }
                x += part.width
            }
        }
    }
    for i in 0...card.layers.count {
        for t in card.texts ?? [] where (t.after ?? card.layers.count)==i {draw(t)}
        if i<card.layers.count {draw(card.layers[i])}
    }
    return canvas
}

final class Session:ObservableObject {
    @Published var image:NSImage?
    @Published var title="카드를 선택하세요"
    @Published var note="Studio v1 JSON 파일을 이 창에 놓으세요."
    @Published var stats=[Int]()
    @Published var done=0
    @Published var running=false
    @Published var pause=false
    @Published var access=false
    @Published var capture=false
    @Published var game=false
    var jobs=[Job]()
    var key=""
    var monitor:Any?
    var ready:Bool { game && access && capture && !jobs.isEmpty }
    func refresh() {
        guard !running else {return}
        access=CGPreflightPostEventAccess()
        capture=CGPreflightScreenCaptureAccess()
        game = !NSRunningApplication.runningApplications(withBundleIdentifier:"com.stove.epic7.ios").isEmpty
    }
    func choose() {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.json]
        if panel.runModal() == .OK,let url=panel.url {load(url)}
    }
    func load(_ url:URL) {
        guard !running,url.isFileURL else {return}
        image=nil;stats=[];jobs=[];done=0;title=url.lastPathComponent
        do {
            guard url.pathExtension.lowercased()=="json",let length=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,length<4_000_000 else {throw Problem("4MB 미만의 JSON 파일을 선택하세요.")}
            let data=try Data(contentsOf:url)
            let card=try validatedCard(data)
            image=try render(card)
            stats=[card.layers.count,card.texts?.count ?? 0,Set((card.layers+(card.texts ?? [])).map{$0.color.lowercased()}).count]
            jobs=try plan(card)
            key="progress."+SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
            done=min(jobs.count,UserDefaults.standard.integer(forKey:key))
            note=done>0 && done<jobs.count ? "기록된 \(done)개만 남기고 도형 목록을 연 뒤 이어서 배치하세요." : "게임에서 빈 카드의 도형 목록을 열어 주세요."
        } catch {note=(error as? Problem)?.description ?? "지원하는 카드 JSON을 읽을 수 없습니다."}
        refresh()
    }
    func requestPause() {
        guard running else {return}
        pause=true
        note="현재 항목이 끝나면 멈춥니다."
    }
    func start(_ from:Int) {
        refresh()
        guard ready,!running, jobs.indices.contains(from) else {return}
        let list=jobs, storage=key
        let timing: InputTiming = UserDefaults.standard.bool(forKey:"stableInput") ? .stable : .standard
        running=true; pause=false
        monitor=NSEvent.addGlobalMonitorForEvents(matching:.keyDown){ [weak self] e in
            if e.keyCode==35 && e.modifierFlags.contains([.control,.option]) {self?.requestPause()}
        }
        let target=NSRunningApplication.runningApplications(withBundleIdentifier:"com.stove.epic7.ios").first
        target?.activate(options:[])
        DispatchQueue.global(qos:.userInitiated).async {
            var message="입력 전송 완료. 게임에서 결과를 확인하고 직접 저장하세요."
            var partial=false
            do {
                for sec in (1...5).reversed() {
                    DispatchQueue.main.sync {
                        if !self.pause {self.note="\(sec)초 후 시작합니다. 게임 창을 전면에 두세요."}
                    }
                    sleep(1)
                    if DispatchQueue.main.sync(execute:{self.pause}) {throw Problem("시작을 취소했습니다.")}
                }
                let game=try Game.current(timing:timing)
                try game.expect(from==0 ? "empty":"menu")
                DispatchQueue.main.sync {self.done=from;UserDefaults.standard.set(from,forKey:storage)}
                for j in from..<list.count {
                    if DispatchQueue.main.sync(execute:{self.pause}) {
                        message="일시정지했습니다. 게임에서 도형 목록을 열고 이어서 배치하세요."
                        break
                    }
                    DispatchQueue.main.sync {self.note="\(j+1)번째 항목 배치 중   ·   ⌃⌥P 일시정지   ·   Esc 길게 중단"}
                    partial=true
                    for action in list[j].actions {try autoreleasepool {try game.execute(action)}}
                    try game.verify()
                    partial=false
                    DispatchQueue.main.sync {
                        self.done=j+1
                        UserDefaults.standard.set(j+1,forKey:storage)
                    }
                }
            } catch {
                message=String(describing:error)+(partial ? " 미완성 항목을 확인하세요." : "")
            }
            DispatchQueue.main.sync {
                if let m=self.monitor {NSEvent.removeMonitor(m);self.monitor=nil}
                self.note=message;self.running=false;self.pause=false;self.refresh()
                NSApp.activate(ignoringOtherApps:true)
            }
        }
    }
}
struct Home:View {
    @StateObject var model=Session()
    @State var hover=false
    @State var confirm=false
    @State var from=0
    let accent=Color(red:0.74,green:0.66,blue:1)
    func row(_ name:String,_ ok:Bool,_ action:(()->Void)?=nil)->some View {
        HStack {
            Image(systemName:ok ? "checkmark.circle.fill":"circle.dashed").foregroundStyle(ok ? Color.mint:.secondary)
            Text(name)
            Spacer()
            if !ok,let callback=action {Button("권한 설정",action:callback).buttonStyle(.link).foregroundStyle(accent)}
            else {Text(ok ? "확인됨":"실행 필요").foregroundStyle(.secondary)}
        }.frame(height:22)
    }
    var body:some View {
        HStack(spacing:30) {
            VStack(spacing:16) {
                ZStack {
                    RoundedRectangle(cornerRadius:16).fill(Color.white.opacity(0.045))
                    if let img=model.image {
                        Image(nsImage:img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:14))
                    } else {
                        VStack(spacing:15) {
                            Image(systemName:"rectangle.stack.badge.plus").font(.system(size:44,weight:.light)).foregroundStyle(accent)
                            Text("JSON 파일 놓기").font(.headline)
                            Text("카드 미리보기").foregroundStyle(.secondary)
                        }
                    }
                }.frame(width:294,height:434)
                .overlay(RoundedRectangle(cornerRadius:15).stroke(hover ? accent:.white.opacity(0.22),style:StrokeStyle(lineWidth:hover ? 2:1,dash:model.image==nil ? [6,5]:[])))
                Button {model.choose()} label:{Label("JSON 파일 선택",systemImage:"folder").frame(width:262,height:26)}
                    .controlSize(.large).keyboardShortcut("o").disabled(model.running)
            }
            VStack(alignment:.leading,spacing:16) {
                Text("E7CardStudio  ·  비공식 맥 버전").font(.system(size:12,weight:.bold,design:.rounded)).tracking(2).foregroundStyle(accent)
                Text(model.title).font(.system(size:26,weight:.bold)).lineLimit(1).truncationMode(.middle)
                HStack(spacing:0) {
                    ForEach(0..<3,id:\.self) { i in
                        VStack(alignment:.leading,spacing:6) {
                            Text(["도형","텍스트","사용 색상"][i]).font(.caption).foregroundStyle(.secondary)
                            Text(model.stats.isEmpty ? "—":String(model.stats[i])).font(.title2.bold()).monospacedDigit()
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }
                }.padding(16).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
                HStack {
                    Text("실행 환경").font(.headline)
                    Spacer()
                    Button {model.refresh()} label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.plain).help("상태 새로고침")
                }
                VStack(spacing:6) {
                    row("에픽세븐",model.game)
                    row("손쉬운 사용",model.access) {
                        _=CGRequestPostEventAccess()
                        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                    row("화면 기록",model.capture) {
                        _=CGRequestScreenCaptureAccess()
                        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                    }
                }
                Divider()
                HStack {
                    Text("배치 진행률").font(.headline)
                    Spacer()
                    Text("\(model.done) / \(model.jobs.count)").monospacedDigit().foregroundStyle(accent)
                }
                ProgressView(value:Double(model.done),total:Double(max(1,model.jobs.count))).tint(accent)
                Text(model.note).font(.callout).foregroundStyle(.secondary).frame(height:43,alignment:.topLeading).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
                HStack {
                    if model.running {
                        Button("일시정지 요청  ⌃⌥P"){model.requestPause()}.disabled(model.pause)
                    } else {
                        Button("자동 배치 시작"){from=0;confirm=true}.buttonStyle(.borderedProminent).tint(.indigo).disabled(!model.ready)
                        if model.done>0 && model.done<model.jobs.count {
                            Button("이어서 배치"){from=model.done;confirm=true}.disabled(!model.ready)
                        }
                    }
                }.controlSize(.large)
            }.frame(width:348,height:490)
        }.padding(28)
        .background(LinearGradient(colors:[Color(red:0.14,green:0.12,blue:0.21),Color(red:0.075,green:0.075,blue:0.106)],startPoint:.topLeading,endPoint:.bottomTrailing))
        .preferredColorScheme(.dark)
        .onAppear {model.refresh();NSApp.activate(ignoringOtherApps:true)}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in model.refresh()}
        .onOpenURL {model.load($0)}
        .dropDestination(for:URL.self){items,_ in
            guard let url=items.first,!model.running else {return false}
            model.load(url);return true
        } isTargeted:{hover=$0}
        .alert("게임에 배치할까요?",isPresented:$confirm){
            Button("취소",role:.cancel){}
            Button("시작"){model.start(from)}
        } message:{
            Text((from==0 ? "빈 카드":"완료된 항목 \(from)개만 남은 카드")+"에서 도형 목록을 열어 두세요. 5초 후 게임 영역을 감지해 배치합니다. 창 크기와 위치를 유지하세요. 게임 저장은 직접 해 주세요.")
        }
    }
}
@main struct Studio:App {
    @AppStorage("stableInput") private var stableInput = false
    init() {
        let args=CommandLine.arguments
        if args.count==3 && args[1]=="--icon" {try! icon(args[2]);exit(0)}
    }
    var body:some Scene {
        Window("E7CardStudio — 비공식 맥 버전",id:"studio"){Home()}.windowResizability(.contentSize)
        .commands {
            CommandMenu("배치") {
                Toggle("안정 모드 (기존 속도)", isOn:$stableInput)
            }
            CommandGroup(replacing: .help) {
                Link("맥 버전 문의 및 오류 신고", destination: URL(string:"https://github.com/toastpower123/e7-profilecard-mac/issues")!)
                Link("원본 프로젝트", destination: URL(string:"https://github.com/E7gear/e7-profilecard")!)
                Button("맥 버전 이용 조건 및 원본 라이선스 보기") {
                    if let file = Bundle.main.resourceURL?.appendingPathComponent("LICENSE") { NSWorkspace.shared.open([file], withApplicationAt: URL(fileURLWithPath:"/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration()) }
                }
            }
        }
    }
}
