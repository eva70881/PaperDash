import AppKit

func resolvedIcon(_ code: Int?) -> (image:NSImage, ext:String)? {
    guard let name = artwork(code) else { return nil }
    for ext in ["png","bmp"] {
        if let url = Bundle.main.url(forResource:name,withExtension:ext),
           let image = NSImage(contentsOf:url), image.isValid, image.size.width > 0, image.size.height > 0 {
            image.isTemplate = false
            return (image,ext)
        }
    }
    let symbols: [String:String] = [
        "clear":"sun.max.fill", "mostly_clear":"cloud.sun.fill", "partly_cloudy":"cloud.sun.fill",
        "cloudy":"cloud.fill", "fog":"cloud.fog.fill", "rime_fog":"cloud.fog.fill",
        "drizzle":"cloud.drizzle.fill", "light_rain":"cloud.rain.fill", "rain":"cloud.rain.fill",
        "heavy_rain":"cloud.heavyrain.fill", "rain_showers":"cloud.sun.rain.fill", "snow":"cloud.snow.fill"
    ]
    let fallback = symbols[name] ?? "cloud.fill"
    guard let symbol = NSImage(systemSymbolName:fallback, accessibilityDescription:name)
         ?? NSImage(systemSymbolName:"cloud.fill", accessibilityDescription:name)
    else { return nil }
    let palette = NSImage.SymbolConfiguration(paletteColors:[.systemBlue,.systemOrange,.systemTeal])
    return (symbol.withSymbolConfiguration(palette) ?? symbol, "system")
}

final class Dashboard: NSView {
    override var isFlipped: Bool { true }
    var face = ClockFace(midnight)
    var weather: Weather?
    var picture: NSImage?
    var status = ""
    let ink = NSColor(srgbRed: 0.07, green: 0.12, blue: 0.19, alpha: 1)
    let warm = NSColor(srgbRed: 0.69, green: 0.24, blue: 0.04, alpha: 1)
    let muted = NSColor(srgbRed: 0.27, green: 0.34, blue: 0.42, alpha: 1)
    let blue = NSColor(srgbRed: 0.02, green: 0.35, blue: 0.65, alpha: 1)

    func update(_ time: Date, _ value: Weather?, _ message: String, missing: Bool = false) {
        face = ClockFace(time)
        weather = value
        picture = missing ? nil : resolvedIcon(value?.weather_code)?.image
        status = message
        needsDisplay = true
        updateAccess()
    }

    var scale: CGFloat { min(bounds.width / 800, bounds.height / 480) }
    var origin: CGPoint { CGPoint(x: (bounds.width-800*scale)/2, y: (bounds.height-480*scale)/2) }

    override func layout() {
        super.layout()
        updateAccess()
    }

    func updateAccess() {
        guard window != nil else { return }
        let description = picture == nil ? "Weather unavailable" :
            (artwork(weather?.weather_code) ?? "").replacingOccurrences(of: "_", with: " ")
        var lines = ["Taipei, \(face.date), \(face.weekday)"]
        for (i, city) in ["Taipei","AUS","HOP"].enumerated() {
            lines.append("\(city), \(face.times[i])" + (face.offsets[i].isEmpty ? "" : ", previous day"))
        }
        lines += [weather.map { "Temperature \($0.temperature), relative humidity \($0.humidity)" } ?? "No readings", description]
        if !status.isEmpty { lines.append(status) }
        let boxes = [[36,30,328,45],[36,88,328,155],[36,250,328,47],[36,300,328,47],
                     [36,382,328,62],[454,94,292,292],[36,445,328,32]]
        let children = zip(lines, boxes).map { label,b in
            let rect = NSRect(x: origin.x + CGFloat(b[0])*scale, y: origin.y + CGFloat(b[1])*scale,
                              width: CGFloat(b[2])*scale, height: CGFloat(b[3])*scale)
            let item = NSAccessibilityElement()
            item.setAccessibilityRole(.staticText)
            item.setAccessibilityLabel(label)
            item.setAccessibilityParent(self)
            item.setAccessibilityFrameInParentSpace(rect)
            return item
        }
        setAccessibilityChildren(children)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext, scale > 0 else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.scaleBy(x: scale, y: scale)
        func text(_ value: String, _ x: CGFloat, _ center: CGFloat, _ size: CGFloat,
                  _ weight: NSFont.Weight, _ color: NSColor, right: Bool = false, digits: Bool = false, centered: Bool = false) {
            let font = digits ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) :
                NSFont.systemFont(ofSize: size, weight: weight)
            let string = NSAttributedString(string: value, attributes: [.font: font, .foregroundColor: color])
            let box = string.size()
            string.draw(at: CGPoint(x: centered ? x-box.width/2 : (right ? x-box.width : x), y: center-box.height/2))
        }
        NSColor(white: 0.70, alpha: 1).setFill()
        NSRect(x:399,y:0,width:1,height:480).fill()
        text(face.date,38,51,24,.semibold,ink,digits:true)
        text(face.weekday,362,51,21,.medium,muted,right:true)
        text("TPE",38,108,23,.bold,blue)
        text(face.times[0],33,179,110,.semibold,ink,digits:true)
        for i in 1...2 {
            let y = CGFloat(221 + 50*i)
            text(i == 1 ? "AUS" : "HOP",38,y,21,.semibold,muted)
            text(face.times[i],270,y,37,.medium,ink,right:true,digits:true)
            text(face.offsets[i],362,y,20,.medium,muted,right:true)
        }
        NSColor(white:0.84,alpha:1).setFill()
        NSRect(x:38,y:368,width:324,height:1).fill()
        text(weather?.temperature ?? "—°C",38,414,34,.semibold,warm,digits:true)
        text("RH",221,416,18,.semibold,muted)
        text(weather?.humidity ?? "—%",362,414,32,.semibold,blue,right:true,digits:true)
        text(status,38,457,15,.medium,muted)
        if let picture {
            let factor = 290/max(picture.size.width,picture.size.height)
            let w = picture.size.width*factor, h = picture.size.height*factor
            picture.draw(in: NSRect(x:600-w/2,y:240-h/2,width:w,height:h), from:.zero,
                         operation:.sourceOver, fraction:1, respectFlipped:true, hints:[.interpolation:NSImageInterpolation.high])
        } else {
            text("Weather unavailable",600,240,22,.medium,muted,centered:true)
        }
    }
}

