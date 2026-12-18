import UIKit
import CoreLocation
import Network
import MobileCoreServices

class SpeedGaugeView: UIView {
    var speed: Double = 0.0 {
        didSet { setNeedsDisplay() }
    }
    private let maxSpeed: Double = 180.0
    private let arcSweep: Double = 240.0
    private let startAngle: Double = 150.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.08, alpha: 1.0)
        layer.cornerRadius = 12
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        let cx = bounds.midX
        let cy = bounds.midY + 10
        let radius = min(bounds.width, bounds.height) / 2 - 20

        // 背景轨道弧（深灰）
        let trackPath = UIBezierPath()
        trackPath.addArc(withCenter: CGPoint(x: cx, y: cy), radius: radius,
                         startAngle: deg2rad(startAngle), endAngle: deg2rad(startAngle + arcSweep), clockwise: false)
        trackPath.lineWidth = 8
        UIColor(white: 0.15, alpha: 1.0).setStroke()
        trackPath.stroke()

        // 进度弧（发光绿/红）
        let speedRatio = min(speed / maxSpeed, 1.0)
        if speedRatio > 0 {
            // 外辉光
            let glowPath = UIBezierPath()
            glowPath.addArc(withCenter: CGPoint(x: cx, y: cy), radius: radius,
                            startAngle: deg2rad(startAngle), endAngle: deg2rad(startAngle + arcSweep * CGFloat(speedRatio)), clockwise: false)
            glowPath.lineWidth = 14
            glowPath.lineCapStyle = .round
            let glowColor: UIColor = speed > 120 ? UIColor(red: 1.0, green: 0.2, blue: 0.2, alpha: 0.25) : UIColor(red: 0.0, green: 1.0, blue: 0.5, alpha: 0.25)
            glowColor.setStroke()
            glowPath.stroke()

            // 主进度弧
            let progressPath = UIBezierPath()
            progressPath.addArc(withCenter: CGPoint(x: cx, y: cy), radius: radius,
                               startAngle: deg2rad(startAngle), endAngle: deg2rad(startAngle + arcSweep * CGFloat(speedRatio)), clockwise: false)
            progressPath.lineWidth = 8
            progressPath.lineCapStyle = .round
            let arcColor: UIColor = speed > 120 ? UIColor(red: 1.0, green: 0.3, blue: 0.3, alpha: 1.0) : UIColor(red: 0.0, green: 1.0, blue: 0.5, alpha: 1.0)
            arcColor.setStroke()
            progressPath.stroke()
        }

        // 刻度线——每 20km/h 一格主刻度，每 10 一格次刻度
        let majorTicks = 9  // 0,20,40,...,160,180 -> 9 major intervals
        for i in 0...majorTicks {
            let tickRatio = Double(i) / Double(majorTicks)
            let tickAngle = startAngle + arcSweep * tickRatio
            let innerR = radius - 14
            let outerR = radius - 14 + 12
            let p1 = CGPoint(x: cx + cos(deg2rad(tickAngle)) * innerR, y: cy + sin(deg2rad(tickAngle)) * innerR)
            let p2 = CGPoint(x: cx + cos(deg2rad(tickAngle)) * outerR, y: cy + sin(deg2rad(tickAngle)) * outerR)
            let tickPath = UIBezierPath()
            tickPath.move(to: p1)
            tickPath.addLine(to: p2)
            tickPath.lineWidth = 2.0
            UIColor(white: 0.6, alpha: 1.0).setStroke()
            tickPath.stroke()

            // 刻度数字
            let labelR = radius - 30
            let lp = CGPoint(x: cx + cos(deg2rad(tickAngle)) * labelR, y: cy + sin(deg2rad(tickAngle)) * labelR)
            let val = Int(maxSpeed * tickRatio)
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: UIColor(white: 0.5, alpha: 1.0)
            ]
            let labelStr = "\(val)" as NSString
            let labelSize = labelStr.size()
            labelStr.draw(at: CGPoint(x: lp.x - labelSize.width / 2, y: lp.y - labelSize.height / 2), withAttributes: labelAttrs)
        }

        // 次刻度（每 10km/h）
        let minorTicks = 18
        for i in 0...minorTicks {
            if i % 2 == 0 { continue }  // 跳过主刻度位置
            let tickRatio = Double(i) / Double(minorTicks)
            let tickAngle = startAngle + arcSweep * tickRatio
            let innerR = radius - 14
            let outerR = radius - 14 + 6
            let p1 = CGPoint(x: cx + cos(deg2rad(tickAngle)) * innerR, y: cy + sin(deg2rad(tickAngle)) * innerR)
            let p2 = CGPoint(x: cx + cos(deg2rad(tickAngle)) * outerR, y: cy + sin(deg2rad(tickAngle)) * outerR)
            let tickPath = UIBezierPath()
            tickPath.move(to: p1)
            tickPath.addLine(to: p2)
            tickPath.lineWidth = 1.0
            UIColor(white: 0.3, alpha: 1.0).setStroke()
            tickPath.stroke()
        }

        // 中心速度数字
        let speedText = String(format: "%.0f", speed)
        let numAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 48, weight: .bold),
            .foregroundColor: UIColor.white
        ]
        let numStr = speedText as NSString
        let numSize = numStr.size()
        numStr.draw(at: CGPoint(x: cx - numSize.width / 2, y: cy - numSize.height / 2 - 4), withAttributes: numAttrs)

        // km/h 单位
        let unitAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: UIColor(white: 0.5, alpha: 1.0)
        ]
        let unitStr = "km/h" as NSString
        let unitSize = unitStr.size()
        unitStr.draw(at: CGPoint(x: cx - unitSize.width / 2, y: cy + 22), withAttributes: unitAttrs)
    }

    private func deg2rad(_ deg: Double) -> CGFloat {
        return CGFloat(deg * .pi / 180.0)
    }
}

