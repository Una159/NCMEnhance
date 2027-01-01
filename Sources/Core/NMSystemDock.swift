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

    @objc static func refresh() {
        let dock = shared
        dock.enabled = UserDefaults.standard.bool(forKey: "NCMEnhance.NativeHomeDock.v1")
        if !dock.enabled {
            dock.rejected = nil
            dock.detach()
            return
        }
        dock.schedule()
    }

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
                return
            }
        }
    }

    private func reconcile() {
        if let bar, let host, bar.window != nil, host.view.superview === bar,
           controls.allSatisfy({ $0.isDescendant(of: bar) }), let index = selected() {
            if state.index != index { state.index = index }
            return
        }
        detach()
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow && $0.windowLevel == .normal }),
              let root = window.rootViewController?.viewIfLoaded else { return }
        var queue = [root]
        for i in 0..<600 {
            guard i < queue.count else { break }
            let v = queue[i]
            guard !v.isHidden, v.alpha > 0.01, v.window === window else { continue }
            let name = String(describing: type(of: v))
            if v !== rejected && (name == "NMHomeTabbarView" || name == "NMTabBar" || v is UITabBar),
               v.bounds.width >= window.bounds.width * 0.75, (48...108).contains(v.bounds.height),
               abs(v.convert(v.bounds, to: window).maxY - window.bounds.maxY) <= 44,
               let parent = owner(v), mount(v, parent) { return }
            if !(v is UIScrollView) && queue.count < 600 { queue += v.subviews.reversed().prefix(600 - queue.count) }
        }
    }

    private func mount(_ v: UIView, _ parent: UIViewController) -> Bool {
        var targets = [UIView]()
        let vc = (parent as? UITabBarController) ?? parent.tabBarController
        if let tabs = v as? UITabBar, let vc, vc.tabBar === tabs,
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
        child.view.frame = v.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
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
            guard found, v.window != nil, targets.allSatisfy({ $0.superview === v }) else {
                self.rejected = v
                self.detach()
                return
            }
            self.originals = targets.map { ($0, $0.alpha, $0.accessibilityElementsHidden) }
            for item in targets { item.alpha = 0; item.accessibilityElementsHidden = true }
            child.view.alpha = 1
            child.view.isUserInteractionEnabled = true
            self.ready = true
            if let vc = self.controller {
                self.observations = [vc.observe(\.selectedIndex, options: [.new]) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.schedule() }
                }]
            }
        }
        return true
    }
}