let args = CommandLine.arguments
let fixture = args.contains("--fixture") || args.contains("--preview")
let boardSize = NSRect(x:0,y:0,width:800,height:480)

func configureFixture(_ view: Dashboard) {
    view.update(midnight, args.contains("--offline") ? nil : sample,
                args.contains("--stale") ? "Fixture · Stale" : "Fixture", missing: args.contains("--missing"))
}

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
    lazy var workspace = Workspace(frame:boardSize)
    var board: Dashboard { workspace.board }
    var window: NSWindow!
    var lastSuccess: Date?
    var lastAttempt: Date?
    var previousMinute: Int?
    var loading = false
    lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config)
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu()
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = appMenu
        appMenu.addItem(withTitle:"Quit PaperDash Color", action:#selector(NSApplication.terminate(_:)), keyEquivalent:"q")
        let file = NSMenu(title:"File")
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = file
        file.addItem(withTitle:"Close", action:#selector(NSWindow.performClose(_:)), keyEquivalent:"w")
        let viewMenu = NSMenu(title:"View")
        menu.addItem(withTitle:"View",action:nil,keyEquivalent:"").submenu = viewMenu
        let toggle = viewMenu.addItem(withTitle:"Enter Full Screen",action:#selector(NSWindow.toggleFullScreen(_:)),keyEquivalent:"f")
        toggle.keyEquivalentModifierMask = [.control,.command]
        NSApp.mainMenu = menu
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation,$0.frame,false) } ?? NSScreen.main!
        let area = screen.visibleFrame
        window = NSWindow(contentRect:boardSize, styleMask:[.titled,.closable,.miniaturizable,.resizable],
                          backing:.buffered, defer:false)
        window.title = "PaperDash Color"
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.contentView = workspace
        window.isRestorable = false
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width:min(740,area.width),height:min(360,area.height))
        window.setFrame(startupFrame(area),display:false)
        workspace.resetWindowedLayout()
        board.setAccessibilityElement(true)
        board.setAccessibilityRole(.group)
        board.setAccessibilityLabel("PaperDash Color")
        if fixture {
            configureFixture(board)
            workspace.console.display(.ready(Snapshot(syntheticBoard)!),fixture:true)
        }
        else {
            workspace.console.refresh()
            RunLoop.main.add(Timer(timeInterval:5,target:workspace.console,selector:#selector(Console.refresh),userInfo:nil,repeats:true),forMode:.common)
            tick()
            RunLoop.main.add(Timer(timeInterval:1,target:self,selector:#selector(tick),userInfo:nil,repeats:true),forMode:.common)
        }
        window.makeKeyAndOrderFront(nil)
        if !args.contains("--windowed") {
            // Let AppKit place the normal window on the chosen screen first.
            DispatchQueue.main.async {
                guard self.window.isVisible, !self.window.styleMask.contains(.fullScreen) else { return }
                self.window.toggleFullScreen(nil)
            }
        }
    }

    func windowWillEnterFullScreen(_ notification: Notification) {
        workspace.setFullScreenLayout(true)
    }
    func windowDidEnterFullScreen(_ notification: Notification) {
        workspace.setFullScreenLayout(true)
    }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) {
        workspace.setFullScreenLayout(false)
    }
    func windowDidExitFullScreen(_ notification: Notification) {
        workspace.setFullScreenLayout(false)
    }
    func windowDidFailToExitFullScreen(_ window: NSWindow) {
        workspace.setFullScreenLayout(true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    @objc func tick() {
        let now = Date()
        let minute = Int(now.timeIntervalSince1970/60)
        if previousMinute != minute {
            previousMinute = minute
            board.face = ClockFace(now)
            board.needsDisplay = true
            board.updateAccess()
        }
        if let success = lastSuccess, now.timeIntervalSince(success) >= 300, board.status.isEmpty {
            board.update(now,board.weather,"Stale")
        }
        guard !loading, lastAttempt.map({ now.timeIntervalSince($0) >= 300 || now < $0 }) ?? true else { return }
        loading = true
        lastAttempt = now
        let url = URL(string:"https://api.open-meteo.com/v1/forecast?latitude=25.0330&longitude=121.5654&current=temperature_2m,relative_humidity_2m,weather_code&temperature_unit=celsius")!
        session.dataTask(with:url) { data,response,error in
            let ok = error == nil && (response as? HTTPURLResponse)?.statusCode == 200
            let result = ok ? data.flatMap(Weather.decode) : nil
            DispatchQueue.main.async {
                self.loading = false
                if let value = result {
                    self.lastSuccess = Date()
                    self.board.update(Date(),value,"")
                } else {
                    self.board.update(Date(),self.board.weather,self.board.weather == nil ? "" : "Stale")
                }
            }
        }.resume()
    }
}

if args.contains("--check") {
    checkLogic()
    let area = NSRect(x:0,y:0,width:1920,height:960)
    precondition(startupFrame(area) == NSRect(x:301.5,y:0,width:1317,height:960))
    let small = NSRect(x:-1000,y:25,width:1000,height:750)
    precondition(startupFrame(small) == small)
    let snap = Snapshot(syntheticBoard.replacingOccurrences(of:"@unbound",with:"@unbound  id:REDACT"))!
    precondition(snap.lines.count == 18 && !snap.lines.joined().contains("REDACT"))
    precondition(Snapshot("invalid") == nil)
    checkPaneLayout()
    let summary = "  0 at work  |  0 quiet  |  01:02:03"
    precondition(Snapshot(summary+"\n  Nobody at their desk yet. Try: ./nook demo")?.lines == ["No sessions yet."])
    let rendered = styledRows(snap).string
    for state in ["RUNNING","STARTING","OFFLINE","STALE","EXIT 0","EXIT 1","G3","Mac mini","STALE FAIL"] {
        precondition(rendered.contains(state))
    }
    print("Frame, clamping and synthetic Nook checks passed")
    let names = Set((0...100).compactMap(artwork))
    precondition(names.count == 12)
    var sources: [String:Int] = [:]
    for name in names {
        guard let code = (0...100).first(where:{ artwork($0) == name }),
              let result = resolvedIcon(code) else { fatalError("Missing artwork") }
        sources[result.ext, default:0] += 1
    }
    precondition(sources.values.reduce(0,+) == 12)
    print("Weather artwork: \(sources["png",default:0]) PNG, \(sources["bmp",default:0]) BMP, \(sources["system",default:0]) system symbols")
} else if args.contains("--check-local") && !fixture {
    guard case .ready = Fetch.list() else { print("Snapshot unavailable"); exit(1) }
    print("Local snapshot parsed")
} else if let index = args.firstIndex(of:"--preview"), args.indices.contains(index+1) {
    // Static content preview. No NSApplication, window, or live snapshot.
    let full = !args.contains("--windowed") && !args.contains("--small")
    let width = full ? 1920 : (args.contains("--small") ? 740 : 1317)
    let height = full ? 1080 : (args.contains("--small") ? 332 : 932)
    let left = PaneLayout(width:CGFloat(width),divider:1,fullScreen:full).left
    let view = Dashboard(frame:NSRect(x:0,y:0,width:left,height:CGFloat(height)))
    configureFixture(view)
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,bitsPerSample:8,
                               samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let context = NSGraphicsContext(bitmapImageRep:rep)!
    let cg = context.cgContext
    cg.translateBy(x:0,y:CGFloat(height))
    cg.scaleBy(x:1,y:-1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext:cg,flipped:true)
    night.setFill()
    NSRect(x:0,y:0,width:CGFloat(width),height:CGFloat(height)).fill()
    view.draw(view.bounds)
    NSColor(white:0.7,alpha:1).setFill()
    NSRect(x:left,y:0,width:1,height:CGFloat(height)).fill()
    cg.translateBy(x:left+1,y:0)
    let w = CGFloat(width)-left-49
    let snapshot = Snapshot(syntheticBoard)!
    func label(_ value:String,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight) {
        NSAttributedString(string:value,attributes:[.font:NSFont.systemFont(ofSize:size,weight:weight),
                                                   .foregroundColor:color]).draw(at:NSPoint(x:24,y:y))
    }
    label("Agent Nook",18,23,.white,.semibold)
    label("Fixture   ·   "+snapshot.summary,53,13,mint,.medium)
    NSColor(white:1,alpha:0.16).setFill()
    NSRect(x:24,y:88,width:w,height:1).fill()
    cg.clip(to:NSRect(x:19,y:103,width:w+10,height:CGFloat(height)-116))
    styledRows(snapshot).draw(with:NSRect(x:24,y:103,width:10000,height:10000),options:.usesLineFragmentOrigin)
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:args[index+1]))
} else if args.contains("--preview") {
    exit(2)
} else {
    let app = NSApplication.shared
    let controller = Controller()
    app.delegate = controller
    app.run()
}