class RelayViewController: UIViewController, CLLocationManagerDelegate {

    let titleLabel = UILabel()
    let statusPill = UILabel()
    let speedGauge = SpeedGaugeView()
    let latLonLabel = UILabel()
    let accLabel = UILabel()
    let brgLabel = UILabel()
    let localIpLabel = UILabel()
    let hintLabel = UILabel()
    let cardView = UIView()
    let ipCardView = UIView()

    static let relayVersion = "v2.19"
    let locManager = CLLocationManager()
    var lastHeading: Double = -1.0
    var lastHeadingAcc: Double = -1.0
    var uploadProgressLabel: UILabel!
    var filePicker: UIDocumentPickerViewController?
    var listener: NWListener?
    var udpListener: NWListener?
    var connections: [NWConnection] = []
    var lastCarSpeed: Double = 0.0
    var lastCarRxTs: TimeInterval = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        buildUI()

        locManager.delegate = self
        locManager.desiredAccuracy = kCLLocationAccuracyBest
        locManager.distanceFilter = kCLDistanceFilterNone
        locManager.activityType = .otherNavigation
        locManager.allowsBackgroundLocationUpdates = true
        locManager.pausesLocationUpdatesAutomatically = false
        if locManager.authorizationStatus == .notDetermined {
            locManager.requestWhenInUseAuthorization()
        }
        locManager.startUpdatingLocation()
        locManager.headingFilter = 5
        locManager.startUpdatingHeading()

