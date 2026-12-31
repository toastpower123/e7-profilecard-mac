import AppKit
struct Game {
    let id: CGWindowID
    let frame: CGRect
    let viewport: Viewport
    let timing: InputTiming
    static func window() throws -> (id: CGWindowID, frame: CGRect) {
        guard let app=NSWorkspace.shared.frontmostApplication,app.bundleIdentifier=="com.stove.epic7.ios",
              let windows=CGWindowListCopyWindowInfo(.optionOnScreenOnly,0) as? [[String:Any]] else {throw Problem("에픽세븐이 전면에 없습니다.")}
        for item in windows where item["kCGWindowOwnerPID"] as? Int32 == app.processIdentifier {
            if let number=item["kCGWindowNumber"] as? CGWindowID,let bounds=item["kCGWindowBounds"] as? NSDictionary,
               let rect=CGRect(dictionaryRepresentation:bounds),rect.width>=480,rect.height>=270, (item["kCGWindowLayer"] as? Int)==0 {
                return (number,rect)
            }
        }
        throw Problem("게임 창을 찾지 못했습니다. 창을 더 크게 열어 주세요.")
    }
    func verify() throws {
        let g=try Game.window()
        guard g.id==id,g.frame==frame,!CGEventSource.keyState(.combinedSessionState,key:53) else {throw Problem("창 변경 또는 Esc 중단")}
    }
    static func capture(_ id: CGWindowID) throws -> (Int,Int,[UInt8]) {
        guard let img=CGWindowListCreateImage(.null,.optionIncludingWindow,id,[.boundsIgnoreFraming,.bestResolution]) else {throw Problem("게임 화면 캡처 오류")}
        let w=img.width, h=img.height
        var pixels=[UInt8](repeating:0,count:w*h)
        try pixels.withUnsafeMutableBytes { b in
            guard let ctx=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else {throw Problem("화면 분석 오류")}
            ctx.draw(img,in:CGRect(x:0,y:0,width:w,height:h))
        }
        return (w,h,pixels)
    }
    static func current(timing:InputTiming = .standard) throws -> Game {
        let (id,frame)=try window()
        let (w,h,pixels)=try capture(id)
        return Game(id:id, frame:frame, viewport:try Viewport(width:w,height:h,gray:pixels), timing:timing)
    }
    func screen(_ mode:String) throws ->Bool {
        try verify()
        let (w,h,pixels)=try Game.capture(id)
        guard viewport.pixels == CGSize(width:w,height:h) else {throw Problem("화면 배율이 변경됐습니다.")}
        func p(_ x:Int,_ y:Int)->UInt8 {
            let q=viewport.pixel(CGPoint(x:x,y:y))
            return pixels[Int(q.y.rounded())*w+Int(q.x.rounded())]
        }
        let palette=p(1665,620)<60 && p(1665,726)>210 && p(2113,620)>150
        let text=palette && p(2113,940)<145 && p(2017,950)>205
        switch mode {
        case "menu","empty":
            guard p(1708,503)>205,p(1903,503)>205,p(1708,1063)>180,p(1810,503)<130 else {return false}
            if mode=="empty" {
                for y in stride(from:310,to:1300,by:10) {
                    for x in stride(from:500,to:1160,by:10) where !(205...246).contains(p(x,y)) {return false}
                }
            }
            return true
        case "shape": return palette && p(2230,1048)>200 && p(2113,940)>145
        case "textTab","text": return text && p(2230,1048)>200 && p(1700,480)>190
        case "dialog": return p(945,690)>210 && p(1490,680)>210 && p(1210,890)<160
        default: throw Problem("상태 검사 오류")
        }
    }
    func expect(_ mode:String) throws {
        // Allow slow transitions the original initial delay plus retry window.
        let attempts = timing == .stable ? 4 : 6
        for attempt in 0..<attempts {
            if try screen(mode) {return}
            if attempt+1 < attempts { usleep(300000) }
        }
        throw Problem("예상 화면이 아닙니다 (\(mode)).")
    }
    func mouse(_ a:CGPoint,_ b:CGPoint?) throws {
        func post(_ kind:CGEventType,_ p:CGPoint) {
            let q=viewport.screen(p,in:frame)
            CGEvent(mouseEventSource:nil,mouseType:kind,mouseCursorPosition:q,mouseButton:.left)?.post(tap:.cghidEventTap)
        }
        let t = b == nil ? timing.clickTiming(a) : timing
        try verify()
        post(.mouseMoved,a)
        usleep(t.move*1000)
        try verify()
        var last=a
        post(.leftMouseDown,a)
        defer {post(.leftMouseUp,last)}
        usleep((b == nil ? t.clickHold : t.dragHold)*1000)
        if let end=b {
            for i in 1...t.steps {
                try verify()
                let fraction=CGFloat(i)/CGFloat(t.steps)
                last=CGPoint(x:a.x+fraction*(end.x-a.x),y:a.y+fraction*(end.y-a.y))
                post(.leftMouseDragged,last)
                usleep(t.stepDelay*1000)
            }
        }
    }
    func paste(_ value:String) throws {
        try verify()
        let board=NSPasteboard.general
        let old=(board.pasteboardItems ?? []).map { item -> NSPasteboardItem in
            let copy=NSPasteboardItem()
            for type in item.types {if let data=item.data(forType:type){copy.setData(data,forType:type)}}
            return copy
        }
        board.clearContents()
        guard board.setString(value,forType:.string) else {throw Problem("텍스트 복사 실패")}
        let version=board.changeCount
        defer {
            if version==board.changeCount {board.clearContents();board.writeObjects(old)}
        }
        try verify()
        for down in [true,false] {
            let e=CGEvent(keyboardEventSource:nil,virtualKey:9,keyDown:down)
            e?.flags = .maskCommand
            e?.post(tap:.cghidEventTap)
        }
        usleep(InputTiming.pasteHold*1000)
    }
    func execute(_ action:Action) throws {
        switch action {
        case .click(let p):
            try mouse(p,nil)
            usleep(timing.clickTiming(p).clickWait*1000)
        case .drag(let a,let b):
            try mouse(a,b)
            usleep(timing.dragWait*1000)
        case .paste(let s):
            try paste(s)
            usleep(InputTiming.pasteWait*1000)
        case .check(let state):
            if state=="text",try screen("dialog") {
                try mouse(confirmText,nil)
                usleep(550000)
            }
            try expect(state)
        }
    }
}

