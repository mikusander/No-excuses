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
    private let monitor = NWPathMonitor()
    @ObservationIgnored
    private let queue = DispatchQueue(label: "com.noexcuses.network")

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
                self.isOnline = online
                self.connectionLabel = label

            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
