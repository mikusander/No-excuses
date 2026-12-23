import SwiftUI

struct MainTabView: View {
    let userId: String
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(AppDeepLinkRouter.self) private var deepLinkRouter
    @State private var selectedTab: AppTab = .home
    @State private var compact = false
    @State private var reselectCounts: [AppTab: Int] = [:]

    enum AppTab: String, CaseIterable {
        case home = "Home"
        case schede = "Schede"
        case storico = "Storico"
        case opzioni = "Opzioni"

        var symbol: String {
            switch self {
            case .home: "house.fill"
            case .schede: "folder.fill"
            case .storico: "clock.arrow.trianglehead.counterclockwise.rotate.90"
            case .opzioni: "gearshape.fill"
            }
        }
    }

    var body: some View {
        Group {
            if #available(iOS 26, *) {
                tabs.tabBarMinimizeBehavior(.onScrollDown)
            } else {
                tabs
                    .environment(\.compactPhoneBar, $compact)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        PhoneTabBar(
                            selection: $selectedTab,
                            compact: compact,
                            pendingSyncCount: syncManager.totalPendingCount,
                            onReselect: { tab in
                                reselectCounts[tab, default: 0] += 1
                                Haptics.selection()
                            }
                        )
                    }
                    .onChange(of: selectedTab) { compact = false }
            }
        }
        .tint(AppTheme.accent)
        .sensoryFeedback(.selection, trigger: selectedTab)
        .onChange(of: deepLinkRouter.pendingRoute, initial: true) { _, route in
            guard let route else { return }
            switch route {
            case .home, .calendar, .report, .scheda:
                selectedTab = .home
            case .authCallback:
                break
            }
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Tab(tab.rawValue, systemImage: tab.symbol, value: tab) {
                    if #available(iOS 26, *) {
                        screen(tab)
                            .environment(\.tabReselectToken, reselectCounts[tab, default: 0])
                    } else {
                        screen(tab)
                            .environment(\.tabReselectToken, reselectCounts[tab, default: 0])
                            .toolbar(.hidden, for: .tabBar)
                    }
                }
                .badge(tab == .opzioni && syncManager.totalPendingCount > 0 ? syncManager.totalPendingCount : 0)
            }
        }
    }

    @ViewBuilder private func screen(_ tab: AppTab) -> some View {
        switch tab {
        case .home:
            HomeView(userId: userId) { targetTab in
                selectedTab = targetTab
            }
        case .schede: SchedeListView(userId: userId)
        case .storico: WorkoutHistoryView(userId: userId)
        case .opzioni: SettingsView(userId: userId)
        }
    }
}

extension EnvironmentValues {
    @Entry var compactPhoneBar: Binding<Bool>? = nil
    @Entry var tabReselectToken: Int = 0
}

struct PhoneBarScroll: ViewModifier {
    @Environment(\.compactPhoneBar) private var compact

    func body(content: Content) -> some View {
        if let compact {
            content.onScrollGeometryChange(for: Int.self) { geometry in
                let offset = geometry.contentOffset.y + geometry.contentInsets.top
                let limit = max(
                    0,
                    geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom - geometry.containerSize.height
                )
                return Int(min(limit, max(0, offset)) / 12)
            } action: { old, new in
                if new < old || new < 3 { compact.wrappedValue = false } else if new > 5 { compact.wrappedValue = true }
            }
        } else {
            content
        }
    }
}

private struct PhoneTabBar: View {
    typealias Tab = MainTabView.AppTab
    @Binding var selection: Tab
    let compact: Bool
    var pendingSyncCount: Int = 0
    var onReselect: (Tab) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragX: CGFloat?
    private let tabs = Tab.allCases

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width / CGFloat(tabs.count)
            let current = tabs.firstIndex(of: selection) ?? 0
            let center = (CGFloat(current) + 0.5) * width
            let x = min(proxy.size.width - width / 2, max(width / 2, dragX ?? center))
            let hovered = index(x, width: width)
            HStack(spacing: 0) {
                ForEach(tabs.indices, id: \.self) { index in
                    let tab = tabs[index]
                    Button {
                        if selection == tab {
                            onReselect(tab)
                        } else {
                            selection = tab
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.symbol)
                                .font(.headline)
                                .overlay(alignment: .topTrailing) {
                                    if tab == .opzioni && pendingSyncCount > 0 {
                                        Circle()
                                            .fill(AppTheme.accent)
                                            .frame(width: 8, height: 8)
                                            .offset(x: 6, y: -3)
                                    }
                                }
                            Text(tab.rawValue).font(.caption2.bold()).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                        .foregroundStyle(index == hovered ? AppTheme.accent : .white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == selection ? .isSelected : [])
                }
            }
            .background(alignment: .leading) {
                Capsule().fill(AppTheme.accent.opacity(0.18))
                    .frame(width: width)
                    .offset(x: x - width / 2)
                    .animation(reduceMotion || dragX != nil ? nil : .spring(duration: 0.28), value: x)
            }
            .sensoryFeedback(.selection, trigger: hovered) { _, _ in dragX != nil }
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.2)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .updating($dragX) { phase, position, _ in
                        if case .second(true, let drag) = phase { position = drag?.location.x ?? center }
                    }
                    .onEnded { phase in
                        if case .second(true, let drag?) = phase {
                            selection = tabs[index(drag.location.x, width: width)]
                        }
                    })
        }
        .frame(height: 52)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(4)
        .liquidGlassPill()
        .scaleEffect(dragX != nil ? 1.04 : (compact ? 0.92 : 1))
        .animation(reduceMotion ? nil : .spring(duration: 0.25), value: compact)
        .padding(.horizontal, 16)
    }

    private func index(_ x: CGFloat, width: CGFloat) -> Int {
        min(tabs.count - 1, max(0, Int(x / max(1, width))))
    }
}
