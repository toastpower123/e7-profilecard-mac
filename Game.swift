import AppKit
struct Game {
    let id: CGWindowID
    let frame: CGRect
    static func current() throws -> Game {
        guard let app=NSWorkspace.shared.frontmostApplication,app.bundleIdentifier=="com.stove.epic7.ios",
              let windows=CGWindowListCopyWindowInfo(.optionOnScreenOnly,0) as? [[String:Any]] else {throw Problem("에픽세븐이 전면에 없습니다.")}
        for item in windows where item["kCGWindowOwnerPID"] as? Int32 == app.processIdentifier {
            if let number=item["kCGWindowNumber"] as? CGWindowID,let bounds=item["kCGWindowBounds"] as? NSDictionary,
               let rect=CGRect(dictionaryRepresentation:bounds),rect.width==1213,rect.height==705 {
                return Game(id:number,frame:rect)
            }
        }
        throw Problem("게임 창은 1213×705 포인트여야 합니다.")
    }
    func verify() throws {
        let g=try Game.current()
        guard g.id==id,g.frame==frame,!CGEventSource.keyState(.combinedSessionState,key:53) else {throw Problem("창 변경 또는 Esc 중단")}
    }
    func screen(_ mode:String) throws ->Bool {
        try verify()
        guard let img=CGWindowListCreateImage(.null,.optionIncludingWindow,id,[.boundsIgnoreFraming,.bestResolution]),
              img.width==2426,img.height==1410 else {throw Problem("게임 화면 캡처 오류")}
        var pixels=[UInt8](repeating:0,count:2426*1410)
        try pixels.withUnsafeMutableBytes { b in
            guard let ctx=CGContext(data:b.baseAddress,width:2426,height:1410,bitsPerComponent:8,bytesPerRow:2426,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else {throw Problem("화면 분석 오류")}
            ctx.draw(img,in:CGRect(x:0,y:0,width:2426,height:1410))
        }
        func p(_ x:Int,_ y:Int)->UInt8 {pixels[y*2426+x]}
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
        for _ in 0..<4 {
            if try screen(mode) {return}
            usleep(300000)
        }
        throw Problem("예상 화면이 아닙니다 (\(mode)).")
    }
    func mouse(_ a:CGPoint,_ b:CGPoint?) throws {
        func post(_ kind:CGEventType,_ p:CGPoint) {
            let q=CGPoint(x:frame.minX+p.x/2,y:frame.minY+p.y/2)
            CGEvent(mouseEventSource:nil,mouseType:kind,mouseCursorPosition:q,mouseButton:.left)?.post(tap:.cghidEventTap)
        }
        try verify()
        post(.mouseMoved,a)
        usleep(90000)
        try verify()
        var last=a
        post(.leftMouseDown,a)
        defer {post(.leftMouseUp,last)}
        usleep(120000)
        if let end=b {
            for i in 1...24 {
                try verify()
                let t=CGFloat(i)/24
                last=CGPoint(x:a.x+t*(end.x-a.x),y:a.y+t*(end.y-a.y))
                post(.leftMouseDragged,last)
                usleep(18000)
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
        usleep(450000)
    }
    func execute(_ action:Action) throws {
        switch action {
        case .click(let p): try mouse(p,nil)
        case .drag(let a,let b): try mouse(a,b)
        case .paste(let s): try paste(s)
        case .check(let state):
            if state=="text",try screen("dialog") {
                try mouse(point(1395,1040),nil)
                usleep(550000)
            }
            try expect(state)
            return
        }
        usleep(520000)
    }
}

