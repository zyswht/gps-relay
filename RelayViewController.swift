//
//  RelayViewController.swift
//  iOS GPS 涓户鈥斺€旇溅鏈哄彂 CAN 閫熷害杩涙潵锛屾墜鏈?GPS 瀹氫綅绠椾綅缃彂鍥炶溅鏈?//

import UIKit
import CoreLocation
import Network

class RelayViewController: UIViewController, CLLocationManagerDelegate {
    
    // MARK: - UI
    let statusLabel = UILabel()
    let gpsLabel = UILabel()
    let speedLabel = UILabel()
    let posLabel = UILabel()
    let bearingLabel = UILabel()
    let accuracyLabel = UILabel()
    
    // MARK: - 鏍稿績
    let locManager = CLLocationManager()
    var listener: NWListener?
    var connections: [NWConnection] = []
    var lastCarSpeed: Double = 0.0
    var lastGyroZ: Double = 0.0
    var lastCarSpeedMs: Double = 0.0
    
    // 鎺ㄧ畻浣嶇疆锛堟墜鏈?GPS 涓洪敋 + CAN 閫熷害鎺ㄧ畻锛?    var anchorLat: Double = 0.0
    var anchorLon: Double = 0.0
    var anchorBearing: Double = 0.0
    var anchorTime: TimeInterval = 0
    var lastPosSent: TimeInterval = 0
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        
        // 甯冨眬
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
        
        // 瀹氫綅
        locManager.delegate = self
        locManager.desiredAccuracy = kCLLocationAccuracyBest
        locManager.distanceFilter = 1.0  // 1 绫虫洿鏂颁竴娆?        locManager.allowsBackgroundLocationUpdates = true
        locManager.pausesLocationUpdatesAutomatically = false
        locManager.requestWhenInUseAuthorization()
        locManager.startUpdatingLocation()
        
        // TCP Server
        startServer()
        
        // 姣忕鍚戣溅鏈哄彂涓€娆?GPS 浣嶇疆
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.broadcastPosition()
        }
        
        statusLabel.text = "涓户鍚姩涓?.."
        updateUI()
    }
    
    // MARK: - TCP Server
    func startServer() {
        do {
            listener = try NWListener(using: .tcp, on: 8888)
            listener?.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    self.statusLabel.text = "涓户灏辩华 (绔彛 8888)"
                case .failed(let error):
                    self.statusLabel.text = "鍚姩澶辫触: \(error.localizedDescription)"
                default:
                    break
                }
            }
            listener?.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener?.start(queue: .main)
        } catch {
            statusLabel.text = "绔彛鍗犵敤: \(error.localizedDescription)"
        }
    }
    
    func handleConnection(_ conn: NWConnection) {
        connections.append(conn)
        conn.stateUpdateHandler = { state in
            if state == .ready {
                self.receiveData(on: conn)
            }
            if state == .failed || state == .cancelled {
                self.connections.removeAll { $0 === conn }
            }
        }
        conn.start(queue: .main)
    }
    
    func receiveData(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty {
                self.handleMessage(data, from: conn)
            }
            if !isComplete {
                self.receiveData(on: conn)
            } else {
                self.connections.removeAll { $0 === conn }
            }
        }
    }
    
    // MARK: - 娑堟伅澶勭悊
    func handleMessage(_ data: Data, from conn: NWConnection) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        
        // 杞︽満鍙戞潵: {"speed": 15.0, "gyroZ": 0.003, "ts": 1234567890}
        if let speed = json["speed"] as? Double {
            self.lastCarSpeed = speed
            self.lastCarSpeedMs = speed / 3.6
        }
        if let gyroZ = json["gyroZ"] as? Double {
            self.lastGyroZ = gyroZ
        }
        
        // 鐢ㄦ渶鏂?GPS 浣嶇疆浣滀负閿氱偣
        if let loc = locManager.location, loc.coordinate.latitude != 0 {
            self.anchorLat = loc.coordinate.latitude
            self.anchorLon = loc.coordinate.longitude
            self.anchorBearing = loc.course >= 0 ? loc.course : self.anchorBearing
            self.anchorTime = Date().timeIntervalSince1970
        }
        
        // 鍥炲彂浣嶇疆缁欒溅鏈?        broadcastPosition()
    }
    
    // MARK: - 骞挎挱浣嶇疆缁欐墍鏈夎溅鏈鸿繛鎺?    func broadcastPosition() {
        guard !connections.isEmpty else { return }
        guard let loc = locManager.location, loc.coordinate.latitude != 0 else { return }
        
        let response: [String: Any] = [
            "lat": loc.coordinate.latitude,
            "lon": loc.coordinate.longitude,
            "bearing": loc.course >= 0 ? loc.course : anchorBearing,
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
    
    // MARK: - GPS 鏇存柊
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        updateUI()
    }
    
    // MARK: - UI 鏇存柊
    func updateUI() {
        let loc = locManager.location
        if let l = loc {
            gpsLabel.text = "GPS: \(String(format: "%.5f", l.coordinate.latitude)), \(String(format: "%.5f", l.coordinate.longitude))"
            speedLabel.text = "閫熷害: \(String(format: "%.1f", lastCarSpeed)) km/h"
            posLabel.text = "浣嶇疆: \(String(format: "%.5f,%.5f", l.coordinate.latitude, l.coordinate.longitude))"
            bearingLabel.text = "鑸悜: \(String(format: "%.1f", l.course >= 0 ? l.course : 0))掳"
            accuracyLabel.text = "绮惧害: 卤\(String(format: "%.1f", l.horizontalAccuracy))m"
        } else {
            gpsLabel.text = "GPS: 绛夊緟瀹氫綅..."
            speedLabel.text = "閫熷害: \(String(format: "%.1f", lastCarSpeed)) km/h"
            posLabel.text = "浣嶇疆: --"
            bearingLabel.text = "鑸悜: --"
            accuracyLabel.text = "绮惧害: --"
        }
    }
}
