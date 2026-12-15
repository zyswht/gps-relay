import UIKit
import CoreLocation
import Network

class RelayViewController: UIViewController, CLLocationManagerDelegate {
    
    // MARK: - UI锛堟繁鑹插崱鐗囬锛?    let titleLabel = UILabel()
    let statusPill = UILabel()
    let speedLabel = UILabel()
    let speedUnitLabel = UILabel()
    let latLonLabel = UILabel()
    let accLabel = UILabel()
    let brgLabel = UILabel()
    let hintLabel = UILabel()
    let cardView = UIView()
    
    // MARK: - 鏍稿績
    let locManager = CLLocationManager()
    var listener: NWListener?
    var udpListener: NWListener?
    var connections: [NWConnection] = []
    var lastCarSpeed: Double = 0.0
    
    let pillBg = UIColor(red: 0.10, green: 0.45, blue: 0.25, alpha: 1.0)
    let pillBgOff = UIColor(red: 0.35, green: 0.20, blue: 0.20, alpha: 1.0)
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.06, green: 0.09, blue: 0.13, alpha: 1.0)
        buildUI()
        
        locManager.delegate = self
        locManager.desiredAccuracy = kCLLocationAccuracyBest
        locManager.distanceFilter = 1.0
        locManager.allowsBackgroundLocationUpdates = true
        locManager.pausesLocationUpdatesAutomatically = false
        locManager.requestWhenInUseAuthorization()
        locManager.startUpdatingLocation()
        
        startServer()
        startDiscoveryListener()
        
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.broadcastPosition()
            self?.refreshUI()
        }
        refreshUI()
    }
    
    // MARK: - UI
    func buildUI() {
        // 椤堕儴鏍囬 + 鐘舵€佽兌鍥?        titleLabel.text = "GPS 涓户"
        titleLabel.font = .boldSystemFont(ofSize: 22)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .left
        
        statusPill.text = " 鍚姩涓€?"
        statusPill.font = .boldSystemFont(ofSize: 13)
        statusPill.textColor = .white
        statusPill.textAlignment = .center
        statusPill.backgroundColor = pillBgOff
        statusPill.layer.cornerRadius = 13
        statusPill.clipsToBounds = true
        
        let head = UIStackView(arrangedSubviews: [titleLabel, UIView(), statusPill])
        head.axis = .horizontal
        head.spacing = 12
        
        // 閫熷害澶у崱
        cardView.backgroundColor = UIColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 1.0)
        cardView.layer.cornerRadius = 18
        
        speedLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 64, weight: .bold)
        speedLabel.textColor = UIColor(red: 0.30, green: 0.85, blue: 0.55, alpha: 1.0)
        speedLabel.textAlignment = .center
        speedLabel.text = "0"
        
        speedUnitLabel.text = "km/h  杞﹂€?
        speedUnitLabel.font = .systemFont(ofSize: 13)
        speedUnitLabel.textColor = UIColor(white: 0.7, alpha: 1.0)
        speedUnitLabel.textAlignment = .center
        
        // 鏁版嵁琛?        latLonLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        accLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        brgLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        [latLonLabel, accLabel, brgLabel].forEach {
            $0.textColor = UIColor(white: 0.85, alpha: 1.0)
            $0.textAlignment = .center
            $0.numberOfLines = 1
        }
        
        hintLabel.text = "杞︽満绔嬀閫夈€屽惎鐢ㄣ€嶇暀绌?IP 鍗冲彲鑷姩鍙戠幇"
        hintLabel.font = .systemFont(ofSize: 12)
        hintLabel.textColor = UIColor(white: 0.45, alpha: 1.0)
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0
        
        let dataStack = UIStackView(arrangedSubviews: [speedLabel, speedUnitLabel, UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 10)), latLonLabel, accLabel, brgLabel])
        dataStack.axis = .vertical
        dataStack.spacing = 8
        dataStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(dataStack)
        
        let root = UIStackView(arrangedSubviews: [head, cardView, hintLabel])
        root.axis = .vertical
        root.spacing = 16
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)
        
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            statusPill.widthAnchor.constraint(greaterThanOrEqualToConstant: 90),
            statusPill.heightAnchor.constraint(equalToConstant: 26),
            cardView.heightAnchor.constraint(greaterThanOrEqualToConstant: 240),
            dataStack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 24),
            dataStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            dataStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            dataStack.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -20),
        ])
    }
    
    // MARK: - TCP Server (8888)
    func startServer() {
        do {
            listener = try NWListener(using: .tcp, on: 8888)
            listener?.stateUpdateHandler = { state in
                if case .ready = state {
                    self.statusPill.text = " 鐩戝惉涓?:8888 "
                    self.statusPill.backgroundColor = self.pillBg
                }
                if case .failed = state {
                    self.statusPill.text = " 绔彛鍗犵敤 "
                    self.statusPill.backgroundColor = self.pillBgOff
                }
            }
            listener?.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener?.start(queue: .main)
        } catch {
            statusPill.text = " 鍚姩澶辫触 "
        }
    }
    
    func handleConnection(_ conn: NWConnection) {
        connections.append(conn)
        conn.stateUpdateHandler = { state in
            if state == .ready {
                self.receiveData(on: conn)
            }
            if state == .cancelled {
                self.connections.removeAll { $0 === conn }
            }
            if case .failed = state {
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
    
    // MARK: - UDP 鍙戠幇搴旂瓟锛?889锛?    // 杞︽満骞挎挱 "GPSRELAY-DISCOVER" 鍒版湰绔彛锛屾敹鍒板悗鍘熻矾鍥?"GPSRELAY-HERE"
    // 鍥炲寘鍥炲埌杞︽満 8890 鍙戦€佺鍙ｏ紝杞︽満浠庢潵婧愬湴鍧€鎷垮埌鎵嬫満 IP
    func startDiscoveryListener() {
        do {
            let params = NWParameters.udp
            udpListener = try NWListener(using: params, on: 8889)
            udpListener?.newConnectionHandler = { [weak self] conn in
                conn.stateUpdateHandler = { state in
                    if case .ready = state {
                        self?.receiveDiscovery(conn)
                    }
                }
                conn.start(queue: .main)
            }
            udpListener?.start(queue: .main)
        } catch {
            print("udp listener error: \(error)")
        }
    }
    
    func receiveDiscovery(_ conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            guard let self = self else { return }
            if let d = data,
               let text = String(data: d, encoding: .utf8),
               text.contains("GPSRELAY-DISCOVER") {
                let reply = "GPSRELAY-HERE".data(using: .utf8)
                conn.send(content: reply, completion: .contentProcessed { _ in })
            }
            if error == nil {
                self.receiveDiscovery(conn)
            }
        }
    }
    
    // MARK: - 骞挎挱 GPS 浣嶇疆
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
    
    // MARK: - GPS 鍥炶皟
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        refreshUI()
    }
    
    // MARK: - UI 鍒锋柊
    func refreshUI() {
        let loc = locManager.location
        speedLabel.text = String(format: "%.0f", lastCarSpeed)
        if let l = loc, l.coordinate.latitude != 0 {
            latLonLabel.text = String(format: "%.5f掳N  %.5f掳E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "绮惧害 卤%.1f m", l.horizontalAccuracy)
            brgLabel.text = String(format: "鑸悜 %.0f掳", l.course >= 0 ? l.course : 0)
        } else {
            latLonLabel.text = "GPS 绛夊緟瀹氫綅鈥?
            accLabel.text = "绮惧害 --"
            brgLabel.text = "鑸悜 --"
        }
        if connections.isEmpty {
            statusPill.text = " 鐩戝惉涓?:8888 "
            statusPill.backgroundColor = pillBg
        } else {
            statusPill.text = " 宸茶繛鎺ヨ溅鏈?"
            statusPill.backgroundColor = pillBg
        }
    }
}
