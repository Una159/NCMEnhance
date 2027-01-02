import SwiftUI
import UIKit
import Combine

// Only the plugin's own settings controller is presented here. Index 3 is
// a local sheet selection, never an index forwarded to the three host tabs.
@available(iOS 26.0, *)
private struct NMCloudSettingsSheet: UIViewControllerRepresentable {
    let close: () -> Void

    final class Coordinator: NSObject {
        let close: () -> Void
        init(close: @escaping () -> Void) { self.close = close }
        @objc func dismissPanel() { close() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(close: close) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let settings = NMEnhanceSettingsController(style: .insetGrouped)
        settings.navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: context.coordinator,
            action: #selector(Coordinator.dismissPanel)
        )
        return UINavigationController(rootViewController: settings)
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}
}

@available(iOS 26.0, *)
private struct NMHomeTabs: View {
    static let expectedTabCount = 4
    @Binding var selection: Int
    @State private var showingCloud = false

    private var localSelection: Binding<Int> {
        Binding(
            get: { showingCloud ? 3 : selection },
            set: { index in
                if index == 3 {
                    showingCloud = true
                } else if (0..<3).contains(index) {
                    showingCloud = false
                    selection = index
                }
            }
        )
    }

    var body: some View {
        TabView(selection: localSelection) {
            Tab("首页", systemImage: "house", value: 0) { Color.clear }
            Tab("关注", systemImage: "heart", value: 1) { Color.clear }
            Tab("我的", systemImage: "person.crop.circle", value: 2) { Color.clear }
            Tab("简易云", systemImage: "slider.horizontal.3", value: 3) { Color.clear }
        }
        .tabViewStyle(.tabBarOnly)
        .tint(Color(uiColor: .label))
        .sheet(isPresented: $showingCloud) {
            NMCloudSettingsSheet(close: { showingCloud = false })
                .presentationDragIndicator(.visible)
        }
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
@MainActor @objc(NMSystemDock) final class NMSystemDock: NSObject, UIGestureRecognizerDelegate {
    private static let shared = NMSystemDock()
    private let labels = ["首页", "关注", "我的"]
    private let state = NMHomeSelection()
    private weak var bar: UIView?
    private weak var controller: UITabBarController?
    private weak var rejected: UIView?
    private weak var miniPlayer: UIView?
    private weak var systemTab: UITabBar?

    // FLEX on 440 x 956: the 83 pt system bar contains a 62 pt platter.
    // Keep the player in its original view hierarchy and reserve its lower edge.
    private func dockRegion(in container: UIView, row: CGRect, preferred: CGFloat = 83) -> CGRect {
        let bounds = container.bounds
        var limit = max(bounds.minY, row.minY - 4)
        if let player = miniPlayer, player.window === container.window, !player.isHidden, player.alpha > 0.01 {
            let media = player.convert(player.bounds, to: container)
            if media.maxY <= row.midY && media.maxY >= row.minY - 50 {
                limit = max(limit, media.maxY + 4)
            }
        }
        let bottom = min(bounds.maxY, row.maxY + 38)
        let height = max(0, min(preferred, bottom - limit))
        return CGRect(x: bounds.minX, y: bottom - height, width: bounds.width, height: height)
    }
    private var controls = [UIControl]()
    private var originals = [(UIView, CGFloat, Bool)]()
    private var host: UIHostingController<NMHomeRoot>?
    private var pending = false
    private var ready = false
    private var observations = [NSKeyValueObservation]()
    private var enabled = false
    private var lens: UIView?
    private var slide: UIPanGestureRecognizer?
    private var measured = false
    private var cloudButton: UIButton?
    private weak var cloudPanel: UINavigationController?
    private var rowTransforms = [(UIView, CGAffineTransform, CGAffineTransform)]()
    private var rowWidth: CGFloat = 0
    private var materialItems = [UIView]()
    private var material: UIVisualEffectView?
    private var previous = ""
    private var dragOffset: CGFloat = 0
    private var note = "尚未检测"
    @objc static func dockStatus() -> String {
        guard shared.enabled else { return "关闭或尚未启动" }
        if shared.material == nil && !shared.ready && !shared.previous.isEmpty {
            return shared.note + " · 上次：" + shared.previous
        }
        return shared.note
    }

    @objc static func refresh() {
        let dock = shared
        dock.enabled = UserDefaults.standard.bool(forKey: "NCMEnhance.NativeHomeDock.v1")
        if !dock.enabled {
            dock.cancelRetries()
            dock.previous = ""
            dock.rejected = nil
            dock.detach()
            return
        }
        dock.schedule()
    }

    private var retryGeneration = 0
    private var retryPending = false

    // Coalesce appearance callbacks without postponing a ready row.
    private func schedule() {
        guard enabled, !pending else { return }
        pending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pending = false
            guard self.enabled else { return }
            self.reconcile()
            if self.host != nil || self.material != nil {
                self.cancelRetries()
            } else if !self.retryPending {
                self.retryMissingRow()
            }
        }
    }

    private func cancelRetries() {
        retryGeneration &+= 1
        retryPending = false
    }

    private func retryMissingRow() {
        retryPending = true
        let generation = retryGeneration
        let delays = [60, 180, 450, 900, 1350]
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay)) { [weak self] in
                guard let self, self.enabled, self.retryGeneration == generation else { return }
                if self.host == nil && self.material == nil && !self.pending {
                    self.reconcile()
                }
                if self.host != nil || self.material != nil || delay == delays.last {
                    self.cancelRetries()
                }
            }
        }
    }

    private var backdropDetail = ""

    private func refreshBackdrop(in container: UIView, overlay: UIView) {
        guard let tab = systemTab else { return }
        backdropDetail = "未通过底栏范围校验"
        let count = clearBackdrop(in: container, overlay: overlay)
        note = "系统 TabView · 官方背景 \(count) 层 · 四项（含简易云） · 容器 \(Int(overlay.bounds.height)) pt · 系统栏 \(Int(tab.bounds.height)) pt · " + backdropDetail
    }

    private var clearedColors = [(UIView, UIColor, Bool)]()
    private var clippedBackdrops = [(UIView, CALayer)]()

    private var retainedFills = [UIView]()

    private func restoreBackdrop() {
        for fill in retainedFills { fill.removeFromSuperview() }
        retainedFills.removeAll()
        for (view, mask) in clippedBackdrops where view.layer.mask === mask {
            view.layer.mask = nil
        }
        clippedBackdrops.removeAll()
        for (view, color, opaque) in clearedColors {
            if view.backgroundColor?.isEqual(UIColor.clear) == true { view.backgroundColor = color }
            if !view.isOpaque { view.isOpaque = opaque }
        }
        clearedColors.removeAll()
    }

    // Only operate below a verified host row. Do not hide the host itself:
    // it owns both the relay controls and the replacement TabView.
    @discardableResult
    private func clearBackdrop(in container: UIView, overlay: UIView) -> Int {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        restoreBackdrop()
        guard ready, systemTab?.items?.count == NMHomeTabs.expectedTabCount, let tab = systemTab,
              overlay.superview === container, let window = container.window,
              originals.count >= 3 else { return 0 }
        let boxes = originals.prefix(3).map { $0.0.convert($0.0.bounds, to: window) }
            .sorted { $0.midX < $1.midX }
        let controlsRow = boxes.reduce(CGRect.null) { $0.union($1) }
        guard let first = boxes.first, let last = boxes.last,
              boxes.allSatisfy({ !$0.isEmpty && abs($0.midY - first.midY) < 12 }),
              last.midX - first.midX > window.bounds.width * 0.45,
              controlsRow.height >= 24, controlsRow.height <= 100,
              (0...115).contains(window.bounds.maxY - controlsRow.midY),
              window.bounds.intersects(controlsRow) else {
            backdropDetail = "原始控件范围不符"
            return 0
        }
        // Use the visible intersection of the actual hosted bar and its overlay,
        // rather than requiring narrow original icon frames to span the screen.
        let row = tab.convert(tab.bounds, to: window)
            .intersection(overlay.convert(overlay.bounds, to: window))
            .intersection(window.bounds)
        guard !row.isNull, row.width >= window.bounds.width * 0.7, row.height >= 62,
              (0...115).contains(window.bounds.maxY - row.midY),
              row.intersects(controlsRow) else {
            backdropDetail = "系统栏与容器范围不符"
            return 0
        }
        return clearVerifiedBand(in: container, overlay: overlay, window: window,
                                 controlsRow: controlsRow, visible: row)
    }

    private func refreshNativeBand(_ container: UIView, _ effect: UIVisualEffectView) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        restoreBackdrop()
        guard (sharedRow || measured || materialItems.map({ title($0) ?? "" }) == labels), effect === material, effect.superview === container,
              let window = container.window, materialItems.count == (sharedRow ? 4 : 3),
              materialItems.allSatisfy({ $0.window === window && $0.isDescendant(of: container) && !$0.isHidden })
              else { return }
        let boxes = materialItems.map { $0.convert($0.bounds, to: window) }
        let controlsRow = boxes.reduce(CGRect.null) { $0.union($1) }
        let visible = effect.convert(effect.bounds, to: window).intersection(window.bounds)
        guard visible.width >= window.bounds.width * 0.65, (40...72).contains(visible.height),
              (0...105).contains(window.bounds.maxY - visible.midY),
              boxes[0].midX < boxes[1].midX, boxes[1].midX < boxes[2].midX,
              boxes.allSatisfy({ visible.contains(CGPoint(x: $0.midX, y: $0.midY)) &&
                  abs($0.midY - visible.midY) <= 12 }) else {
            note = "原生底栏 · 布局变化，已还原背景"
            return
        }
        let count = clearVerifiedBand(in: container, overlay: effect, window: window,
                                      controlsRow: controlsRow, visible: visible)
        let slots = sharedRow ? "四项共存 · " + sharedMaterialName : (cloudButton == nil ? "三项" : "四项")
        note = "原生底栏 · " + slots + " · 背景 " + String(count) + " 层 · " + backdropDetail
    }

    private func clearVerifiedBand(in container: UIView, overlay: UIView, window: UIWindow,
                                   controlsRow: CGRect, visible: CGRect) -> Int {
        let screen = window.bounds
        let top = max(screen.maxY - 132, min(visible.minY, controlsRow.minY) - 4)
        let row = CGRect(x: visible.minX, y: top, width: visible.width, height: screen.maxY - top)
        var cut = row.minY
        if let player = miniPlayer, player.window === window, !player.isHidden, player.alpha > 0.01 {
            let media = player.convert(player.bounds, to: window)
            if media.intersects(row) {
                cut = max(cut, media.maxY)
            }
        }
        guard cut < visible.maxY - 20 else {
            backdropDetail = "播放器与底栏重叠，保留原背景"
            return 0
        }
        var inspected = Set<ObjectIdentifier>()
        var evidence = [String]()
        var level: UIView? = container
        for _ in 0..<5 {
            guard let root = level, !(root is UIWindow), !(root is UIScrollView),
                  root.bounds.width + 1 >= row.width,
                  !String(describing: type(of: root)).contains("HintContainer") else { break }
            let box = root.convert(root.bounds, to: window)
            let name = String(describing: type(of: root))
            let compact = box.height <= 180
            if compact, (root === container || name == "NMHomeTabbarView" || name == "NMTabBar" || (type(of: root) == UIView.self && box.height <= 150 && abs(box.maxY - screen.maxY) <= 3)),
               box.intersects(visible), box.maxY >= controlsRow.maxY - 1,
               box.maxY > cut,
               !(root is UITabBar), !(root is UIVisualEffectView), !(root is UIStackView), let color = root.backgroundColor, color.cgColor.alpha > 0 {
                // Keep the original dynamic fill above the cut, including the player.
                // Never mask the common parent: it also owns the interactive row.
                let edge = root.convert(CGPoint(x: box.midX, y: cut), from: window).y
                let keep = min(root.bounds.height, max(0, edge - root.bounds.minY))
                if keep > 0 {
                    let fill = UIView(frame: CGRect(x: root.bounds.minX, y: root.bounds.minY,
                                                   width: root.bounds.width, height: keep))
                    fill.backgroundColor = color
                    fill.isUserInteractionEnabled = false
                    fill.accessibilityElementsHidden = true
                    fill.autoresizingMask = [.flexibleWidth]
                    root.insertSubview(fill, at: 0)
                    retainedFills.append(fill)
                }
                clearedColors.append((root, color, root.isOpaque))
                root.isOpaque = false
                root.backgroundColor = .clear
            }
            // The bottom theme can be a sibling of the controls behind several wrappers.
            // At the first screen-sized parent only inspect compact bottom siblings.
            var queue = root.subviews.prefix(48).map { ($0, 0) }
            for i in 0..<96 {
                guard i < queue.count else { break }
                let (view, depth) = queue[i]
                guard view !== overlay, view !== container, !retainedFills.contains(view), !overlay.isDescendant(of: view),
                      !view.isHidden, view.alpha > 0, !(view is UIControl), !(view is UIScrollView),
                      !(view is UITabBar), inspected.insert(ObjectIdentifier(view)).inserted else { continue }
                let kind = String(describing: type(of: view))
                if kind.contains("HintContainer") || kind.contains("TabBarMedia") || kind.contains("HostingView") { continue }
                if let player = miniPlayer, player === view || view.isDescendant(of: player) { continue }
                let rect = view.convert(view.bounds, to: window)
                guard rect.width >= row.width * 0.95, rect.height <= 180,
                      rect.intersection(row).width >= row.width * 0.9,
                      rect.intersection(row).height >= 1 else { continue }
                let themed = kind == "NMClipThemeBackgroundView" || kind == "_UIBarBackground"
                let safeAreaStrip = rect.minY >= controlsRow.maxY - 5 &&
                    abs(rect.maxY - screen.maxY) <= 2 && rect.height <= window.safeAreaInsets.bottom + 12
                guard themed || safeAreaStrip || rect.intersects(visible) else { continue }
                if evidence.count < 6 {
                    evidence.append("\(kind)[\(Int(rect.height))pt\(view.layer.mask == nil ? "" : "/已有遮罩")]")
                }
                if !themed && depth < 5 && queue.count < 96 && !(view is UIVisualEffectView) {
                    let children = view.subviews.prefix(96 - queue.count).map { ($0, depth + 1) }
                    queue.append(contentsOf: children)
                }
                guard view.layer.mask == nil,
                      !materialItems.contains(where: { $0 === view || $0.isDescendant(of: view) || view.isDescendant(of: $0) }),
                      !originals.contains(where: { $0.0.isDescendant(of: view) }) else { continue }
                if let player = miniPlayer, player.isDescendant(of: view) { continue }
                let plain = type(of: view) == UIView.self && view.subviews.isEmpty &&
                    !view.isUserInteractionEnabled && (view.backgroundColor?.cgColor.alpha ?? 0) > 0
                let blur = view as? UIVisualEffectView
                let emptyBlur = blur?.contentView.subviews.isEmpty == true && !view.isUserInteractionEnabled
                let dockParent = root === container || root is UITabBar || name == "NMHomeTabbarView" || name == "NMTabBar"
                let bottomWrapper = compact && box.maxY >= visible.maxY - 2 && box.height <= 160
                guard themed || ((dockParent || bottomWrapper) && (plain || emptyBlur)) else { continue }
                if view.isAccessibilityElement || view.gestureRecognizers?.isEmpty == false { continue }
                // Shared theme backgrounds can extend behind the mini-player.
                // Keep all pixels above the row and never replace an existing mask.
                let edge = view.convert(CGPoint(x: rect.midX, y: cut), from: window).y
                let keep = max(0, min(view.bounds.height, edge - view.bounds.minY))
                guard keep < view.bounds.height else { continue }
                let mask = CALayer()
                mask.backgroundColor = UIColor.black.cgColor
                mask.frame = CGRect(x: view.bounds.minX, y: view.bounds.minY, width: view.bounds.width, height: keep)
                view.layer.mask = mask
                clippedBackdrops.append((view, mask))
            }
            if !compact { break }
            level = root.superview
        }
        backdropDetail = evidence.isEmpty ? "未发现同行背景" : "候选 " + evidence.joined(separator: " / ")
        return clearedColors.count + clippedBackdrops.count
    }

    private func detach() {
        restoreBackdrop()
        rowWatch?.invalidate()
        rowWatch = nil
        sharedRow = false
        if enabled && (ready || material != nil) { previous = note }
        if let slide { slide.view?.removeGestureRecognizer(slide) }
        slide = nil
        lens = nil
        measured = false
        cloudButton?.removeFromSuperview()
        cloudButton = nil
        for (view, original, applied) in rowTransforms where view.transform == applied {
            view.transform = original
        }
        rowTransforms.removeAll()
        material?.removeFromSuperview()
        materialItems.removeAll()
        material = nil
        ready = false
        observations.removeAll()
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()
        host = nil
        systemTab = nil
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
        if let button = item as? UIButton, let text = button.currentTitle, labels.contains(text) { return text }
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

    // FLEX: three contiguous 127.893 x 49 pt buttons on a 440 pt screen.
    // Match proportions and the visible labels, never a full-screen overlay.
    private func measuredRow(_ buttons: [UIButton], _ captions: [UILabel], _ window: UIWindow) -> [UIView]? {
        let centers: [CGFloat] = [0.207, 0.498, 0.789]
        var row = [UIView]()
        for (index, name) in labels.enumerated() {
            let matches = buttons.filter { button in
                let r = button.convert(button.bounds, to: window)
                guard abs(r.midX / window.bounds.width - centers[index]) < 0.055 else { return false }
                if let text = title(button) { return text == name }
                return captions.contains { label in
                    let box = label.convert(label.bounds, to: window)
                    return label.text == name && r.contains(CGPoint(x: box.midX, y: box.midY))
                }
            }
            guard matches.count == 1 else { return nil }
            row.append(matches[0])
        }
        return row
    }

    private func updateLens(_ preview: Int? = nil, animated: Bool = true) {
        guard let effect = material, let lens else { return }
        guard let index = preview ?? selected(), controls.indices.contains(index) else {
            lens.isHidden = true
            return
        }
        let r = controls[index].convert(controls[index].bounds, to: effect)
        let frame = CGRect(x: r.minX + 2, y: 3, width: max(1, r.width - 4), height: max(1, effect.bounds.height - 6))
        let animate = animated && !lens.isHidden && !UIAccessibility.isReduceMotionEnabled
        lens.isHidden = false
        lens.layer.cornerRadius = frame.height / 2
        if animate {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: { lens.frame = frame })
        } else { lens.frame = frame }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === slide, let effect = material else { return false }
        return effect.bounds.contains(touch.location(in: effect)) && controls.contains {
            $0.bounds.contains(touch.location(in: $0))
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, pan === slide,
              let effect = material, selected() != nil else { return false }
        let speed = pan.velocity(in: effect)
        let point = pan.location(in: effect)
        let delta = pan.translation(in: effect)
        return abs(speed.x) > 2 * abs(speed.y) &&
            effect.bounds.contains(CGPoint(x: point.x - delta.x, y: point.y - delta.y))
    }

    @objc private func dragDock(_ pan: UIPanGestureRecognizer) {
        guard let effect = material, controls.count == 3, pan === slide else { return }
        let point = pan.location(in: effect)
        if pan.state == .began { dragOffset = 0 }
        guard effect.bounds.insetBy(dx: -10, dy: -8).contains(point) else { updateLens(); return }
        let centers = controls.map { $0.convert($0.bounds, to: effect).midX }
        switch pan.state {
        case .began, .changed:
            guard let lens else { return }
            if pan.state == .began {
                let start = point.x - pan.translation(in: effect).x
                dragOffset = lens.frame.contains(CGPoint(x: start, y: lens.center.y)) ? lens.center.x - start : 0
                if let visible = lens.layer.presentation() { lens.center.x = visible.position.x }
                lens.layer.removeAllAnimations()
            }
            // Keep the original grab point between detents, even on a very slow drag.
            lens.center.x = min(centers[2], max(centers[0], point.x + dragOffset))
        case .ended:
            let release = point.x + dragOffset
            guard let index = centers.indices.min(by: { abs(centers[$0] - release) < abs(centers[$1] - release) }) else { return }
            updateLens(index)
            let item = controls[index]
            if let current = selected(), current != index, item.isEnabled, item.window != nil,
               item.allControlEvents.contains(.touchUpInside) {
                item.sendActions(for: .touchUpInside)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.updateLens() }
        default: updateLens()
        }
    }

    // Find the nearest common container, even when each item has its own wrapper.
    @objc private func closeCloud() {
        cloudPanel?.dismiss(animated: true)
    }

    @objc private func openCloud() {
        guard let bar, bar.window != nil, let parent = owner(bar),
              parent.presentedViewController == nil, cloudPanel == nil else { return }
        let settings = NMEnhanceSettingsController(style: .insetGrouped)
        settings.navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close, target: self, action: #selector(closeCloud))
        let panel = UINavigationController(rootViewController: settings)
        cloudPanel = panel
        parent.present(panel, animated: true)
    }

    // Keep the original three targets and their actions. The fourth slot belongs
    // only to our panel and must never be sent to the host as selectedIndex 3.
    private func installCloudButton(in container: UIView, frame: CGRect, items: [UIView], foreground: [UIView]) -> Bool {
        let width = frame.width / CGFloat(NMHomeTabs.expectedTabCount)
        guard width >= 52, frame.height >= 40, owner(container) != nil else { return false }
        let boxes = items.map { $0.convert($0.bounds, to: container) }
        var roots = [UIView]()
        for item in foreground {
            var root = item
            while let parent = root.superview, parent !== container, parent.isDescendant(of: container) {
                let box = parent.convert(parent.bounds, to: container)
                if box.width > frame.width * 0.4 || box.height > frame.height + 12 { break }
                root = parent
            }
            if !roots.contains(root) { roots.append(root) }
        }
        // Some builds put the follow badge and icons beside the transparent buttons.
        for view in container.subviews where !roots.contains(view) {
            let r = view.frame
            guard frame.contains(CGPoint(x: r.midX, y: r.midY)), r.height <= 32,
                  r.width <= 32, !view.isUserInteractionEnabled else { continue }
            if view is UIImageView || (r.width <= 16 && boxes[1].contains(view.center)) {
                roots.append(view)
            }
        }
        var plans = [(UIView, CGAffineTransform, CGAffineTransform)]()
        for view in roots {
            guard let parent = view.superview, view.transform.isIdentity else { return false }
            let r = view.convert(view.bounds, to: container)
            guard let i = boxes.indices.min(by: { abs(boxes[$0].midX - r.midX) < abs(boxes[$1].midX - r.midX) }) else { return false }
            let center = frame.minX + (CGFloat(i) + 0.5) * width
            let point = CGPoint(x: view is UILabel ? center : center + r.midX - boxes[i].midX, y: r.midY)
            let dx = container.convert(point, to: parent).x - view.center.x
            let scale = min(1, (width - (view is UILabel ? 6 : 0)) / max(1, r.width))
            plans.append((view, view.transform, CGAffineTransform(translationX: dx, y: 0).scaledBy(x: scale, y: 1)))
        }
        let button = UIButton(type: .system)
        button.setTitle("简易云", for: .normal)
        button.setTitleColor(.label, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        button.accessibilityIdentifier = "NCMEnhance.cloudTab"
        button.frame = CGRect(x: frame.maxX - width, y: frame.minY, width: width, height: frame.height)
        button.addTarget(self, action: #selector(openCloud), for: .touchUpInside)
        rowTransforms = plans
        rowWidth = container.bounds.width
        for (view, _, transform) in plans { view.transform = transform }
        // Never leave the fourth action over a clipped or unmoved title.
        let aligned = foreground.allSatisfy { view in
            let r = view.convert(view.bounds, to: container)
            let slot = (r.midX - frame.minX) / width
            guard slot >= 0, slot < 3, abs(slot - floor(slot) - 0.5) < 0.12 else { return false }
            if let parent = view.superview, parent.clipsToBounds,
               !parent.bounds.contains(view.convert(view.bounds, to: parent).insetBy(dx: 1, dy: 1)) { return false }
            return true
        }
        guard aligned else {
            for (view, original, _) in plans { view.transform = original }
            rowTransforms.removeAll()
            return false
        }
        container.addSubview(button)
        cloudButton = button
        return true
    }

    private func installItems(_ items: [UIView], in window: UIWindow, preserve: Bool = false, captions: [UILabel] = []) -> Bool {
        guard items.count == 3 else { return false }
        let sorted = items.sorted { $0.convert($0.bounds, to: window).midX < $1.convert($1.bounds, to: window).midX }
        let rects = sorted.map { $0.convert($0.bounds, to: window) }
        guard let first = rects.first, rects.allSatisfy({ abs($0.midY - first.midY) < 10 }),
              rects[2].midX - first.midX > window.bounds.width * 0.45 else { return false }
        var ancestor = sorted[0].superview
        while let a = ancestor, !sorted.allSatisfy({ $0.isDescendant(of: a) }) { ancestor = a.superview }
        guard let container = ancestor, container.bounds.height <= 180,
              container.bounds.width > window.bounds.width * 0.7 else { return false }
        if hasExtraAction(in: container, base: sorted) {
            note = "发现其他底栏入口 · 保留原布局"
            return true
        }
        let row = sorted.map { $0.convert($0.bounds, to: container) }.reduce(CGRect.null) { $0.union($1) }
        let height = min(62, max(46, row.height), container.bounds.height)
        let frame = CGRect(x: 12, y: max(0, min(row.midY - height / 2, container.bounds.height - height)),
                           width: container.bounds.width - 24, height: height)
        let slot = dockRegion(in: container, row: row)
        let buttons = sorted.compactMap { $0 as? UIControl }
        if !preserve, slot.height >= 62, container !== rejected, buttons.count == 3, let parent = owner(container),
           buttons.map({ title($0) ?? "" }) == labels,
           buttons.allSatisfy({ $0.isEnabled && $0.allControlEvents.contains(.touchUpInside) }) {
            controls = buttons
            if selected() != nil && mount(container, parent, nested: buttons, region: slot) { return true }
            controls.removeAll()
        }
        // Preserve the original responder chain for gesture-driven items.
        var branches = [UIView]()
        // FLEX shows label and button frames in nearly identical coordinates.
        // Place glass behind both branches even if the tap targets are transparent.
        var foreground = sorted
        // Titles may be siblings of the entire button strip. The account
        // title can be personalized, so match geometry after row recognition.
        var canSplit = true
        if preserve {
            var scope = container
            for _ in 0..<3 {
                guard let parent = scope.superview, !(parent is UIWindow), !(parent is UIScrollView),
                      parent.bounds.height <= 180 else { break }
                scope = parent
            }
            var nodes = [scope]
            var matched = Set<Int>()
            for n in 0..<240 {
                guard n < nodes.count else { break }
                let node = nodes[n]
                guard !node.isHidden, node.alpha > 0.01, !(node is UIScrollView) else { continue }
                if let label = node as? UILabel, let text = label.text, !text.isEmpty {
                    let box = label.convert(label.bounds, to: window)
                    guard (10...36).contains(box.height), box.width <= rects[0].width + 4,
                          let index = rects.firstIndex(where: {
                              abs($0.midX - box.midX) < 16 && abs($0.midY - box.midY) < 14
                          }) else { continue }
                    matched.insert(index)
                    if !sorted.contains(where: { label.isDescendant(of: $0) }) { foreground.append(label) }
                } else {
                    nodes += node.subviews.prefix(max(0, 240 - nodes.count))
                }
            }
            canSplit = matched.count == 3
        }
        // A measured row already has verified native titles and tap targets.
        // Keep these controls in the responder chain instead of covering them.
        for item in foreground where item.isDescendant(of: container) {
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
        watchRow()
        let hasCloud = canSplit && installCloudButton(in: container, frame: frame, items: sorted, foreground: foreground)
        let cloudState = hasCloud ? " · 简易云已添加" : " · 简易云布局不兼容"
        if preserve {
            measured = true
            controls = buttons
            refreshNativeBand(container, effect)
            for delay in [100, 450, 1200] {
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay)) { [weak self, weak effect, weak container] in
                    guard let self, let effect, let container, self.material === effect else { return }
                    if self.hasExtraAction(in: container, base: self.materialItems) {
                        self.schedule()
                        return
                    }
                    self.refreshNativeBand(container, effect)
                }
            }
            note = "UIButton × 3 · 同行文字 \(foreground.count - sorted.count) · " + String(describing: type(of: container)) + cloudState
            guard selected() != nil, buttons.allSatisfy({ $0.isEnabled && $0.allControlEvents.contains(.touchUpInside) }) else {
                note += " · 仅背景（选中状态或点击事件未确认）"
                return true
            }
            #if compiler(>=6.2)
            let glass = UIGlassEffect(style: .regular)
            glass.isInteractive = false
            let indicator = UIVisualEffectView(effect: glass)
            #else
            let indicator = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
            #endif
            indicator.clipsToBounds = true
            indicator.isUserInteractionEnabled = false
            effect.contentView.addSubview(indicator)
            lens = indicator
            updateLens(animated: false)
            let pan = UIPanGestureRecognizer(target: self, action: #selector(dragDock(_:)))
            pan.delegate = self
            pan.maximumNumberOfTouches = 1
            container.addGestureRecognizer(pan)
            slide = pan
            observations = buttons.map { button in
                button.observe(\.isSelected, options: [.new]) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.schedule() }
                }
            }
            note += " · 原生控件跟手"
            return true
        }
        refreshNativeBand(container, effect)
        note = "NETabbarItemView × 3 · 原按钮保留 · 背景已插入 · " + String(describing: type(of: container)) + cloudState
        return true
    }

    // The fourth action may be supplied by another extension. Do not bind it
    // to our settings, synthesize taps, or replace its selection semantics.
    private var sharedMaterialName = ""
    private func sharedGlassFrame(in container: UIView, items: [UIView]) -> CGRect? {
        guard items.count == 4, let window = container.window else { return nil }
        let bounds = container.bounds
        let boxes = items.map { $0.convert($0.bounds, to: container) }
        let row = boxes.reduce(CGRect.null) { $0.union($1) }
        var top = bounds.minY
        if let player = miniPlayer, player.window === window, !player.isHidden, player.alpha > 0.01 {
            let media = player.convert(player.bounds, to: container)
            if media.intersects(bounds) && media.minY < row.midY { top = max(top, media.maxY + 3) }
        }
        let height = min(bounds.maxY - top, min(62, max(48, row.height + 4)))
        guard height >= 40, bounds.width > 100 else { return nil }
        let y = max(top, min(row.midY - height / 2, bounds.maxY - height))
        let frame = CGRect(x: bounds.minX + 10, y: y, width: bounds.width - 20, height: height)
        guard boxes.allSatisfy({ frame.contains(CGPoint(x: $0.midX, y: $0.midY)) &&
            abs($0.midY - frame.midY) <= 12 }) else { return nil }
        return frame
    }

    private var sharedRow = false
    private var rowWatch: Timer?

    private func watchRow() {
        rowWatch?.invalidate()
        let timer = Timer(timeInterval: 1.25, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.enabled, let bar = self.bar, let window = bar.window,
                      window.windowScene?.activationState == .foregroundActive else { return }
                let base = self.materialItems.isEmpty ? self.originals.prefix(3).map { $0.0 } : self.materialItems
                guard base.count >= 3 else { return }
                if self.sharedRow {
                    if base.contains(where: { $0.window !== window || $0.isHidden || $0.alpha < 0.01 }) ||
                       self.sharedGlassFrame(in: bar, items: base) != self.material?.frame {
                        self.schedule()
                    }
                } else if self.hasExtraAction(in: bar, base: base) {
                    self.schedule()
                }
            }
        }
        timer.tolerance = 0.25
        rowWatch = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func hasExtraAction(in container: UIView, base: [UIView]) -> Bool {
        guard base.count == 3, let window = container.window else { return false }
        if let tab = container as? UITabBar, (tab.items?.count ?? 0) > 3 { return true }
        let row = base.map { $0.convert($0.bounds, to: window) }.reduce(CGRect.null) { $0.union($1) }
        var root = container
        for _ in 0..<3 {
            guard let parent = root.superview, parent.bounds.height <= 185,
                  !(parent is UIScrollView), !(parent is UIWindow) else { break }
            root = parent
        }
        var queue = [root]
        for index in 0..<180 {
            guard index < queue.count else { break }
            let node = queue[index]
            guard !node.isHidden, node.alpha > 0.01, node !== cloudButton, node !== material,
                  node !== host?.viewIfLoaded, node !== miniPlayer, !(node is UIScrollView),
                  !base.contains(where: { node === $0 || node.isDescendant(of: $0) }) else { continue }
            let box = node.convert(node.bounds, to: window)
            if node !== root, node.isUserInteractionEnabled,
               (24...86).contains(box.height), box.width >= 24, box.width <= window.bounds.width * 0.4,
               abs(box.midY - row.midY) <= 16, box.intersects(window.bounds),
               !base.contains(where: { $0.isDescendant(of: node) }),
               node is UIControl || String(describing: type(of: node)) == "NETabbarItemView" ||
               node.gestureRecognizers?.contains(where: { $0 is UITapGestureRecognizer && $0.isEnabled }) == true {
                return true
            }
            queue += node.subviews.prefix(180 - queue.count)
        }
        return false
    }

    private func installSharedRow(_ items: [UIView], window: UIWindow) -> Bool {
        guard items.count == 4 else { return false }
        let sorted = items.sorted { $0.convert($0.bounds, to: window).midX < $1.convert($1.bounds, to: window).midX }
        let boxes = sorted.map { $0.convert($0.bounds, to: window) }
        let width = window.bounds.width
        guard boxes.allSatisfy({ abs($0.midY - boxes[0].midY) <= 10 && (32...80).contains($0.height) }),
              (10...100).contains(window.bounds.maxY - boxes[0].midY),
              (1..<4).allSatisfy({ (0.15...0.34).contains((boxes[$0].midX - boxes[$0-1].midX) / width) }),
              boxes[3].midX - boxes[0].midX > width * 0.59 else { return false }
        var ancestor = sorted[0].superview
        while let parent = ancestor, !sorted.allSatisfy({ $0.isDescendant(of: parent) }) { ancestor = parent.superview }
        guard let container = ancestor, container.bounds.height <= 180,
              container.bounds.width >= width * 0.75, !(container is UIScrollView) else { return false }
        let name = String(describing: type(of: container))
        let known = sorted.compactMap { title($0) }
        guard name == "NMHomeTabbarView" || name == "NMTabBar" || container is UITabBar ||
              sorted.allSatisfy({ String(describing: type(of: $0)) == "NETabbarItemView" }) ||
              (known.contains("首页") && known.contains("关注")) else { return false }
        guard let frame = sharedGlassFrame(in: container, items: sorted),
              let anchor = container.subviews.first(where: { branch in
                  if sorted.contains(where: { $0 === branch || $0.isDescendant(of: branch) }) { return true }
                  let box = branch.convert(branch.bounds, to: container)
                  return (branch is UILabel || branch is UIImageView) && box.width < frame.width * 0.4 &&
                      frame.contains(CGPoint(x: box.midX, y: box.midY))
              }) else { return false }
        #if compiler(>=6.2)
        let glass = UIGlassEffect(style: .regular)
        glass.isInteractive = false
        let effect = UIVisualEffectView(effect: glass)
        sharedMaterialName = "系统液态玻璃"
        #else
        let effect = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        sharedMaterialName = "兼容模糊"
        #endif
        effect.frame = frame
        effect.backgroundColor = .clear
        effect.isOpaque = false
        effect.layer.cornerCurve = .continuous
        effect.layer.cornerRadius = frame.height / 2
        effect.clipsToBounds = true
        effect.isUserInteractionEnabled = false
        effect.accessibilityElementsHidden = true
        effect.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        container.insertSubview(effect, belowSubview: anchor)
        sharedRow = true
        materialItems = sorted
        material = effect
        bar = container
        rowWidth = container.bounds.width
        refreshNativeBand(container, effect)
        for delay in [120, 500] {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay)) { [weak self, weak effect] in
                guard let self, let effect, self.sharedRow, self.material === effect else { return }
                self.schedule()
            }
        }
        watchRow()
        return true
    }

    private func reconcile() {
        if !sharedRow, let bar {
            let base = materialItems.isEmpty ? originals.prefix(3).map { $0.0 } : materialItems
            if hasExtraAction(in: bar, base: base) { detach() }
        }
        if let material, let bar, material.superview === bar, bar.window != nil,
           (!sharedRow || (rowWidth == bar.bounds.width && materialItems.allSatisfy({ $0.alpha > 0.01 }))),
           (cloudButton == nil || (cloudButton?.superview === bar && rowWidth == bar.bounds.width && rowTransforms.allSatisfy({ $0.0.transform == $0.2 }))),
           materialItems.count == (sharedRow ? 4 : 3), materialItems.allSatisfy({ $0.isDescendant(of: bar) && !$0.isHidden }) {
            if sharedRow {
                guard let frame = sharedGlassFrame(in: bar, items: materialItems) else {
                    detach()
                    note = "保留四项原生底栏 · 播放器空间不足"
                    return
                }
                if material.frame != frame {
                    material.frame = frame
                    material.layer.cornerRadius = frame.height / 2
                }
            }
            if measured { updateLens() }
            refreshNativeBand(bar, material)
            return
        }
        if let bar, let host, bar.window != nil, host.view.superview === bar,
           controls.allSatisfy({ $0.isDescendant(of: bar) }), let index = selected() {
            if ready, controls.count == 3, let tab = systemTab {
                let row = controls.map { $0.convert($0.bounds, to: bar) }.reduce(CGRect.null) { $0.union($1) }
                let region = dockRegion(in: bar, row: row, preferred: max(83, tab.bounds.height))
                if tab.items?.count != NMHomeTabs.expectedTabCount || region.height < 62 {
                    rejected = bar
                    detach()
                    schedule()
                    return
                }
                if host.view.frame != region { host.view.frame = region }
            }
            if ready { refreshBackdrop(in: bar, overlay: host.view) }
            if state.index != index { state.index = index }
            return
        }
        detach()
        if rejected == nil { note = "等待首页窗口" }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap { $0.windows }
        let appWindows = windows.filter {
            !$0.isHidden && $0.alpha > 0.01 && $0.windowLevel == .normal &&
            $0.rootViewController?.viewIfLoaded?.window === $0 &&
            !NSStringFromClass(type(of: $0)).lowercased().contains("flex")
        }
        guard let window = appWindows.first(where: { $0.isKeyWindow }) ?? appWindows.first else { return }
        // Include siblings of the root controller and inspect bottom branches first.
        miniPlayer = nil
        var queue: [UIView] = [window]
        var rowActions = [UIView]()
        var buttons = [UIButton]()
        var captions = [UILabel]()
        var candidates = [UIView]()
        var items = [UIView]()
        for i in 0..<1400 {
            guard i < queue.count else { break }
            let v = queue[i]
            guard !v.isHidden, v.alpha > 0.01, v.window === window else { continue }
            let name = String(describing: type(of: v))
            let rect = v.convert(v.bounds, to: window)
            let bottom = window.bounds.maxY - rect.midY
            if name == "NMTabBarMediaBaseFloatingView", (32...64).contains(rect.height),
               (60...170).contains(bottom), rect.intersects(window.bounds) {
                miniPlayer = v
            }
            if (12...94).contains(bottom), rect.intersects(window.bounds) {
                if (v is UIControl || v.gestureRecognizers?.contains(where: { $0 is UITapGestureRecognizer }) == true),
                   (32...80).contains(rect.height), (0.08...0.36).contains(rect.width / window.bounds.width),
                   !rowActions.contains(where: { v.isDescendant(of: $0) }) { rowActions.append(v) }
                if let b = v as? UIButton, (39...61).contains(rect.height),
                   (0.22...0.36).contains(rect.width / window.bounds.width) { buttons.append(b) }
                if let label = v as? UILabel, labels.contains(label.text ?? "") { captions.append(label) }
            }
            if name == "NETabbarItemView", (8...100).contains(bottom), rect.intersects(window.bounds) {
                items.append(v)
            }
            if v !== rejected && (name == "NMHomeTabbarView" || name == "NMTabBar" || v is UITabBar),
               rect.width >= window.bounds.width * 0.75, (40...108).contains(rect.height),
               abs(rect.maxY - window.bounds.maxY) <= 44 { candidates.append(v) }
            if v is UIScrollView && rect.maxY < window.bounds.maxY - 100 { continue }
            if queue.count < 1400 {
                let children = v.subviews.reversed().prefix(1400 - queue.count)
                for child in children {
                    if child.clipsToBounds && child.convert(child.bounds, to: window).maxY < window.bounds.maxY - 110 { continue }
                    queue.append(child)
                }
            }
        }
        // Deep feed trees can exhaust the traversal budget before reaching the dock.
        for x: CGFloat in [0.207, 0.498, 0.789] {
            for offset: CGFloat in [28, 48, 68, 88] {
                let point = CGPoint(x: window.bounds.width * x, y: window.bounds.maxY - offset)
                var current = window.hitTest(point, with: nil)
                while let view = current {
                    if let button = view as? UIButton, !buttons.contains(button),
                       (39...61).contains(button.bounds.height),
                       (0.22...0.36).contains(button.bounds.width / window.bounds.width) {
                        buttons.append(button)
                    }
                    current = view.superview
                }
            }
        }
        if installSharedRow(items, window: window) { return }
        // Group by vertical position so player controls cannot inflate the count.
        for anchor in rowActions.prefix(24) {
            let y = anchor.convert(anchor.bounds, to: window).midY
            let peers = rowActions.filter { abs($0.convert($0.bounds, to: window).midY - y) <= 10 }
            if installSharedRow(peers, window: window) { return }
        }
        if items.count >= 4 || candidates.contains(where: { (($0 as? UITabBar)?.items?.count ?? 0) >= 4 }) {
            note = "保留已有多项底栏 · 未覆盖"
            return
        }
        if let row = measuredRow(buttons, captions, window),
           installItems(row, in: window, preserve: true, captions: captions) { return }
        if installItems(items, in: window) { return }
        for v in candidates {
            if let parent = owner(v), mount(v, parent) { return }
        }
        note = "未接管 · UIButton × \(buttons.count) · 标签 \(captions.count) · NETabbarItemView × \(items.count) · 候选底栏 \(candidates.count) · 扫描 \(queue.count)"
    }

    private func mount(_ v: UIView, _ parent: UIViewController, nested: [UIControl]? = nil, region: CGRect? = nil, captions: [UIView] = []) -> Bool {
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
        let row = targets.map { $0.convert($0.bounds, to: v) }.reduce(CGRect.null) { $0.union($1) }
        let initial = region ?? dockRegion(in: v, row: row)
        guard initial.height >= 62 else { detach(); return false }
        if hasExtraAction(in: v, base: targets) { detach(); note = "保留其他底栏入口"; return true }
        state.index = index
        let child = UIHostingController(rootView: NMHomeRoot(state: state, select: { [weak self] in self?.select($0) }))
        bar = v
        host = child
        parent.addChild(child)
        child.safeAreaRegions = []
        child.view.backgroundColor = .clear
        child.view.isOpaque = false
        child.view.tintColor = .label
        child.view.frame = initial
        child.view.autoresizingMask = region == nil ? [.flexibleWidth, .flexibleHeight] : [.flexibleWidth, .flexibleTopMargin]
        child.view.isUserInteractionEnabled = false
        child.view.alpha = 0
        child.view.clipsToBounds = true
        v.addSubview(child.view)
        child.didMove(toParent: parent)
        // Check on the next main turn, allowing late SwiftUI layout without delaying a ready bar.
        for delay in [0, 32, 96, 250] {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay)) { [weak self, weak child, weak v] in
                guard let self, let child, let v, self.host === child, !self.ready else { return }
                child.view.layoutIfNeeded()
                var stack: [UIView] = [child.view]
                var found: UITabBar?
                while let node = stack.popLast() {
                    if node.isHidden || (node !== child.view && node.alpha < 0.01) { continue }
                    if let tab = node as? UITabBar, tab.items?.count == NMHomeTabs.expectedTabCount, tab.bounds.width >= v.bounds.width * 0.7, tab.bounds.height >= 62,
                       tab.convert(tab.bounds, to: child.view).intersection(child.view.bounds).height >= 62 { found = tab; break }
                    stack += node.subviews
                }
                guard let found, v.window != nil, targets.allSatisfy({ $0.isDescendant(of: v) }) else {
                    if delay < 250 { return }
                    self.rejected = v
                    self.detach()
                    self.schedule()
                    return
                }
                if self.hasExtraAction(in: v, base: targets) {
                    self.detach()
                    self.schedule()
                    return
                }
                self.watchRow()
                let hidden = targets + captions.filter { $0.isDescendant(of: v) }
                self.originals = hidden.map { ($0, $0.alpha, $0.accessibilityElementsHidden) }
                for item in hidden { item.alpha = 0; item.accessibilityElementsHidden = true }
                child.view.alpha = 1
                child.view.isUserInteractionEnabled = true
                self.ready = true
                self.systemTab = found
                self.refreshBackdrop(in: v, overlay: child.view)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, weak child, weak v] in
                    guard let self, let child, let v, self.ready, self.host === child,
                          child.view.superview === v, v.window != nil else { return }
                    self.refreshBackdrop(in: v, overlay: child.view)
                }
                if self.controls.count == 3 {
                    self.observations = self.controls.map { button in
                        button.observe(\.isSelected, options: [.new]) { [weak self] _, _ in
                            DispatchQueue.main.async { self?.schedule() }
                        }
                    }
                } else if let vc = self.controller {
                    self.observations = [vc.observe(\.selectedIndex, options: [.new]) { [weak self] _, _ in
                        DispatchQueue.main.async { self?.schedule() }
                    }]
                }
            }
        }
        return true
    }
}

