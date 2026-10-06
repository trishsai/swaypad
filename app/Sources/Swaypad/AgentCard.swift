import AppKit
import SwaypadCore
import SwiftUI

/// Sits against the guide while the coding agent controls are up: a light for every session, and
/// whatever the finger is choosing. The pad says where you are; the card says what a click would do.
struct AgentCard: View {
    let sessions: [AgentSession]
    let selectedID: String?
    let field: FieldState
    let limits: [AgentLimit]
    /// Height there is for the message. A message that needs more is never cut, and never sent.
    var messageRoom: CGFloat = 320

    static let width = FieldView.size.width, inset: CGFloat = 16
    private static let messageFont = NSFont.systemFont(ofSize: 13)

    /// Whether every line of the message is on screen. Measured with room to spare.
    static func fits(_ text: String, in room: CGFloat) -> Bool {
        let box = NSSize(width: width - inset * 2 - 4, height: .greatestFiniteMagnitude)
        return (text as NSString).boundingRect(with: box, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: messageFont]).height * 1.06 + 8 <= room
    }

    private var selected: AgentSession? { sessions.first { $0.id == selectedID } ?? sessions.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if sessions.isEmpty {
                Text("No sessions yet. Start one in a tool that is turned on under Agents.").font(.system(size: 12)).foregroundStyle(onInkQuiet).fixedSize(horizontal: false, vertical: true)
            } else { lights }
            if let deck = field.deck { message(deck) }
            else if let files = field.files { file(files) }
            else {
                if let selected { status(selected) }
                if !limits.isEmpty { usage }
            }
        }
        .padding(Self.inset)
        .frame(width: Self.width, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Ink.base)
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(RadialGradient(colors: [(selected?.status.needsAttention == true ? coral : lamp).opacity(0.26), .clear], center: .topLeading, startRadius: 0, endRadius: Self.width * 0.8))
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(onInk.opacity(0.24)))
        .foregroundStyle(onInk).environment(\.colorScheme, .dark)
        .shadow(color: Ink.deep.opacity(0.28), radius: 18, y: 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: Lights

    /// One mark per session, in the order the finger walks them. Shape carries the status, colour only repeats it.
    private var lights: some View {
        let i = selected.flatMap { s in sessions.firstIndex { $0.id == s.id } } ?? 0
        let shown = 9, start = max(0, min(i - shown / 2, sessions.count - shown))
        return HStack(spacing: 6) {
            ForEach(Array(sessions.dropFirst(start).prefix(shown))) { s in
                let isSelected = s.id == selected?.id, needs = s.status.needsAttention
                HStack(spacing: 6) {
                    Image(systemName: s.status.symbol).font(.system(size: 10, weight: .bold)).frame(width: 12)
                    if isSelected { Text(s.project).font(.system(size: 12, weight: .semibold)).lineLimit(1) }
                }
                .padding(.horizontal, isSelected ? 10 : 6).frame(height: 24)
                .foregroundStyle(needs ? Ink.deep : isSelected ? onInk : onInkQuiet)
                .background(Capsule().fill(needs ? coral : Ink.raised))
                .overlay { if isSelected { Capsule().stroke(onInk, lineWidth: 1.5).padding(-2.5) } }
                .layoutPriority(isSelected ? 0 : 1)
            }
            if sessions.count > shown { Text("\(i + 1) of \(sessions.count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(onInkQuiet).fixedSize() }
        }
        .padding(.horizontal, 2).animation(Motion.settle, value: selected?.id)
    }

    private func status(_ s: AgentSession) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(s.status.title).font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 12)
            Text("\(s.kind.name), \(s.updatedAt.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))").font(.system(size: 11)).foregroundStyle(onInkQuiet)
        }
    }

    private var usage: some View {
        VStack(spacing: 7) {
            ForEach(limits.prefix(4)) { l in
                HStack(spacing: 10) {
                    Text("\(l.kind.name), \(l.window)").lineLimit(1).frame(width: 140, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(Ink.raised).overlay(alignment: .leading) { Capsule().fill(onInk).frame(width: max(4, g.size.width * l.remaining)) }
                    }
                    .frame(height: 4)
                    Text("\(Int((l.remaining * 100).rounded()))% left").monospacedDigit().frame(width: 62, alignment: .trailing)
                }
            }
        }
        .font(.system(size: 11)).foregroundStyle(onInkQuiet)
    }

    // MARK: Prompt

    private func message(_ d: DeckState) -> some View {
        let whole = Self.fits(d.text, in: messageRoom)
        return VStack(alignment: .leading, spacing: 10) {
            if whole {
                Text(d.text).font(.system(size: 13)).lineSpacing(1).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider().overlay(.white.opacity(0.14))
            if let reason = d.blockedReason ?? (whole ? nil : "Too long to show here in full, so it can’t be sent. Shorten it under Agents.") {
                Label { Text(reason).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.circle") }.font(.system(size: 12))
            } else {
                action("Click to send", "to \(d.targetName)\(d.targetKind.map { ", \($0.name)" } ?? "")", "\(d.index + 1) of \(d.count)")
            }
        }
    }

    // MARK: Changed file

    private func file(_ f: FileScrub) -> some View {
        let folder = (f.path as NSString).deletingLastPathComponent
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text((f.path as NSString).lastPathComponent).font(.system(size: 15, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    if !folder.isEmpty { Text(folder).font(.system(size: 11)).foregroundStyle(onInkQuiet).lineLimit(1).truncationMode(.head) }
                }
                Spacer(minLength: 8)
                Group {
                    if f.isUntracked { Text("New file") }
                    else if let a = f.added, let r = f.removed { Text("+\(a)  −\(r)").monospacedDigit() }
                    else { Text("Binary") }
                }
                .font(.system(size: 13, weight: .semibold)).fixedSize()
            }
            Divider().overlay(.white.opacity(0.14))
            action("Click to open", "all files: +\(f.totalAdded) −\(f.totalRemoved)", "\(f.index + 1) of \(f.count)")
        }
    }

    private func action(_ verb: String, _ rest: String, _ position: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(verb).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(lamp)).foregroundStyle(Ink.deep).fixedSize()
            Text(rest).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(position).font(.system(size: 11)).monospacedDigit().foregroundStyle(onInkQuiet).fixedSize()
        }
    }
}
