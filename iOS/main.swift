// The phone layer, and the only UIKit code: one view that draws the game's command list with Core Graphics and Core Text,
// forwards touches and the pinch gesture, plays haptics, and reads and writes the save file.

import UIKit
import CoreText
import AVFoundation

/// Short synthesised sounds: no audio files, a handful of tones made at launch.
final class Sfx {
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Int: AVAudioPCMBuffer] = [:]
    private var next = 0
    private var ready = false

    init() {
        // ambient: mixes with the player's own music and obeys the silent switch
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return }
        for _ in 0..<4 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.mainMixerNode.outputVolume = 0.5
        // cue -> notes (frequency, seconds), loudness, and whether it is a dull thud or a clear tone
        buffers[1] = Sfx.tone(format, [(660, 0.05)], 0.25, noise: 0)                      // light: a pick-up
        buffers[2] = Sfx.tone(format, [(196, 0.10)], 0.55, noise: 0.25)                   // a stone set down
        buffers[3] = Sfx.tone(format, [(98, 0.28)], 0.7, noise: 0.5)                      // a stone lost
        buffers[4] = Sfx.tone(format, [(147, 0.09), (123, 0.12)], 0.4, noise: 0.1)        // refused
        buffers[5] = Sfx.tone(format, [(523, 0.09), (784, 0.20)], 0.4, noise: 0)          // a line, a rally, a win
        do { try engine.start(); ready = true } catch { ready = false }
    }

    private static func tone(_ format: AVAudioFormat, _ notes: [(Double, Double)], _ gain: Double, noise: Double) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        var total = 0.0
        for n in notes { total += n.1 }
        let frames = AVAudioFrameCount(total * rate)
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let ch = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = frames
        var i = 0
        var seed: UInt32 = 12345
        for (freq, dur) in notes {
            let n = Int(dur * rate)
            for k in 0..<n where i < Int(frames) {
                let t = Double(k) / rate
                let env = min(1, t / 0.004) * exp(-t * 5 / dur)          // a quick attack, then it dies away
                seed = seed &* 1664525 &+ 1013904223
                let hiss = (Double(seed >> 16) / 32768.0 - 1) * noise
                ch[i] = Float((sin(2 * Double.pi * freq * t) * (1 - noise) + hiss) * env * gain)
                i += 1
            }
        }
        return buf
    }

    func play(_ cue: Int) {
        guard ready, let buf = buffers[cue], !players.isEmpty else { return }
        if !engine.isRunning { do { try engine.start() } catch { return } }      // after a call or a trip to the background
        guard engine.isRunning else { return }
        let p = players[next % players.count]
        next += 1
        p.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
        if !p.isPlaying { p.play() }
    }
}

final class DocStore: Storage {
    private let url: URL
    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        url = dir.appendingPathComponent("save.json")
    }
    func read() -> Data? { return try? Data(contentsOf: url) }
    func write(_ data: Data) { try? data.write(to: url, options: .atomic) }
}

func uiColor(_ hex: UInt32, _ alpha: Double) -> UIColor {
    return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: CGFloat(alpha))
}

/// Draws the game's drawing list, scaled to fit the safe area, and passes taps back in game coordinates.
final class GameView: UIView {
    let app: App
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var cache: [String: (Int, UIImage)] = [:]
    private var fit = CGRect(x: 0, y: 0, width: 844, height: 390)
    private var scale: CGFloat = 1
    private let sfx = Sfx()
    private var ticks = 0

