import SwaypadCore
import SwiftUI

/// The ring: eight slots around a circle on the same slab as the field. Like `FieldView` it has no
/// timers and no input of its own, so the guide, the editor and the review all use it.
struct RingView: View {
    let state: FieldState
    var selection: Int?
    var onSelect: ((Int) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    static let radius: CGFloat = 90, circle: CGFloat = 44

    private var slots: [Control?] { state.ring?.slots ?? [] }
    private var picked: Int? { state.ring?.picked }
    /// The slot that is lit: the one picked, or the one being edited.
    private var lit: Int? { onSelect == nil ? picked : selection }
    private var current: Control? { lit.flatMap { slots.indices.contains($0) ? slots[$0] : nil } }
    private var asksForClick: Bool { if case .picked(true) = state.phase { true } else { false } }

    var body: some View {
        ZStack {
            slab
            if let picked, onSelect == nil { wedge(picked) }
            ForEach(slots.indices, id: \.self) { i in
                slot(i).position(Self.centre(of: i))
            }
            centre.allowsHitTesting(false)
        }
        .frame(width: FieldView.size.width, height: FieldView.size.height)
        .foregroundStyle(onInk)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: onSelect == nil ? .ignore : .contain)
        .accessibilityLabel(onSelect == nil ? spoken : "Ring")
    }

    static func centre(of i: Int) -> CGPoint {
        let angle = Double(i) * .pi / 4
        return CGPoint(x: FieldView.size.width / 2 + radius * CGFloat(sin(angle)), y: FieldView.size.height / 2 - radius * CGFloat(cos(angle)))
    }

    private var slab: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
        return ZStack {
            shape.fill(Ink.base)
            if !reduceTransparency {
                shape.fill(RadialGradient(colors: [Color(hex: 0xB98CF2).opacity(0.3), orchid.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: FieldView.size.width * 0.55))
            }
            shape.strokeBorder(contrast == .increased ? onInk : onInk.opacity(0.28), lineWidth: contrast == .increased ? 2 : 1)
        }
        .shadow(color: Ink.deep.opacity(0.34), radius: 18, y: 10)
        .shadow(color: Ink.deep.opacity(0.2), radius: 2, y: 1)
    }

    /// Light from the centre to the picked slot.
    private func wedge(_ i: Int) -> some View {
        let size = FieldView.size, angle = Double(i) * 45 - 90
        let path = Path { p in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            p.move(to: middle)
            p.addArc(center: middle, radius: Self.radius, startAngle: .degrees(angle - 22.5), endAngle: .degrees(angle + 22.5), clockwise: false)
            p.closeSubpath()
        }
        return Group {
            if reduceTransparency { path.fill(Ink.level) }
            else { path.fill(RadialGradient(colors: [lamp.opacity(0.04), lamp.opacity(0.5)], center: .center, startRadius: 12, endRadius: Self.radius)) }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private func slot(_ i: Int) -> some View {
        let control = slots[i], isOn = lit == i
        let face = ZStack {
            if let control {
                Circle().fill(isOn ? lamp : Ink.raised)
                if contrast == .increased { Circle().strokeBorder(onInk, lineWidth: 1) }
                Image(systemName: control.symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(isOn ? Ink.deep : lamp)
            } else if isOn {
                Circle().fill(lamp)
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.deep)
            } else {
                if onSelect != nil { Circle().strokeBorder(onInk.opacity(0.2), lineWidth: 1) }
                Circle().fill(onInkQuiet).frame(width: 6, height: 6)
            }
            if isOn && asksForClick { Circle().strokeBorder(coral, lineWidth: 2).padding(-3) }
        }
        .frame(width: Self.circle, height: Self.circle)
        .scaleEffect(isOn && !reduceMotion ? 1.12 : 1)
        .animation(reduceMotion ? nil : Motion.quick, value: isOn)

        if let onSelect {
            Button { onSelect(i) } label: { face.contentShape(Circle()) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(Ring.places[i]): \(control?.label ?? "Empty")")
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .help(control?.label ?? "Empty")
        } else { face }
    }

    /// The reason something won't work, or what is picked and how to run it.
    @ViewBuilder private var centre: some View {
        VStack(spacing: 5) {
            if case .blocked(let reason) = state.phase {
                Text(reason).font(.system(size: 11, weight: .medium)).lineLimit(7).minimumScaleFactor(0.8)
            } else {
                Text(title).font(.system(size: 17, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.8)
                Text(detail).font(.system(size: 11.5)).foregroundStyle(onInkQuiet).lineLimit(2)
            }
        }
        .multilineTextAlignment(.center)
        .frame(width: 124)
    }

    private var title: String {
        if onSelect != nil { return current?.label ?? (selection == nil ? "Ring" : "Empty") }
        return state.title ?? current?.label ?? firedLabel ?? "Ring"
    }

    private var firedLabel: String? { if case .fired(_, let label) = state.phase { label } else { nil } }

    private var detail: String {
        if onSelect != nil { return selection.map { Ring.places[$0] } ?? "Choose a slot" }
        if let detail = state.detail { return detail }
        return switch state.phase {
        case .picked(let needsClick): needsClick ? "Click to run" : "Let go to run"
        case .fired: "Done"
        default: slots.contains { $0 != nil } ? "Slide toward one" : "Add some in Controls"
        }
    }

    private var spoken: String {
        if case .blocked(let reason) = state.phase { return reason }
        return "\(title). \(detail)"
    }
}
