import Foundation
import Network

/// Only serves the last reading to the WidgetKit extension. No LAN listener
/// and no endpoint that can trigger a physical read or change the settings.
final class CacheServer {
    private var listener: NWListener?
    var snapshot = Snapshot(error: "Connecting…")

    func start(ready: @escaping (Bool) -> Void) throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: Bridge.port)!)
        let server = try NWListener(using: params)
        listener = server
        server.stateUpdateHandler = { state in
            switch state {
            case .ready: ready(true)
            case .failed: ready(false)
            default: break
            }
        }
        server.newConnectionHandler = { [weak self] client in
            client.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { client.cancel() }
            client.receive(minimumIncompleteLength: 20, maximumLength: 4096) { bytes, _, _, _ in
                guard let self, let bytes, bytes.starts(with: "GET /stats HTTP/1.".utf8),
                      let body = try? JSONEncoder().encode(self.snapshot) else {
                    client.cancel()
                    return
                }
                let head = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
                client.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in client.cancel() })
            }
        }
        server.start(queue: .main)
    }
}
