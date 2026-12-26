import SwaypadCore
import SwiftUI

/// The instrument. Draws one `FieldState` for one `Profile`. Has no timers and no input of its own,
/// so the HUD, the tutorial and the profile editor can all use it.
struct FieldView: View {
    let profile: Profile
    let state: FieldState
    var isHeld = true
    var appName: String?
    var selection: EditorSlot?
    var onSelect: ((EditorSlot) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    static let size = CGSize(width: 364, height: 244)
    static let side: CGFloat = 68, band: CGFloat = 36

    private var area: Area { state.area }
    /// Where the light is, 0...1 from the top left: under the finger, or where the finger is leaning.
    private var light: UnitPoint {
        if let t = state.touch { return .init(x: t.x, y: 1 - t.y) }
        return isActive ? .init(x: 0.5 + state.offset.x * 0.4, y: 0.5 - state.offset.y * 0.4) : .init(x: 0.5, y: 1.08)
    }
    private var isActive: Bool { state.phase != .ready }

    /// Which direction currently owns the centre of the field, if any.
    private var focus: Direction? {
        switch state.phase {
        case .armed(let d), .needsConfirm(let d): d
        case .fired(let d, _): d
        default: nil
        }
    }
    private var isAdjusting: Bool { state.phase == .adjusting }
    private var continuousTarget: ContinuousTarget? {
        let axes = area == .centre ? [profile.centre.vertical, profile.centre.horizontal] : [profile.edges[area]]
        for axis in axes { if case .continuous(let t)? = axis { return t } }
        return nil
    }

    var body: some View {
        ZStack {
            slab
            edgeStrips
            if isAdjusting { reading } else { legend }
            finger
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .foregroundStyle(onInk)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: onSelect == nil ? .ignore : .contain)
        .accessibilityLabel(onSelect == nil ? spoken : "\(profile.name) field")
    }

    // MARK: Slab

    private var slab: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
        return ZStack {
            shape.fill(Ink.base)
            shape.fill(RadialGradient(colors: [Color(hex: 0xB98CF2).opacity(isActive ? 0.56 : 0.36), orchid.opacity(0.30), .clear], center: light, startRadius: 0, endRadius: Self.size.width * 0.62))
                .animation(reduceMotion ? nil : isHeld ? .interactiveSpring(response: 0.12, dampingFraction: 0.9) : Motion.release, value: light)
            if isAdjusting, area == .centre, let value = state.value {
                Rectangle().fill(Ink.level.opacity(0.7))
                    .overlay(alignment: .top) { HStack(spacing: 132) { lamp; lamp }.frame(height: 2) } // open in the middle, clear of the number
                    .frame(height: Self.size.height * value)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .clipShape(shape)
                    .opacity(state.isMuted ? 0.4 : 1)
            }
            shape.strokeBorder(contrast == .increased ? onInk : onInk.opacity(0.28), lineWidth: contrast == .increased ? 2 : 1)
        }
        .shadow(color: Ink.deep.opacity(0.34), radius: 18, y: 10)
        .shadow(color: Ink.deep.opacity(0.2), radius: 2, y: 1)
    }

    // MARK: Live value

    private var reading: some View {
        VStack(spacing: 2) {
            if let value = state.value {
                Text("\(Int((value * 100).rounded()))")
                    .font(.system(size: 60, weight: .medium, design: .rounded)).monospacedDigit().tracking(-2)
                    .contentTransition(.identity)
            } else {
                // macOS gives no public reading here, so the field shows steps and says so.
                Text(state.stepCount == 0 ? "0" : "\(state.stepCount > 0 ? "+" : "−")\(abs(state.stepCount))")
                    .font(.system(size: 60, weight: .medium, design: .rounded)).monospacedDigit().tracking(-2)
            }
            Text(readingLabel).font(.system(size: 13, weight: .medium)).foregroundStyle(onInk)
        }
        .padding(.bottom, 4)
        .transition(.opacity.animation(Motion.quick))
    }

    private var readingLabel: String {
        switch continuousTarget {
        case .volume: state.isMuted ? "Volume, muted" : "Volume"
        case .brightness: "Brightness steps"
        case nil: ""
        }
    }

    // MARK: Legend

