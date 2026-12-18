import AppKit

func startupFrame(_ area: NSRect) -> NSRect {
    let w = min(1317,area.width), h = min(960,area.height)
    return NSRect(x:area.midX-w/2,y:area.midY-h/2,width:w,height:h)
}

let syntheticBoard = """
  AGENT NOOK  .:*  Terminal crew
  2 at work  |  2 quiet  |  00:00:00
  FIXTURE
  + Orchard #12  [DEV]  ** RUNNING  08:21  HB 00:01 ago
  | Mac mini / fixture A  @unbound
  ' No test result  |  CI: not recorded
  + Harbor #7  [REVIEW]  .. STARTING  00:02  HB 00:01 ago
  | G3 / fixture B  @unbound
  ' No test result  |  CI: PENDING
  + Atlas #28  [DEV]  !! OFFLINE  32:07  HB 00:21 ago
  | G3 / fixture A  @unbound
  ' No test result  |  CI: not recorded
  + Meadow #4  [REVIEW]  !! STALE  01:20  HB 00:18 ago
  | Mac mini / fixture B  @unbound
  ' No test result  |  CI: not recorded
  + Cove #9  [REVIEW]  zz EXIT 0  05:11
  | Mac mini / fixture A  @unbound
  ' result: PASS  |  CI: PASS
  + Summit #15  [DEV]  xx EXIT 1  02:04
  | G3 / fixture B  @unbound
  ' result: STALE FAIL  |  CI: FAIL
"""

