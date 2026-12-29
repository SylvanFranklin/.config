import AppKit

// Cursor FX normally keeps one scene. Here each arrival keeps its own motion,
// drawing buffers and side of the screen, even with the mouse parked.
final class Effect {
    let style: Style
    private var scene = coreDefaults.scene
    private let drawing = Drawing()
    private var flock = Flock()
    private let entrance: Double
    private var windingUp = false

    init(_ style: Style, at entrance: Double) {
        self.style = style
        self.entrance = entrance
        scene.pose.style = style.core
        scene.pose.motion.hide_when_idle = false
        flock.config.count = 13
        flock.config.cycle = 0
        flock.config.orbit_scale = 1.9
        flock.config.bird_scale = 1.2
    }

    func click(_ p: Point, down: Bool, time: Double) {
        var target = cfx_Target(p)
        cfx_v1_mouse(&scene, 0, down, &target, time)
    }

    func advance(time: Double, pointer: Point, size: CGSize) {
        let w = size.width, h = size.height
        let x = min(1, max(0, pointer.x / w)) - 0.5
        let y = min(1, max(0, pointer.y / h)) - 0.5
        let t = time - entrance
        let goal: Point
        switch style {
        case .octopus:
            goal = Point(x: w * (0.47 + 0.28*x + 0.07*sin(t*0.6)), y: h * (0.64 + 0.16*y))
        case .coral:
            goal = Point(x: h * (0.37 + 0.08*x + 0.05*cos(t)), y: h * (0.48 + 0.14*y + 0.09*sin(t*0.8)))
        case .candyCane:
            goal = Point(x: w * (0.57 + 0.32*x + 0.14*sin(t*0.9)), y: h * (0.46 + 0.22*y + 0.1*cos(t)))
        case .tentacle:
            goal = Point(x: w - h * (0.36 - 0.08*x + 0.06*sin(t)), y: h * (0.56 + 0.14*y + 0.11*cos(t*0.7)))
        case .whip:
            goal = Point(x: w * (0.76 + 0.14*x), y: h * (0.53 + 0.24*y + 0.13*sin(t*1.4)))
        case .flock:
            goal = Point(x: w * (0.5 + 0.45*x + 0.16*cos(t)), y: h * (0.5 + 0.38*y + 0.17*sin(t)))
        }
        // Strike on an offset rhythm. These clicks go only to the animation.
        let windup = (2.0..<3.0).contains(t.truncatingRemainder(dividingBy: 5.1))
        if windup != windingUp {
            windingUp = windup
            let aim = Point(x: w * (0.5 + x * 0.7), y: h * (0.5 + y * 0.7))
            click(aim, down: windup, time: time)
        }
        scene.pose.motion.size = cfx_Size(size)
        var target = cfx_Target(goal)
        var events = cfx_Events()
        cfx_v1_advance(&scene, time, &target, &events)
        guard coreSucceeded() else { return }
        if style == .flock {
            flock.update(target: goal, size: size, time: time, dt: events.dt)
        } else if scene.visible {
            drawing.sample(scene.pose)
        }
    }

    func draw(_ g: CGContext) {
        if style == .flock { flock.draw(g) }
        else if scene.visible { drawing.draw(g, style: style) }
    }
}

final class Stack: NSView {
    var effects: [Effect] = []

    func advance(time: Double, pointer: Point) {
        guard !bounds.isEmpty else { return }
        for effect in effects {
            effect.advance(time: time, pointer: pointer, size: bounds.size)
        }
        needsDisplay = true
    }

    override func draw(_ rect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        g.clear(rect)
        for effect in effects { effect.draw(g) }
    }
}
