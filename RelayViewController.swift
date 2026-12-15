import UIKit
import CoreLocation
import Network

class RelayViewController: UIViewController, CLLocationManagerDelegate {
    
    // MARK: - UI（深色卡片风）
    let titleLabel = UILabel()
    let statusPill = UILabel()
    let speedLabel = UILabel()
    let speedUnitLabel = UILabel()
    let latLonLabel = UILabel()
    let accLabel = UILabel()
    let brgLabel = UILabel()
    let hintLabel = UILabel()
    let cardView = UIView()
    
    // MARK: - 核心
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
        // v1.1: 车机保活——3s 没收到车机数据包则判定连接死亡，主动断开让车机重连（IP 变化场景）
        Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.pruneDeadConnections()
        }
        refreshUI()
    }
    
    var lastCarRxTs: TimeInterval = 0
    
    func pruneDeadConnections() {
        let now = Date().timeIntervalSince1970
        if lastCarRxTs > 0 && now - lastCarRxTs > 10 {
            // 10s 无车机数据——连接已死，全部断开等车机重连（车机端 15s 失败后自动重新发现）
            for c in connections {
                c.cancel()
            }
            connections.removeAll()
            lastCarRxTs = 0
        }
    }
    
    // MARK: - UI
    func buildUI() {
        // 顶部标题 + 版本 + 状态胶囊
        titleLabel.text = "GPS 中继 v1.1"
        titleLabel.font = .boldSystemFont(ofSize: 22)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .left
        
        statusPill.text = " 启动中… "
        statusPill.font = .boldSystemFont(ofSize: 13)
        statusPill.textColor = .white
        statusPill.textAlignment = .center
        statusPill.backgroundColor = pillBgOff
        statusPill.layer.cornerRadius = 13
        statusPill.clipsToBounds = true
        
        let head = UIStackView(arrangedSubviews: [titleLabel, UIView(), statusPill])
        head.axis = .horizontal
        head.spacing = 12
        
        // 速度大卡
        cardView.backgroundColor = UIColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 1.0)
        cardView.layer.cornerRadius = 18
        
        speedLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 64, weight: .bold)
        speedLabel.textColor = UIColor(red: 0.30, green: 0.85, blue: 0.55, alpha: 1.0)
        speedLabel.textAlignment = .center
        speedLabel.text = "0"
        
        speedUnitLabel.text = "km/h  车速"
        speedUnitLabel.font = .systemFont(ofSize: 13)
        speedUnitLabel.textColor = UIColor(white: 0.7, alpha: 1.0)
        speedUnitLabel.textAlignment = .center
        
        // 数据行
        latLonLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        accLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        brgLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        [latLonLabel, accLabel, brgLabel].forEach {
            $0.textColor = UIColor(white: 0.85, alpha: 1.0)
            $0.textAlignment = .center
            $0.numberOfLines = 1
        }
        
        hintLabel.text = "车机端勾选「启用」留空 IP 即可自动发现"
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
                    self.statusPill.text = " 监听中 :8888 "
                    self.statusPill.backgroundColor = self.pillBg
                }
                if case .failed = state {
                    self.statusPill.text = " 端口占用 "
                    self.statusPill.backgroundColor = self.pillBgOff
                }
            }
            listener?.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener?.start(queue: .main)
        } catch {
            statusPill.text = " 启动失败 "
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
        lastCarRxTs = Date().timeIntervalSince1970
        if let speed = json["speed"] as? Double {
            lastCarSpeed = speed
        }
    }
    
    // MARK: - UDP 发现应答（8889）
    // 车机广播 "GPSRELAY-DISCOVER" 到本端口，收到后原路回 "GPSRELAY-HERE"
    // 回包回到车机 8890 发送端口，车机从来源地址拿到手机 IP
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
    
    // MARK: - 广播 GPS 位置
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
    
    // MARK: - GPS 回调
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        refreshUI()
    }
    
    // MARK: - UI 刷新
    func refreshUI() {
        let loc = locManager.location
        speedLabel.text = String(format: "%.0f", lastCarSpeed)
        if let l = loc, l.coordinate.latitude != 0 {
            latLonLabel.text = String(format: "%.5f°N  %.5f°E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "精度 ±%.1f m", l.horizontalAccuracy)
            brgLabel.text = String(format: "航向 %.0f°", l.course >= 0 ? l.course : 0)
        } else {
            latLonLabel.text = "GPS 等待定位…"
            accLabel.text = "精度 --"
            brgLabel.text = "航向 --"
        }
        if connections.isEmpty {
            statusPill.text = " 监听中 :8888 "
            statusPill.backgroundColor = pillBg
        } else {
            statusPill.text = " 已连接车机 "
            statusPill.backgroundColor = pillBg
        }
    }
}