struct Snapshot {
    let summary: String
    let lines: [String]
    init?(_ raw: String) {
        let rows = raw.components(separatedBy:"\n")
        guard let header = rows.first(where: { $0.contains(" at work  |  ") }),
              let summaryRange = header.range(of:#"\d+ at work  \|  \d+ quiet  \|  \d\d:\d\d:\d\d"#,options:.regularExpression)
        else { return nil }
        summary = String(header[summaryRange])
        var body = [String]()
        for row in rows {
            if row.hasPrefix("  Nobody at their desk") { body.append("No sessions yet.") }
            if row.hasPrefix("  + ") || row.hasPrefix("  | ") || row.hasPrefix("  ' ") {
                let clean = row.components(separatedBy:"  id:")[0].components(separatedBy:". Filter:")[0]
                body.append(String(clean.dropFirst(2)))
            }
        }
        guard !body.isEmpty else { return nil }
        lines = body
    }
}

enum Fetch {
    case ready(Snapshot), failed(String)
    static func list() -> Fetch {
        let task = Process()
        task.executableURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Tools/AgentNook/nook")
        task.arguments = ["list"]
        task.environment = ["PATH":"/usr/bin:/bin","COLUMNS":"1024","PYTHONDONTWRITEBYTECODE":"1",
                            "PYTHONNOUSERSITE":"1","PYTHONIOENCODING":"utf-8"]
        let pipe = Pipe()
        task.standardInput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        task.standardOutput = pipe
        do { try task.run() } catch { return .failed("Nook unavailable") }
        let watchdog = DispatchWorkItem {
            if task.isRunning { kill(task.processIdentifier, SIGKILL) }
        }
        DispatchQueue.global().asyncAfter(deadline:.now()+3,execute:watchdog)
        defer { watchdog.cancel() }
        let data = try? pipe.fileHandleForReading.readToEnd()
        task.waitUntilExit()
        guard task.terminationReason == .exit else { return .failed("Nook interrupted or timed out") }
        guard task.terminationStatus == 0, let data, let raw = String(data:data,encoding:.utf8),
              raw.contains("LIVE / metadata only"), let snapshot = Snapshot(raw) else {
            return .failed("Snapshot unavailable")
        }
        return .ready(snapshot)
    }
}

let night = NSColor(srgbRed:0.063,green:0.10,blue:0.16,alpha:1)
let detail = NSColor(srgbRed:0.72,green:0.79,blue:0.88,alpha:1)
let mint = NSColor(srgbRed:0.42,green:0.91,blue:0.76,alpha:1)
let coral = NSColor(srgbRed:1,green:0.62,blue:0.58,alpha:1)

func styledRows(_ board: Snapshot) -> NSAttributedString {
        let body = NSMutableAttributedString()
        func line(_ value:String, _ color:NSColor, bold:Bool = false, gap:CGFloat = 3) {
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = gap
            body.append(NSAttributedString(string:value+"\n",attributes:[
                .font:NSFont.monospacedSystemFont(ofSize:bold ? 15 : 14,weight:bold ? .semibold : .regular),
                .foregroundColor:color,.paragraphStyle:style]))
        }
        for row in board.lines {
            let value = String(row.dropFirst(2))
            if row.hasPrefix("+ "), let end = value.range(of:"]  ",options:.backwards) {
                line(String(value[..<end.upperBound]),.white,bold:true)
                let state = String(value[end.upperBound...])
                line(state,state.hasPrefix("!!") || state.hasPrefix("xx") ? coral :
                     state.hasPrefix("zz") ? detail : mint)
            } else if row.hasPrefix("| ") {
                line(value,NSColor(srgbRed:0.57,green:0.77,blue:1,alpha:1))
            } else if row.hasPrefix("' ") {
                line(value,value.contains("STALE") || value.contains("FAIL") ? coral : detail,gap:22)
            } else { line(row,detail) }
        }
        return body
}

final class Console: NSView {
    let title = NSTextField(labelWithString:"Agent Nook")
    let status = NSTextField(labelWithString:"Reading local snapshot…")
    let scroll = NSScrollView()
    let text = NSTextView()
    var busy = false
    override var isFlipped: Bool { true }
    override init(frame:NSRect) {
        super.init(frame:frame)
        appearance = NSAppearance(named:.darkAqua)
        title.font = .systemFont(ofSize:23,weight:.semibold)
        title.textColor = .white
        status.font = .systemFont(ofSize:13,weight:.medium)
        status.textColor = mint
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.backgroundColor = night
        text.backgroundColor = night
        text.isEditable = false
        text.isSelectable = true
        text.allowsUndo = false
        text.isHorizontallyResizable = true
        text.isVerticallyResizable = true
        text.maxSize = NSSize(width:100000,height:100000)
        text.textContainer?.widthTracksTextView = false
        text.textContainer?.containerSize = text.maxSize
        text.setAccessibilityLabel("Nook session status")
        scroll.documentView = text
        for v in [title,status,scroll] { addSubview(v) }
    }
    required init?(coder:NSCoder) { fatalError() }
    override func draw(_ rect:NSRect) {
        night.setFill()
        bounds.fill()
        NSColor(white:1,alpha:0.16).setFill()
        NSRect(x:24,y:88,width:bounds.width-48,height:1).fill()
    }
    override func layout() {
        super.layout()
        let w = max(1,bounds.width-48)
        title.frame = NSRect(x:24,y:18,width:w,height:30)
        status.frame = NSRect(x:24,y:53,width:w,height:21)
        scroll.frame = NSRect(x:19,y:103,width:w+10,height:max(1,bounds.height-116))
        text.minSize = scroll.contentSize
        fitDocument()
    }
    func fitDocument() {
        guard let layout = text.layoutManager, let container = text.textContainer else { return }
        layout.ensureLayout(for:container)
        let size = layout.usedRect(for:container).size
        text.setFrameSize(NSSize(width:max(scroll.contentSize.width,ceil(size.width)+12),
                                 height:max(scroll.contentSize.height,ceil(size.height)+8)))
    }
    func display(_ result:Fetch, fixture:Bool = false) {
        guard case .ready(let board) = result else {
            if case .failed(let reason) = result {
                status.textColor = coral
                status.stringValue = reason + (text.string.isEmpty ? "" : " · Last snapshot")
            }
            return
        }
        status.textColor = mint
        status.stringValue = (fixture ? "Fixture" : "Read only") + "   ·   " + board.summary
        let body = styledRows(board)
        let offset = scroll.contentView.bounds.origin
        text.textStorage?.setAttributedString(body)
        fitDocument()
        scroll.contentView.scroll(to:offset)
        scroll.reflectScrolledClipView(scroll.contentView)
    }
    @objc func refresh() {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos:.utility).async {
            let result = Fetch.list()
            DispatchQueue.main.async {
                self.busy = false
                self.display(result)
            }
        }
    }
}

struct PaneLayout {
    let available, minimum, maximum, left: CGFloat
    var right: CGFloat { available - left }

