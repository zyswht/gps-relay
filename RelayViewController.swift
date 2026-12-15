import UIKit
import CoreLocation
import Network

class RelayViewController: UIViewController, CLLocationManagerDelegate {
    
    let statusLabel = UILabel()
    let gpsLabel = UILabel()
    let speedLabel = UILabel()
    let posLabel = UILabel()
    let bearingLabel = UILabel()
    let accuracyLabel = UILabel()
    
    let locManager = CLLocationManager()
    var listener: NWListener?
    var connections: [NWConnection] = []
    var lastCarSpeed: Double = 0.0
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        
        let stack = UIStackView(arrangedSubviews: [statusLabel, gpsLabel, speedLabel, posLabel, bearingLabel, accuracyLabel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
        
        statusLabel.font = .boldSystemFont(ofSize: 18)
        gpsLabel.font = .systemFont(ofSize: 15)
        speedLabel.font = .systemFont(ofSize: 15)
        posLabel.font = .systemFont(ofSize: 15)
        bearingLabel.font = .systemFont(ofSize: 15)
        accuracyLabel.font = .systemFont(ofSize: 15)
        
        locManager.delegate = self
        locManager.desiredAccuracy = kCLLocationAccuracyBest
        locManager.distanceFilter = 1.0
        locManager.allowsBackgroundLocationUpdates = true
        locManager.pausesLocationUpdatesAutomatically = false
        locManager.requestWhenInUseAuthorization()
        locManager.startUpdatingLocation()
        
        startServer()
        
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.broadcastPosition()
        }
        
        statusLabel.text = "Starting..."
        updateUI()
    }
    
    func startServer() {
        do {
            listener = try NWListener(using: .tcp, on: 8888)
            listener?.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    self.statusLabel.text = "Ready (port 8888)"
                case .failed(let error):
                    self.statusLabel.text = "Error: \(error.localizedDescription)"
                default:
                    break
                }
            }
            listener?.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener?.start(queue: .main)
        } catch {
            statusLabel.text = "Port error: \(error.localizedDescription)"
        }
    }
    
    func handleConnection(_ conn: NWConnection) {
        connections.append(conn)
        conn.stateUpdateHandler = { state in
            if state == .ready {
                self.receiveData(on: conn)
            }
            if case .failed = state {
                // 杩炴帴澶辫触
            }
            if state == .cancelled {
                self.connections.removeAll { $0 === conn }
            }
        }
        conn.start(queue: .main)
    }
    
    func receiveData(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty {
                self.handleMessage(data)
            }
            if !isComplete {
                self.receiveData(on: conn)
            } else {
                self.connections.removeAll { $0 === conn }
            }
        }
    }
    
    func handleMessage(_ data: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let speed = json["speed"] as? Double {
            lastCarSpeed = speed
        }
    }
    
    func broadcastPosition() {
        guard !connections.isEmpty else { return }
        guard let loc = locManager.location, loc.coordinate.latitude != 0 else { return }
        
        let response: [String: Any] = [
            "lat": loc.coordinate.latitude,
            "lon": loc.coordinate.longitude,
            "bearing": loc.course >= 0 ? loc.course : 0,
            "accuracy": loc.horizontalAccuracy,
            "speed": lastCarSpeed,
            "ts": Int(Date().timeIntervalSince1970 * 1000)
        ]
        
        if let data = try? JSONSerialization.data(withJSONObject: response) {
            for conn in connections {
                conn.send(content: data, completion: .contentProcessed { _ in })
            }
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        updateUI()
    }
    
    func updateUI() {
        let loc = locManager.location
        if let l = loc {
            gpsLabel.text = "GPS: \(String(format: "%.5f", l.coordinate.latitude)), \(String(format: "%.5f", l.coordinate.longitude))"
            speedLabel.text = "Speed: \(String(format: "%.1f", lastCarSpeed)) km/h"
            posLabel.text = "Pos: \(String(format: "%.5f,%.5f", l.coordinate.latitude, l.coordinate.longitude))"
            bearingLabel.text = "Bearing: \(String(format: "%.1f", l.course >= 0 ? l.course : 0)) deg"
            accuracyLabel.text = "Acc: " + String(format: "%.1f", l.horizontalAccuracy) + "m"
        } else {
            gpsLabel.text = "GPS: waiting..."
            speedLabel.text = "Speed: \(String(format: "%.1f", lastCarSpeed)) km/h"
            posLabel.text = "Pos: --"
            bearingLabel.text = "Bearing: --"
            accuracyLabel.text = "Acc: --"
        }
    }
}