        startServer()
        startDiscoveryListener()

        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.broadcastPosition()
            self?.refreshUI()
        }
        Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.pruneDeadConnections()
        }
        refreshUI()
    }

    func buildUI() {
        titleLabel.text = "GPS 中继 \(RelayViewController.relayVersion)"
        titleLabel.font = .boldSystemFont(ofSize: 22)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .left

        statusPill.text = " 启动中… "
        statusPill.font = .boldSystemFont(ofSize: 13)
        statusPill.textColor = .white
        statusPill.textAlignment = .center
        statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        statusPill.layer.cornerRadius = 13
        statusPill.clipsToBounds = true

        let head = UIStackView(arrangedSubviews: [titleLabel, UIView(), statusPill])
        head.axis = .horizontal
        head.spacing = 12

        cardView.backgroundColor = UIColor(white: 0.08, alpha: 1.0)
        cardView.layer.cornerRadius = 18

        speedGauge.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(speedGauge)

        latLonLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        accLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        brgLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        [latLonLabel, accLabel, brgLabel].forEach {
            $0.textColor = .label
            $0.textAlignment = .center
            $0.numberOfLines = 1
        }

        let dataStack = UIStackView(arrangedSubviews: [UIView(), latLonLabel, accLabel, brgLabel])
        dataStack.axis = .vertical
        dataStack.spacing = 10
        dataStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(dataStack)

        ipCardView.backgroundColor = UIColor(white: 0.08, alpha: 1.0)
        ipCardView.layer.cornerRadius = 14
        let ipTitle = UILabel()
        ipTitle.text = "本机 IP（车机连这个）"
        ipTitle.font = .systemFont(ofSize: 12)
        ipTitle.textColor = .secondaryLabel
        ipTitle.textAlignment = .center
        localIpLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 24, weight: .bold)
        localIpLabel.textColor = .systemGreen
        localIpLabel.textAlignment = .center
        localIpLabel.text = "获取中…"
        let ipStack = UIStackView(arrangedSubviews: [ipTitle, localIpLabel])
        ipStack.axis = .vertical
        ipStack.spacing = 6
        ipStack.translatesAutoresizingMaskIntoConstraints = false
        ipCardView.addSubview(ipStack)

        hintLabel.text = "车机端勾「启用」IP 留空 → 自动发现（需同一 WiFi）"
        hintLabel.font = .systemFont(ofSize: 12)
        hintLabel.textColor = .tertiaryLabel
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0

        let uploadBtn = UIButton(type: .system)
        uploadBtn.setTitle("上传文件到车机", for: .normal)
        uploadBtn.titleLabel?.font = .boldSystemFont(ofSize: 17)
        uploadBtn.titleLabel?.textColor = .white
        uploadBtn.backgroundColor = .systemGreen
        uploadBtn.layer.cornerRadius = 12
        uploadBtn.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        uploadBtn.addTarget(self, action: #selector(pickFile), for: .touchUpInside)

        uploadProgressLabel = UILabel()
        uploadProgressLabel.font = .systemFont(ofSize: 13)
        uploadProgressLabel.textColor = .secondaryLabel
        uploadProgressLabel.textAlignment = .center
        uploadProgressLabel.text = ""
        uploadProgressLabel.numberOfLines = 0

        let uploadStack = UIStackView(arrangedSubviews: [uploadBtn, uploadProgressLabel])
        uploadStack.axis = .vertical
        uploadStack.spacing = 8

        let root = UIStackView(arrangedSubviews: [head, cardView, ipCardView, hintLabel, uploadStack])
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
            cardView.heightAnchor.constraint(greaterThanOrEqualToConstant: 320),
            speedGauge.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 10),
            speedGauge.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            speedGauge.widthAnchor.constraint(equalToConstant: 220),
            speedGauge.heightAnchor.constraint(equalToConstant: 180),
            dataStack.topAnchor.constraint(equalTo: speedGauge.bottomAnchor, constant: 8),
            dataStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            dataStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            dataStack.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -20),
            ipStack.topAnchor.constraint(equalTo: ipCardView.topAnchor, constant: 16),
            ipStack.leadingAnchor.constraint(equalTo: ipCardView.leadingAnchor, constant: 16),
            ipStack.trailingAnchor.constraint(equalTo: ipCardView.trailingAnchor, constant: -16),
            ipStack.bottomAnchor.constraint(lessThanOrEqualTo: ipCardView.bottomAnchor, constant: -16),
        ])
    }

    func getLocalIp() -> String {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0 {
            var ptr = ifaddr
            while let p = ptr {
                let iface = p.pointee
                if let sa = iface.ifa_addr,
                   (iface.ifa_flags & UInt32(IFF_UP)) == UInt32(IFF_UP),
                   Int32(sa.pointee.sa_family) == AF_INET,
                   let name = String(validatingUTF8: iface.ifa_name),
                   !name.hasPrefix("lo") {
                    var addr = UnsafeRawPointer(sa).load(as: sockaddr_in.self)
                    if addr.sin_addr.s_addr != INADDR_ANY {
                        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        if inet_ntop(AF_INET, &addr.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                            let s = String(cString: buf)
                            if !s.hasPrefix("127.") {
                                if name.hasPrefix("en") {
                                    address = s
                                } else if address == nil {
                                    address = s
                                }
                            }
                        }
                    }
                }
                ptr = p.pointee.ifa_next
            }
            freeifaddrs(ifaddr)
        }
        return address ?? "未获取到（检查 WiFi）"
    }

    func startServer() {
        do {
            listener = try NWListener(using: .tcp, on: 8888)
            listener?.stateUpdateHandler = { state in
                if case .ready = state {
                    self.statusPill.text = " 连接中… "
                    self.statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
                }
                if case .failed = state {
                    self.statusPill.text = " 端口占用 "
                    self.statusPill.backgroundColor = UIColor.systemRed.withAlphaComponent(0.7)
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

    func pruneDeadConnections() {
        let now = Date().timeIntervalSince1970
        if lastCarRxTs > 0 && now - lastCarRxTs > 10 {
            for c in connections {
                c.cancel()
            }
            connections.removeAll()
            lastCarRxTs = 0
        }
    }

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

    func broadcastPosition() {
        guard !connections.isEmpty else { return }
        guard let loc = locManager.location, loc.coordinate.latitude != 0 else { return }

        let response: [String: Any] = [
            "lat": loc.coordinate.latitude,
            "lon": loc.coordinate.longitude,
            "bearing": loc.course >= 0 ? loc.course : -1,
            "heading": lastHeading,
            "hacc": lastHeadingAcc,
            "accuracy": loc.horizontalAccuracy,
            "speed": lastCarSpeed,
            "ver": RelayViewController.relayVersion,
            "ts": Int(loc.timestamp.timeIntervalSince1970 * 1000),
            "fixMs": Int(Date().timeIntervalSince1970 * 1000)
        ]

        if let data = try? JSONSerialization.data(withJSONObject: response) {
            for conn in connections {
                conn.send(content: data, completion: .contentProcessed { _ in })
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let l = locations.last {
            latLonLabel.text = String(format: "%.5f°N  %.5f°E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "精度 %.1f米", l.horizontalAccuracy)
            let displayBrg = l.course >= 0 ? l.course : (lastHeading >= 0 ? lastHeading : 0)
            brgLabel.text = String(format: "航向 %.0f°%@", displayBrg, degToDir(displayBrg))
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if newHeading.trueHeading >= 0 {
            lastHeading = newHeading.trueHeading
        } else if newHeading.headingAccuracy >= 0 {
            lastHeading = newHeading.magneticHeading
        }
        lastHeadingAcc = newHeading.headingAccuracy
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let cle = error as? CLError, cle.code == .denied {
            latLonLabel.text = "定位权限被拒——去设置开启"
            accLabel.text = "设置 → 隐私 → 定位"
            brgLabel.text = "授权「使用期间」"
        }
    }

    func refreshUI() {
        let loc = locManager.location
        speedGauge.speed = lastCarSpeed
        if let l = loc, l.coordinate.latitude != 0 {
            latLonLabel.text = String(format: "%.5f°N  %.5f°E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "精度 %.1f米", l.horizontalAccuracy)
            let displayBrg2 = l.course >= 0 ? l.course : (lastHeading >= 0 ? lastHeading : 0)
            brgLabel.text = String(format: "航向 %.0f°%@", displayBrg2, degToDir(displayBrg2))
        } else {
            latLonLabel.text = "GPS 等待定位…"
            accLabel.text = "精度 --"
            brgLabel.text = "航向 --"
            if lastHeading >= 0 {
                brgLabel.text = String(format: "航向 %.0f°%@", lastHeading, degToDir(lastHeading))
            }
        }
        if connections.isEmpty {
            statusPill.text = " 连接中… "
            statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        } else {
            statusPill.text = " 已连接车机 "
            statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        }
        localIpLabel.text = getLocalIp()
    }

    func degToDir(_ deg: Double) -> String {
        let dirs = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let idx = Int((deg + 22.5) / 45.0) % 8
        return dirs[idx]
    }

    @objc func pickFile() {
        filePicker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .import)
        filePicker?.delegate = self
        present(filePicker!, animated: true)
    }
}

extension RelayViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        uploadFile(url)
    }

    func uploadFile(_ url: URL) {
        guard !connections.isEmpty else {
            uploadProgressLabel.text = "未连接车机，无法上传"
            return
        }
        uploadProgressLabel.text = "读取文件…"
        guard let data = try? Data(contentsOf: url) else {
            uploadProgressLabel.text = "读取文件失败"
            return
        }
        let fileName = url.lastPathComponent
        let fileSize = data.count
        uploadProgressLabel.text = "上传中：\(fileName) (\(fileSize) 字节)…"
        let chunkSize = 4 * 1024 * 1024
        let base64 = data.base64EncodedString()
        let totalChunks = (base64.count + chunkSize - 1) / chunkSize
        let header = "FILE:\(fileName):\(fileSize):\(base64.count)\n"
        let headerData = header.data(using: .utf8)!
        let conn = connections.first!
        conn.send(content: headerData, completion: .contentProcessed { _ in
            self.sendChunks(base64: base64, chunkSize: chunkSize, totalChunks: totalChunks, currentChunk: 0, conn: conn)
        })
    }

    func sendChunks(base64: String, chunkSize: Int, totalChunks: Int, currentChunk: Int, conn: NWConnection) {
        guard currentChunk < totalChunks else {
            uploadProgressLabel.text = "✓ 上传完成 → 车机 /sdcard/WirelessTransmission/"
            return
        }
        let start = currentChunk * chunkSize
        let end = min(start + chunkSize, base64.count)
        let chunk = String(base64[base64.index(base64.startIndex, offsetBy: start)..<base64.index(base64.startIndex, offsetBy: end)])
        conn.send(content: chunk.data(using: .utf8)!, completion: .contentProcessed { _ in
            self.uploadProgressLabel.text = "上传中：\(currentChunk + 1)/\(totalChunks) 批…"
            self.sendChunks(base64: base64, chunkSize: chunkSize, totalChunks: totalChunks, currentChunk: currentChunk + 1, conn: conn)
        })
    }
}