    init(width: CGFloat, divider: CGFloat, fullScreen: Bool, ratio: CGFloat = 0.55) {
        available = max(0, width - divider)
        if fullScreen {
            // Round the split once. Give Nook the remainder, including fractional points.
            left = min(available, (available * 0.70).rounded())
            minimum = left
            maximum = left
        } else {
            minimum = min(400,available * 0.54)
            maximum = available - min(300,available * 0.40)
            left = min(max((available * ratio).rounded(),minimum),maximum)
        }
    }
}

struct SplitMode {
    private(set) var locked = false
    private(set) var savedRatio: CGFloat = 0.55

    mutating func remember(left: CGFloat, available: CGFloat) {
        if !locked && available > 0 { savedRatio = left / available }
    }

    mutating func transition(to full: Bool, left: CGFloat, available: CGFloat) {
        if full { remember(left:left,available:available) }
        locked = full
    }
}

func checkPaneLayout() {
    var mode = SplitMode()
    mode.transition(to:true,left:800,available:1316)
    mode.remember(left:900,available:1500)
    mode.transition(to:true,left:1343,available:1919)
    precondition(mode.locked)
    mode.transition(to:false,left:921,available:1316)
    precondition(!mode.locked && PaneLayout(width:1317,divider:1,fullScreen:mode.locked,ratio:mode.savedRatio).left == 800)
    let normal = PaneLayout(width:1317,divider:1,fullScreen:false)
    precondition(normal.left == 724 && normal.minimum == 400 && normal.maximum == 1016)
    let full = PaneLayout(width:1920,divider:1,fullScreen:true)
    precondition(full.left == 1343 && full.right == 576)
    for width: CGFloat in [0,1,320,740,800,1024,1317,1440,1920,2560,3456] {
        for divider: CGFloat in [0.5,1,2] {
            for ratio: CGFloat in [0,0.42,0.55,0.90,1] {
                let panes = PaneLayout(width:width,divider:divider,fullScreen:true,ratio:ratio)
                precondition(panes.left == panes.minimum && panes.left == panes.maximum)
                precondition(abs(panes.right - panes.available * 0.30) <= 0.500001)
                precondition(panes.left + panes.right == max(0,width-divider))
                let restored = PaneLayout(width:width,divider:divider,fullScreen:false,ratio:ratio)
                precondition(restored.left >= restored.minimum && restored.left <= restored.maximum)
                precondition(restored.right >= 0)
            }
        }
    }
    print("Full-screen 70/30 split, rounding, lock and windowed bounds passed")
}

final class Workspace: NSSplitView, NSSplitViewDelegate {
    let board = Dashboard(frame:boardSize)
    let console = Console(frame:.zero)
    private var mode = SplitMode()
    private var panes: PaneLayout {
        PaneLayout(width:bounds.width,divider:dividerThickness,fullScreen:mode.locked,ratio:mode.savedRatio)
    }
    override init(frame:NSRect) {
        super.init(frame:frame)
        isVertical = true
        dividerStyle = .thin
        addArrangedSubview(board)
        addArrangedSubview(console)
        delegate = self
        arrange()
    }
    required init?(coder:NSCoder) { fatalError() }

    func setFullScreenLayout(_ enabled: Bool) {
        let available = panes.available
        mode.transition(to:enabled,left:board.frame.width,available:available)
        arrange()
    }

    func resetWindowedLayout() {
        mode = SplitMode()
        arrange()
    }
    private func arrange() {
        let layout = panes
        board.frame = NSRect(x:0,y:0,width:layout.left,height:bounds.height)
        console.frame = NSRect(x:layout.left+dividerThickness,y:0,width:layout.right,height:bounds.height)
    }
    func splitView(_ splitView:NSSplitView,resizeSubviewsWithOldSize oldSize:NSSize) {
        mode.remember(left:board.frame.width,available:oldSize.width-dividerThickness)
        arrange()
    }
    func splitView(_ splitView:NSSplitView,constrainMinCoordinate proposed:CGFloat,ofSubviewAt index:Int)->CGFloat {
        panes.minimum
    }
    func splitView(_ splitView:NSSplitView,constrainMaxCoordinate proposed:CGFloat,ofSubviewAt index:Int)->CGFloat {
        panes.maximum
    }
    func splitView(_ splitView:NSSplitView,constrainSplitPosition proposed:CGFloat,ofSubviewAt index:Int)->CGFloat {
        mode.locked ? panes.left : proposed
    }
}
