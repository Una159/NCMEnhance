import SwiftUI
import UIKit
import Combine

@available(iOS 26.0, *)
private struct NMHomeTabs: View {
    @Binding var selection: Int
    var body: some View {
        TabView(selection: $selection) {
            Tab("首页", systemImage: "house", value: 0) { Color.clear }
            Tab("关注", systemImage: "heart", value: 1) { Color.clear }
            Tab("我的", systemImage: "person.crop.circle", value: 2) { Color.clear }
        }
        .tabViewStyle(.tabBarOnly)
    }
}

@available(iOS 26.0, *)
@MainActor private final class NMHomeSelection: ObservableObject {
    @Published var index = 0
}

@available(iOS 26.0, *)
private struct NMHomeRoot: View {
    @ObservedObject var state: NMHomeSelection
    let select: (Int) -> Void
    var body: some View {
        NMHomeTabs(selection: Binding(get: { state.index }, set: select))
    }
}

@available(iOS 26.0, *)
@MainActor @objc(NMSystemDock) final class NMSystemDock: NSObject {
    private static let shared = NMSystemDock()
    private let labels = ["首页", "关注", "我的"]
    private let state = NMHomeSelection()
    private weak var bar: UIView?
    private weak var controller: UITabBarController?
    private weak var rejected: UIView?
    private var controls = [UIControl]()
    private var originals = [(UIView, CGFloat, Bool)]()
    private var host: UIHostingController<NMHomeRoot>?
    private var pending = false
    private var ready = false
    private var observations = [NSKeyValueObservation]()
    private var enabled = false
    private var materialItems = [UIView]()
    private var material: UIVisualEffectView?
    private var note = "尚未检测"
    @objc static func dockStatus() -> String {
        shared.enabled ? shared.note : "关闭或尚未启动"
    }