    private var legend: some View {
        ZStack {
            ZStack {
                slot(.up).frame(maxHeight: .infinity, alignment: .top)
                slot(.down).frame(maxHeight: .infinity, alignment: .bottom)
                slot(.left).frame(maxWidth: .infinity, alignment: .leading)
                slot(.right).frame(maxWidth: .infinity, alignment: .trailing)
                puck
            }
            .padding(.horizontal, Self.side + 4).padding(.vertical, Self.band + 5)
            .opacity(area == .centre || !isActive ? 1 : 0)
            if case .blocked(let reason) = state.phase { message(symbol: "exclamationmark.circle", text: reason) }
            else if let focus, let binding = binding(focus) { committed(binding, focus) }
            else if let clicked { committed(clicked, nil) }
            else if area != .centre, isActive, let c = edgeContent(area) { Text(state.title ?? c.0).font(.system(size: 17, weight: .semibold)) }
        }
        .transition(.opacity.animation(Motion.quick))
    }

    // MARK: Edges

    /// Four rails, drawn where they are on the pad: a meter for a value, notches for anything that steps.
    private var edgeStrips: some View {
        ZStack {
            strip(.left).frame(width: Self.side - 10).padding(.vertical, Self.band + 6).frame(maxWidth: .infinity, alignment: .leading)
            strip(.right).frame(width: Self.side - 10).padding(.vertical, Self.band + 6).frame(maxWidth: .infinity, alignment: .trailing)
            strip(.top).frame(height: Self.band - 8).padding(.horizontal, Self.side + 8).frame(maxHeight: .infinity, alignment: .top)
            strip(.bottom).frame(height: Self.band - 8).padding(.horizontal, Self.side + 8).frame(maxHeight: .infinity, alignment: .bottom)
        }
        .padding(8)
    }

    private func edgeContent(_ a: Area) -> (String, String)? {
        switch profile.edges[a] {
        case .continuous(.volume)?: ("Volume", "speaker.wave.2.fill")
        case .continuous(.brightness)?: ("Brightness", "sun.max.fill")
        // Undo and redo share no word, so the edge takes the name and arrow of the first.
        case .pair(let n?, let p?)? where n.label == "Undo" && p.label == "Redo": (n.label, n.symbol)
        case .pair(let n, let p)?: (p ?? n).map { (EdgeName.shared(n?.label, p?.label) ?? $0.label, $0.symbol) }
        case nil: nil
        }
    }

    @ViewBuilder private func strip(_ a: Area) -> some View {
        let content = edgeContent(a), slot = EditorSlot(area: a)
        if content != nil || onSelect != nil {
            let isOn = selection == slot, isLive = isActive && area == a, level = isLive && isAdjusting ? state.value : nil
            slotButton(slot) {
                ZStack {
                    if onSelect != nil { RoundedRectangle(cornerRadius: 12).fill(isOn ? lamp : Ink.raised.opacity(0.6)) }
                    rail(a, isLive: isLive, value: level).foregroundStyle(isOn ? Ink.deep : isLive ? lamp : onInk)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: railSide(a))
                    let layout = a.isVertical ? AnyLayout(VStackLayout(spacing: 5)) : AnyLayout(HStackLayout(spacing: 6))
                    layout {
                        Image(systemName: content?.1 ?? "plus").font(.system(size: 13, weight: .semibold))
                        Text(content?.0 ?? "Empty").font(.system(size: 10.5, weight: .medium)).multilineTextAlignment(.center).lineLimit(content?.0.contains(" ") == true ? 2 : 1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isOn ? Ink.deep : onInk)
                    .padding(a == .left ? .leading : a == .right ? .trailing : a == .top ? .top : .bottom, 7)
                }
            }
            .opacity(isActive && !isLive ? 0.25 : 1)
            .animation(Motion.quick, value: isActive)
        }
    }

    private func railSide(_ a: Area) -> Alignment { a == .left ? .leading : a == .right ? .trailing : a == .top ? .top : .bottom }

