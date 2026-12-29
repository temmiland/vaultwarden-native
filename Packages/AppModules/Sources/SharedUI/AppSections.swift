import SwiftUI

/// The signed-in app's top-level areas.
public enum AppSection: String, CaseIterable, Identifiable, Sendable {
    case vault
    case send
    case settings

    public var id: Self {
        self
    }

    public var title: String {
        switch self {
        case .vault: "Vault"
        case .send: "Send"
        case .settings: "Settings"
        }
    }

    public var symbolName: String {
        switch self {
        case .vault: "lock.fill"
        case .send: "paperplane.fill"
        case .settings: "gearshape.fill"
        }
    }
}

/// Lets a section's sidebar switch to another section. Only present while the tab bar is hidden.
public struct AppSectionNavigation {
    public let sections: [AppSection]
    public let selection: Binding<AppSection>
}

private struct AppSectionNavigationKey: EnvironmentKey {
    static var defaultValue: AppSectionNavigation? {
        nil
    }
}

public extension EnvironmentValues {
    internal(set) var appSectionNavigation: AppSectionNavigation? {
        get { self[AppSectionNavigationKey.self] }
        set { self[AppSectionNavigationKey.self] = newValue }
    }
}

/// Hosts the app's sections in tabs. On a regular-width iOS window the tab bar would float above
/// each section's split view and push its columns down, so the sidebars take over navigation there.
public struct AppSectionTabView<Content: View>: View {
    private let sections: [AppSection]
    private let content: (AppSection) -> Content
    @State private var selection = AppSection.vault

    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    public init(sections: [AppSection], @ViewBuilder content: @escaping (AppSection) -> Content) {
        self.sections = sections
        self.content = content
    }

    public var body: some View {
        TabView(selection: $selection) {
            ForEach(sections) { section in
                content(section)
                #if os(iOS)
                    .toolbar(usesSidebarNavigation ? .hidden : .automatic, for: .tabBar)
                #endif
                    .tabItem { Label(section.title, systemImage: section.symbolName) }
                    .tag(section)
            }
        }
        .environment(\.appSectionNavigation, navigation)
    }

    private var navigation: AppSectionNavigation? {
        usesSidebarNavigation ? AppSectionNavigation(sections: sections, selection: $selection) : nil
    }

    private var usesSidebarNavigation: Bool {
        #if os(iOS)
            horizontalSizeClass == .regular
        #else
            false
        #endif
    }
}

/// Sidebar for sections that have no filters of their own.
public struct AppSectionSidebar: View {
    private let navigation: AppSectionNavigation

    public init(navigation: AppSectionNavigation) {
        self.navigation = navigation
    }

    public var body: some View {
        List(selection: Binding<AppSection?>(
            get: { navigation.selection.wrappedValue },
            set: { if let section = $0 { navigation.selection.wrappedValue = section } }
        )) {
            ForEach(navigation.sections) { section in
                Label(section.title, systemImage: section.symbolName).tag(section)
            }
        }
        .navigationTitle("Vaultwarden")
    }
}
