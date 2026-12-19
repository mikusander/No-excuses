import Foundation
import Network
import Observation

/// Monitor reattivo dello stato di connessione con callback automatica al ritorno online.
@MainActor
@Observable
final class NetworkMonitor {
    static let shared = NetworkMonitor()

    var isOnline: Bool = true
    var connectionLabel: String = "Online"

    @ObservationIgnored
    var onReconnect: (@MainActor () -> Void)?

    @ObservationIgnored
    private let monitor = NWPathMonitor()
    @ObservationIgnored
    private let queue = DispatchQueue(label: "com.noexcuses.network")
    @ObservationIgnored
    private var hasReceivedInitialPath = false

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let label: String
            if !online {
                label = "Offline"
            } else if path.usesInterfaceType(.wifi) {
                label = "Wi-Fi"
            } else if path.usesInterfaceType(.cellular) {
                label = "Cellulare"
            } else if path.usesInterfaceType(.wiredEthernet) {
                label = "Rete cablata"
            } else {
                label = "Online"
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasOnline = self.isOnline
                let isFirst = !self.hasReceivedInitialPath
                self.hasReceivedInitialPath = true
                self.isOnline = online
                self.connectionLabel = label

                if !isFirst && !wasOnline && online {
                    self.onReconnect?()
                }
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