    @ViewBuilder private func rail(_ a: Area, isLive: Bool, value: Double?) -> some View {
        let vertical = a.isVertical, length: CGFloat = vertical ? 112 : 132
        if case .continuous? = profile.edges[a] {
            // Only a value macOS has just given is drawn. At rest the rail stays empty.
            Capsule().opacity(0.3).overlay(alignment: vertical ? .bottom : .leading) {
                if let value { Capsule().frame(width: vertical ? nil : length * value, height: vertical ? length * value : nil).opacity(state.isMuted ? 0.4 : 1) }
            }
            .frame(width: vertical ? 3 : length, height: vertical ? length : 3)
        } else if profile.edges[a] != nil {
            let layout = vertical ? AnyLayout(VStackLayout(spacing: length / 9 - 3)) : AnyLayout(HStackLayout(spacing: length / 9 - 3))
            layout { ForEach(0..<9, id: \.self) { i in Circle().frame(width: 3, height: 3).opacity((isLive ? 1 : 0.6) * (1 - abs(Double(i) - 4) * 0.2)) } }
                .offset(x: vertical || !isLive || reduceMotion ? 0 : state.offset.x * 7, y: vertical && isLive && !reduceMotion ? -state.offset.y * 7 : 0)
        }
    }

    /// Where the finger really is, when macOS reports it.
    @ViewBuilder private var finger: some View {
        if let t = state.touch, onSelect == nil {
            Circle().fill(RadialGradient(colors: [.white, onInk.opacity(0.75), lamp.opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: 20)).frame(width: 40, height: 40)
                .position(x: 14 + t.x * (Self.size.width - 28), y: 14 + (1 - t.y) * (Self.size.height - 28))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    /// The control a click just ran. It has no direction to lean toward.
    private var clicked: Control? { if case .fired(nil, _) = state.phase { profile.click } else { nil } }

    private var isQuiet: Bool {
        if case .blocked = state.phase { return true }
        return focus != nil || clicked != nil
    }

    private var puck: some View {
        ZStack {
            if let click = profile.click, onSelect != nil || state.phase == .ready {
                slotButton(.click) {
                    Label(click.label, systemImage: click.symbol).labelStyle(.iconOnly)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(selection == .click ? lamp : Ink.raised))
                        .foregroundStyle(selection == .click ? Ink.deep : onInk)
                }
                .help("Click while holding: \(click.label)")
            } else {
                Circle().fill(state.phase == .ready ? onInkQuiet : lamp)
                    .frame(width: 14, height: 14)
                    .offset(x: state.offset.x * 34, y: -state.offset.y * 22)
            }
        }
        .opacity(isQuiet ? 0 : 1)
        .animation(isHeld ? nil : Motion.release, value: state.offset)
    }

    private func binding(_ d: Direction) -> Control? {
        let axis = area == .centre ? ((d == .up || d == .down) ? profile.centre.vertical : profile.centre.horizontal) : profile.edges[area]
        guard case .pair(let negative, let positive)? = axis else { return nil }
        return d == .up || d == .right ? positive : negative
    }

    private func centreBinding(_ d: Direction) -> Control? {
        guard case .pair(let n, let p)? = (d == .up || d == .down) ? profile.centre.vertical : profile.centre.horizontal else { return nil }
        return d == .up || d == .right ? p : n
    }

    /// Continuous axes label both ends with the same thing and a sign.
    private func continuousLabel(_ d: Direction) -> (String, String)? {
        let axis = (d == .up || d == .down) ? profile.centre.vertical : profile.centre.horizontal
        guard case .continuous(let t)? = axis else { return nil }
        let up = d == .up || d == .right
        switch t {
        case .volume: return ("Volume \(up ? "up" : "down")", up ? "speaker.wave.3.fill" : "speaker.wave.1.fill")
        case .brightness: return (up ? "Brighter" : "Dimmer", up ? "sun.max.fill" : "sun.min.fill")
        }
    }

    private var leaning: Direction? { if case .tracking(let d) = state.phase { d } else { nil } }

    @ViewBuilder private func slot(_ d: Direction) -> some View {
        let content: (String, String)? = centreBinding(d).map { ($0.label, $0.symbol) } ?? continuousLabel(d)
        let editorSlot = EditorSlot(d)
        if content != nil || onSelect != nil {
            let isOn = leaning == d || selection == editorSlot
            slotButton(editorSlot) {
                VStack(spacing: 3) {
                    Image(systemName: content?.1 ?? "plus").font(.system(size: 14, weight: .semibold)).frame(height: 17)
                    Text(content?.0 ?? "Empty").font(.system(size: 11.5, weight: .medium)).lineLimit(2).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: d == .left || d == .right ? 70 : 110)
                .padding(.vertical, 4)
                .foregroundStyle(selection == editorSlot ? Ink.deep : (isOn || leaning == nil ? onInk : onInkQuiet))
                .background { if selection == editorSlot { RoundedRectangle(cornerRadius: 10).fill(lamp) } }
                .opacity(content == nil && selection != editorSlot ? 0.7 : 1)
            }
            .opacity(isQuiet ? 0 : (leaning == nil || isOn ? 1 : 0.35))
            .animation(Motion.quick, value: leaning)
        }
    }

    @ViewBuilder private func slotButton<V: View>(_ slot: EditorSlot, @ViewBuilder _ label: () -> V) -> some View {
        if let onSelect {
            Button { onSelect(slot) } label: { label().contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == slot ? .isSelected : [])
        } else { label() }
    }

    // MARK: Commit

    private func committed(_ b: Control, _ d: Direction?) -> some View {
        let unit: CGPoint = switch d { case nil: .zero; case .up: .init(x: 0, y: -1); case .down: .init(x: 0, y: 1); case .left: .init(x: -1, y: 0); case .right: .init(x: 1, y: 0) }
        var hasFired = false
        if case .fired = state.phase { hasFired = true }
        var asks = false
        if case .needsConfirm = state.phase { asks = true }
        return VStack(spacing: 7) {
            Image(systemName: hasFired && state.stepCount == 0 ? "checkmark" : b.symbol).font(.system(size: 26, weight: .semibold)).frame(height: 32)
                .foregroundStyle(asks ? coral : lamp)
                .contentTransition(.symbolEffect(.replace.downUp))
            Text(state.title ?? b.label).font(.system(size: 17, weight: .semibold)).lineLimit(1)
            Text(state.detail ?? instruction(b)).font(.system(size: 11.5)).foregroundStyle(onInkQuiet)
                .multilineTextAlignment(.center).lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
        // A set width keeps the symbol centred while the words under it change, and clear of the side areas.
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 72)
        .offset(x: reduceMotion ? 0 : unit.x * 8, y: reduceMotion ? 0 : unit.y * 6)
        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.94)).animation(Motion.quick))
    }

    private func instruction(_ b: Control) -> String {
        switch state.phase {
        case .armed: "Release to run. Move back to cancel."
        case .needsConfirm: "Click to confirm. Release to cancel."
        case .fired where b.commit == .step: abs(state.stepCount) > 1 ? "\(abs(state.stepCount)) times" : "Move back to reverse"
        case .fired: "Done"
        default: ""
        }
    }

    private func message(symbol: String, text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold))
            Text(text).font(.system(size: 13, weight: .medium)).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 72)
    }

    private var spoken: String {
        switch state.phase {
        case .adjusting: state.value.map { "\(readingLabel) \(Int(($0 * 100).rounded())) percent" } ?? readingLabel
        case .armed(let d), .needsConfirm(let d): binding(d).map { "\($0.label). \(instruction($0))" } ?? ""
        case .fired(_, let label): label
        case .blocked(let reason): reason
        default: "\(profile.name) controls"
        }
    }
}

/// "Previous tab" and "Next tab" share the word that names the fader: "Tab".
enum EdgeName {
    static func shared(_ a: String?, _ b: String?) -> String? {
        guard let a, let b else { return nil }
        let words = Set(a.lowercased().split(separator: " ").map(String.init))
        guard let hit = b.split(separator: " ").last(where: { words.contains($0.lowercased()) }) else { return nil }
        return hit.prefix(1).uppercased() + hit.dropFirst()
    }
}

enum EditorSlot: String, Hashable, CaseIterable {
    case up, right, click, down, left, leftEdge, rightEdge, topEdge, bottomEdge
    init(_ d: Direction) { self = switch d { case .up: .up; case .down: .down; case .left: .left; case .right: .right } }
    init(area: Area) { self = switch area { case .left: .leftEdge; case .right: .rightEdge; case .top: .topEdge; case .bottom: .bottomEdge; case .centre: .click } }
    var area: Area { switch self { case .leftEdge: .left; case .rightEdge: .right; case .topEdge: .top; case .bottomEdge: .bottom; default: .centre } }
}