    @objc static func refresh() {
        let dock = shared
        dock.enabled = UserDefaults.standard.bool(forKey: "NCMEnhance.NativeHomeDock.v1")
        if !dock.enabled {
            dock.rejected = nil
            dock.detach()
            return
        }
        dock.schedule()
        if dock.host == nil && dock.material == nil && !dock.retryPending {
            dock.retryPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                dock.retryPending = false
                if dock.enabled && dock.host == nil && dock.material == nil { dock.schedule() }
            }
        }
    }

    private var retryPending = false
    private func schedule() {
        guard enabled, !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.pending = false
            if self.enabled { self.reconcile() }
        }
    }

    private func detach() {
        material?.removeFromSuperview()
        materialItems.removeAll()
        material = nil
        ready = false
        observations.removeAll()
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()
        host = nil
        for (view, alpha, accessibility) in originals {
            view.alpha = alpha
            view.accessibilityElementsHidden = accessibility
        }
        originals.removeAll()
        controls.removeAll()
        bar = nil
        controller = nil
    }

    private func owner(_ view: UIView) -> UIViewController? {
        var next = view.next
        while let responder = next {
            if let vc = responder as? UIViewController { return vc }
            next = responder.next
        }
        return nil
    }

    private func title(_ item: UIView) -> String? {
        if let label = item.accessibilityLabel, labels.contains(label) { return label }
        var queue = item.subviews
        for i in 0..<24 {
            guard i < queue.count else { break }
            if let text = (queue[i] as? UILabel)?.text, labels.contains(text) { return text }
            queue += queue[i].subviews.prefix(12)
        }
        return nil
    }

    private func selected() -> Int? {
        if let vc = controller, vc.viewControllers?.count == 3, labels.indices.contains(vc.selectedIndex) {
            return vc.selectedIndex
        }
        let indices = controls.indices.filter { controls[$0].isSelected || controls[$0].accessibilityTraits.contains(.selected) }
        return indices.count == 1 ? indices.first : nil
    }

    private func select(_ index: Int) {
        guard ready, labels.indices.contains(index), let bar, bar.window != nil else { return }
        if controls.count == 3 {
            let control = controls[index]
            guard control.isEnabled, control.isDescendant(of: bar) else { detach(); return }
            control.sendActions(for: .touchUpInside)
        } else if let vc = controller, let pages = vc.viewControllers, pages.count == 3 {
            let page = pages[index]
            guard vc.delegate?.tabBarController?(vc, shouldSelect: page) ?? true else { return }
            vc.selectedIndex = index
            if vc.selectedViewController === page { vc.delegate?.tabBarController?(vc, didSelect: page) }
        } else { detach(); return }
        state.index = index
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak bar] in
            guard let self, let bar, self.bar === bar, self.state.index == index else { return }
            guard self.selected() == index else {
                self.rejected = bar
                self.detach()
                self.schedule()
                return
            }
        }
    }

    // Find the nearest common container, even when each item has its own wrapper.
    private func installItems(_ items: [UIView], in window: UIWindow) -> Bool {
        guard items.count == 3 else { return false }
        let sorted = items.sorted { $0.convert($0.bounds, to: window).midX < $1.convert($1.bounds, to: window).midX }
        let rects = sorted.map { $0.convert($0.bounds, to: window) }
        guard let first = rects.first, rects.allSatisfy({ abs($0.midY - first.midY) < 10 }),
              rects[2].midX - first.midX > window.bounds.width * 0.45 else { return false }
        var ancestor = sorted[0].superview
        while let a = ancestor, !sorted.allSatisfy({ $0.isDescendant(of: a) }) { ancestor = a.superview }
        guard let container = ancestor, container.bounds.height <= 180,
              container.bounds.width > window.bounds.width * 0.7 else { return false }
        let row = sorted.map { $0.convert($0.bounds, to: container) }.reduce(CGRect.null) { $0.union($1) }
        let height = min(62, max(46, row.height), container.bounds.height)
        let frame = CGRect(x: 12, y: max(0, min(row.midY - height / 2, container.bounds.height - height)),
                           width: container.bounds.width - 24, height: height)
        let buttons = sorted.compactMap { $0 as? UIControl }
        if container !== rejected, buttons.count == 3, let parent = owner(container),
           buttons.map({ title($0) ?? "" }) == labels,
           buttons.allSatisfy({ $0.isEnabled && $0.allControlEvents.contains(.touchUpInside) }) {
            controls = buttons
            if selected() != nil && mount(container, parent, nested: buttons, region: frame) { return true }
            controls.removeAll()
        }
        // Preserve the original responder chain for gesture-driven items.
        var branches = [UIView]()
        for item in sorted {
            var branch = item
            while let p = branch.superview, p !== container { branch = p }
            branches.append(branch)
        }
        guard let anchor = container.subviews.first(where: { branches.contains($0) }) else { return false }
        #if compiler(>=6.2)
        let effect = UIVisualEffectView(effect: UIGlassEffect(style: .regular))
        #else
        let effect = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        #endif
        effect.isUserInteractionEnabled = false
        effect.accessibilityElementsHidden = true
        effect.frame = frame
        effect.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        effect.layer.cornerRadius = height / 2
        effect.clipsToBounds = true
        container.insertSubview(effect, belowSubview: anchor)
        materialItems = sorted
        material = effect
        bar = container
        note = "NETabbarItemView × 3 · 原按钮保留 · 背景已插入 · " + String(describing: type(of: container))
        return true
    }

    private func reconcile() {
        if let material, let bar, material.superview === bar, bar.window != nil,
           materialItems.count == 3, materialItems.allSatisfy({ $0.isDescendant(of: bar) }) { return }
        if let bar, let host, bar.window != nil, host.view.superview === bar,
           controls.allSatisfy({ $0.isDescendant(of: bar) }), let index = selected() {
            if state.index != index { state.index = index }
            return
        }
        detach()
        if rejected == nil { note = "等待首页窗口" }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow && $0.windowLevel == .normal }),
              let root = window.rootViewController?.viewIfLoaded else { return }
        var queue = [root]
        var candidates = [UIView]()
        var items = [UIView]()
        for i in 0..<1400 {
            guard i < queue.count else { break }
            let v = queue[i]
            guard !v.isHidden, v.alpha > 0.01, v.window === window else { continue }
            let name = String(describing: type(of: v))
            let rect = v.convert(v.bounds, to: window)
            let bottom = window.bounds.maxY - rect.midY
            if name == "NETabbarItemView", (8...100).contains(bottom), rect.intersects(window.bounds) {
                items.append(v)
            }
            if v !== rejected && (name == "NMHomeTabbarView" || name == "NMTabBar" || v is UITabBar),
               rect.width >= window.bounds.width * 0.75, (40...108).contains(rect.height),
               abs(rect.maxY - window.bounds.maxY) <= 44 { candidates.append(v) }
            if v is UIScrollView && rect.maxY < window.bounds.maxY - 100 { continue }
            if queue.count < 1400 { queue += v.subviews.reversed().prefix(1400 - queue.count) }
        }
        if installItems(items, in: window) { return }
        for v in candidates {
            if let parent = owner(v), mount(v, parent) { return }
        }
        note = "未接管 · NETabbarItemView × \(items.count) · 候选底栏 \(candidates.count) · 扫描 \(queue.count)"
    }

    private func mount(_ v: UIView, _ parent: UIViewController, nested: [UIControl]? = nil, region: CGRect? = nil) -> Bool {
        var targets = [UIView]()
        let vc = (parent as? UITabBarController) ?? parent.tabBarController
        if let nested {
            controls = nested
            targets = nested
        } else if let tabs = v as? UITabBar, let vc, vc.tabBar === tabs,
           vc.viewControllers?.count == 3, tabs.items?.map({ $0.title ?? "" }) == labels {
            controller = vc
            targets = v.subviews.filter { $0 is UIControl && !$0.isHidden }
        } else {
            let items = v.subviews.compactMap { $0 as? UIControl }.filter { !$0.isHidden }
                .sorted { $0.frame.minX < $1.frame.minX }
            guard items.count == 3, items.map({ title($0) ?? "" }) == labels,
                  items.allSatisfy({ $0.allControlEvents.contains(.touchUpInside) && $0.isEnabled }) else { return false }
            controls = items
            targets = items
        }
        guard targets.count == 3, let index = selected() else { detach(); return false }
        state.index = index
        let child = UIHostingController(rootView: NMHomeRoot(state: state, select: { [weak self] in self?.select($0) }))
        bar = v
        host = child
        parent.addChild(child)
        child.view.backgroundColor = .clear
        child.view.frame = region ?? v.bounds
        child.view.autoresizingMask = region == nil ? [.flexibleWidth, .flexibleHeight] : [.flexibleWidth, .flexibleTopMargin]
        child.view.isUserInteractionEnabled = false
        child.view.alpha = 0
        v.addSubview(child.view)
        child.didMove(toParent: parent)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self, weak child, weak v] in
            guard let self, let child, let v, self.host === child else { return }
            var stack: [UIView] = [child.view]
            var found = false
            while let node = stack.popLast() {
                if node.isHidden || (node !== child.view && node.alpha < 0.01) { continue }
                if let tab = node as? UITabBar, tab.items?.count == 3, tab.bounds.width >= v.bounds.width * 0.7, tab.bounds.height >= 40,
                   tab.convert(tab.bounds, to: v).intersection(v.bounds).height >= 40 { found = true; break }
                stack += node.subviews
            }
            guard found, v.window != nil, targets.allSatisfy({ $0.isDescendant(of: v) }) else {
                self.rejected = v
                self.detach()
                self.schedule()
                return
            }
            self.originals = targets.map { ($0, $0.alpha, $0.accessibilityElementsHidden) }
            for item in targets { item.alpha = 0; item.accessibilityElementsHidden = true }
            child.view.alpha = 1
            child.view.isUserInteractionEnabled = true
            self.ready = true
            self.note = "系统 TabView 已挂载 · " + String(describing: type(of: v))
            if let vc = self.controller {
                self.observations = [vc.observe(\.selectedIndex, options: [.new]) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.schedule() }
                }]
            }
        }
        return true
    }
}