    init(app: App) {
        self.app = app
        super.init(frame: .zero)
        isOpaque = true
        contentMode = .redraw
        isMultipleTouchEnabled = false
        layer.drawsAsynchronously = true
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:))))
        for name in ["Besley-Medium", "Besley-ExtraBold", "AtkinsonHyperlegible-Regular", "AtkinsonHyperlegible-Bold"] {
            if let u = Bundle.main.url(forResource: name, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) }
        }
    }
    /// Two fingers zoom the archipelago chart. Elsewhere the game ignores it.
    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        guard g.state == .changed else { return }
        let p = g.location(in: self)
        app.pinch(Double(g.scale), Double((p.x - fit.minX) / scale), Double((p.y - fit.minY) / scale))
        g.scale = 1
        if app.dirty { setNeedsDisplay() }
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        link?.invalidate(); link = nil
        if window != nil {
            let l = CADisplayLink(target: self, selector: #selector(step(_:)))
            l.preferredFramesPerSecond = 60
            l.add(to: .main, forMode: .common)
            link = l
        }
    }
    @objc private func step(_ l: CADisplayLink) {
        let dt = last == 0 ? 0 : min(0.1, l.timestamp - last)
        last = l.timestamp
        app.update(dt)
        playFeedback()
        ticks += 1
        // the night is a slow dance of squares: half the refresh rate is plenty, and saves the battery. Dragging gets every frame.
        if app.dirty && (app.interacting || ticks % 2 == 0) { setNeedsDisplay() }
    }
    /// Plays the haptic cues the game asked for.
    private func playFeedback() {
        if app.feedback.isEmpty { return }
        for f in app.feedback.prefix(3) {
            if app.haptics {
                switch f {
                case 0: UISelectionFeedbackGenerator().selectionChanged()
                case 1: UIImpactFeedbackGenerator(style: .light).impactOccurred()
                case 2: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                case 3: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                case 4: UINotificationFeedbackGenerator().notificationOccurred(.error)
                default: UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
            if app.soundOn && f > 0 { sfx.play(f) }
        }
        app.feedback = []
    }
    override func layoutSubviews() { super.layoutSubviews(); setNeedsDisplay() }
    override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); setNeedsDisplay() }

    private func computeFit() {
        // Fill the height between the top and the home indicator; the map may run under the notch at the sides,
        // and the game keeps its controls inside the safe sides it is told about.
        let s = safeAreaInsets
        let availH = max(100, bounds.height - s.top - s.bottom)
        scale = min(availH / CGFloat(SCREEN_H), bounds.width / CGFloat(SCREEN_W))
        let w = CGFloat(SCREEN_W) * scale, h = CGFloat(SCREEN_H) * scale
        fit = CGRect(x: (bounds.width - w) / 2, y: s.top + (availH - h) / 2, width: w, height: h)
        app.safeL = Double(max(0, (s.left - fit.minX) / scale))
        app.safeR = Double(max(0, (fit.maxX - (bounds.width - s.right)) / scale))
    }

    private func picture(_ id: String) -> UIImage? {
        guard let entry = app.images[id] else { return nil }
        if let c = cache[id], c.0 == entry.version { return c.1 }
        let cv = entry.canvas
        guard let provider = CGDataProvider(data: Data(cv.px) as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: (cv.alpha ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)
        guard let cg = CGImage(width: cv.w, height: cv.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: cv.w * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: provider,
                               decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        let img = UIImage(cgImage: cg)
        cache[id] = (entry.version, img)
        if cache.count > 240 { cache = cache.filter { app.images[$0.key] != nil && ($0.key == "map" || $0.key == id) } }
        return img
    }

    override func draw(_ rect: CGRect) {
        guard let g = UIGraphicsGetCurrentContext() else { return }
        computeFit()
        app.build()
        g.setFillColor(uiColor(app.backdrop, 1).cgColor)
        g.fill(bounds)
        g.saveGState()
        g.translateBy(x: fit.minX, y: fit.minY)
        g.scaleBy(x: scale, y: scale)
        g.clip(to: CGRect(x: 0, y: 0, width: SCREEN_W, height: SCREEN_H))
        g.interpolationQuality = .none
        for c in app.cmds {
            let r = CGRect(x: c.x, y: c.y, width: c.w, height: c.h)
            switch c.k {
            case .rect:
                uiColor(c.color, c.alpha).setFill()
                if c.radius > 0 { UIBezierPath(roundedRect: r, cornerRadius: CGFloat(min(c.radius, min(c.w, c.h) / 2))).fill() } else { g.fill(r) }
            case .stroke:
                uiColor(c.color, c.alpha).setStroke()
                let half = CGFloat(c.lw) / 2
                let path = UIBezierPath(roundedRect: r.insetBy(dx: half, dy: half), cornerRadius: CGFloat(max(0, c.radius - c.lw / 2)))
                path.lineWidth = CGFloat(c.lw)
                path.stroke()
            case .text:
                let text = c.s as NSString
                var size = CGFloat(c.size)
                let weight: UIFont.Weight = c.weight >= 800 ? .bold : c.weight >= 700 ? .semibold : .medium
                let serif = c.font == 1
                func face(_ z: CGFloat) -> UIFont {
                    // Besley for letters and titles, Atkinson Hyperlegible for everything read small
                    let name = serif ? (c.weight >= 700 ? "Besley-ExtraBold" : "Besley-Medium") : (c.weight >= 700 ? "AtkinsonHyperlegible-Bold" : "AtkinsonHyperlegible-Regular")
                    return UIFont(name: name, size: z) ?? UIFont.systemFont(ofSize: z, weight: weight)
                }
                var attrs: [NSAttributedString.Key: Any] = [.font: face(size), .foregroundColor: uiColor(c.color, c.alpha)]
                var m = text.size(withAttributes: attrs)
                while m.width > CGFloat(c.w) && size > 5 {
                    size -= 0.5
                    attrs[.font] = face(size)
                    m = text.size(withAttributes: attrs)
                }
                let x: CGFloat = c.align == 0 ? r.minX : c.align == 1 ? r.midX - m.width / 2 : r.maxX - m.width
                text.draw(at: CGPoint(x: x, y: r.midY - m.height / 2), withAttributes: attrs)
            case .image:
                if let img = picture(c.s) { if c.alpha < 0.999 { img.draw(in: r, blendMode: .normal, alpha: CGFloat(c.alpha)) } else { img.draw(in: r) } }
            case .line:
                g.setStrokeColor(uiColor(c.color, c.alpha).cgColor)
                g.setLineWidth(CGFloat(c.lw))
                if c.dash > 0 { g.setLineDash(phase: 0, lengths: [CGFloat(c.dash), CGFloat(c.dash)]) }
                g.move(to: CGPoint(x: c.x, y: c.y))
                g.addLine(to: CGPoint(x: c.w, y: c.h))
                g.strokePath()
                if c.dash > 0 { g.setLineDash(phase: 0, lengths: []) }
            }
        }
        g.restoreGState()
    }

    private func point(_ touches: Set<UITouch>) -> (Double, Double)? {
        guard let t = touches.first else { return nil }
        let p = t.location(in: self)
        return (Double((p.x - fit.minX) / scale), Double((p.y - fit.minY) / scale))
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = point(touches) { app.touchDown(p.0, p.1) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = point(touches) { app.touchMove(p.0, p.1); playFeedback(); if app.dirty { setNeedsDisplay() } }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = point(touches) { app.touchUp(p.0, p.1) } else { app.touchCancel() }
        playFeedback()
        setNeedsDisplay()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        app.touchCancel()
        setNeedsDisplay()
    }
}

final class GameController: UIViewController {
    let app: App
    init(app: App) { self.app = app; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("not used") }
    override func loadView() { view = GameView(app: app) }
    override var prefersStatusBarHidden: Bool { return true }
    override var prefersHomeIndicatorAutoHidden: Bool { return true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { return .landscape }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { return .bottom }
}

@objc(AppDelegate)
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        func resource(_ name: String) -> String {
            guard let url = Bundle.main.url(forResource: name, withExtension: "txt"), let s = try? String(contentsOf: url, encoding: .utf8) else { return "" }
            return s
        }
        let lex = Lexicon(words: resource("words"), overrides: resource("overrides"))
        let app = App(lex: lex, storage: DocStore())
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = GameController(app: app)
        w.makeKeyAndVisible()
        window = w
        return true
    }
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { return .landscape }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
