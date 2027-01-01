// Standalone UIKit example for an app you own or are authorized to develop.
// Build with the iOS 26+ SDK. This file is deliberately not part of any
// existing application target. It uses only documented Apple public APIs.
import UIKit

@available(iOS 26.0, *)
@MainActor
final class NativeGlassDockView: UIView {
    private let surface: UIVisualEffectView
    private let tabs = UISegmentedControl(items: ["首页", "关注", "我的"])
    private let unreadDot = UIView()
    var onSelectionChanged: ((Int) -> Void)?

    var selectedIndex: Int {
        get { tabs.selectedSegmentIndex }
        set { select(newValue, notify: false) }
    }

    var showsUnreadIndicator: Bool = true {
        didSet {
            unreadDot.isHidden = !showsUnreadIndicator
            tabs.accessibilityHint = showsUnreadIndicator ? "关注有新动态" : nil
        }
    }

    override init(frame: CGRect) {
        let glass = UIGlassEffect(style: .regular)
        glass.isInteractive = true
        surface = UIVisualEffectView(effect: glass)
        super.init(frame: frame)
        configure()
    }

    required init?(coder: NSCoder) {
        let glass = UIGlassEffect(style: .regular)
        glass.isInteractive = true
        surface = UIVisualEffectView(effect: glass)
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false
        surface.translatesAutoresizingMaskIntoConstraints = false
        addSubview(surface)
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: trailingAnchor),
            surface.topAnchor.constraint(equalTo: topAnchor),
            surface.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 57)
        ])

        // Keep UIKit's native selection animation, appearance and touch
        // handling. Do not replace its thumb with a simulated blur.
        tabs.translatesAutoresizingMaskIntoConstraints = false
        tabs.selectedSegmentIndex = 0
        tabs.apportionsSegmentWidthsByContent = false
        tabs.accessibilityLabel = "底部导航"
        tabs.accessibilityHint = "关注有新动态"
        tabs.addTarget(self, action: #selector(selectionChanged), for: .valueChanged)
        surface.contentView.addSubview(tabs)
        NSLayoutConstraint.activate([
            tabs.leadingAnchor.constraint(equalTo: surface.contentView.leadingAnchor, constant: 4),
            tabs.trailingAnchor.constraint(equalTo: surface.contentView.trailingAnchor, constant: -4),
            tabs.topAnchor.constraint(equalTo: surface.contentView.topAnchor, constant: 4),
            tabs.bottomAnchor.constraint(equalTo: surface.contentView.bottomAnchor, constant: -4)
        ])

        // Decorative notification indicator does not intercept any touches.
        unreadDot.backgroundColor = .systemRed
        unreadDot.layer.cornerRadius = 3
        unreadDot.translatesAutoresizingMaskIntoConstraints = false
        unreadDot.isUserInteractionEnabled = false
        unreadDot.isAccessibilityElement = false
        surface.contentView.addSubview(unreadDot)
        NSLayoutConstraint.activate([
            unreadDot.widthAnchor.constraint(equalToConstant: 6),
            unreadDot.heightAnchor.constraint(equalToConstant: 6),
            unreadDot.centerXAnchor.constraint(equalTo: tabs.centerXAnchor, constant: 23),
            unreadDot.topAnchor.constraint(equalTo: tabs.topAnchor, constant: 10)
        ])
    }

    private func select(_ index: Int, notify: Bool) {
        guard (0..<tabs.numberOfSegments).contains(index) else { return }
        guard tabs.selectedSegmentIndex != index else { return }
        tabs.selectedSegmentIndex = index
        if notify { onSelectionChanged?(index) }
    }

    @objc private func selectionChanged() {
        UISelectionFeedbackGenerator().selectionChanged()
        onSelectionChanged?(tabs.selectedSegmentIndex)
    }
}

@available(iOS 26.0, *)
@MainActor
final class NativeGlassDockDemoController: UIViewController {
    private let dock = NativeGlassDockView(frame: .zero)
    private let page = UILabel()
    private let background = CAGradientLayer()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        background.colors = [
            UIColor.systemPink.withAlphaComponent(0.30).cgColor,
            UIColor.systemPurple.withAlphaComponent(0.17).cgColor,
            UIColor.clear.cgColor
        ]
        background.startPoint = CGPoint(x: 0, y: 0)
        background.endPoint = CGPoint(x: 1, y: 1)
        view.layer.insertSublayer(background, at: 0)

        page.font = .preferredFont(forTextStyle: .largeTitle)
        page.adjustsFontForContentSizeCategory = true
        page.textColor = .label
        page.textAlignment = .center
        page.text = "首页"
        page.translatesAutoresizingMaskIntoConstraints = false

        // Separate native glass surface for the mock mini player.
        let playerEffect = UIGlassEffect(style: .regular)
        playerEffect.isInteractive = true
        let player = UIVisualEffectView(effect: playerEffect)
        player.translatesAutoresizingMaskIntoConstraints = false
        let musicLabel = UILabel()
        musicLabel.font = .preferredFont(forTextStyle: .subheadline)
        musicLabel.adjustsFontForContentSizeCategory = true
        musicLabel.text = "迷你播放器 · 独立示意"
        musicLabel.textColor = .label
        musicLabel.translatesAutoresizingMaskIntoConstraints = false
        player.contentView.addSubview(musicLabel)
        NSLayoutConstraint.activate([
            musicLabel.leadingAnchor.constraint(equalTo: player.contentView.leadingAnchor, constant: 18),
            musicLabel.centerYAnchor.constraint(equalTo: player.contentView.centerYAnchor)
        ])

        view.addSubview(page)
        view.addSubview(player)
        view.addSubview(dock)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            page.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            page.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            dock.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            dock.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            dock.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            player.leadingAnchor.constraint(equalTo: dock.leadingAnchor),
            player.trailingAnchor.constraint(equalTo: dock.trailingAnchor),
            player.bottomAnchor.constraint(equalTo: dock.topAnchor, constant: -9),
            player.heightAnchor.constraint(equalToConstant: 52)
        ])
        dock.onSelectionChanged = { [weak self] index in
            let names = ["首页", "关注", "我的"]
            guard names.indices.contains(index) else { return }
            self?.page.text = names[index]
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        background.frame = view.bounds
    }
}
