import UIKit
import CoreLocation
import Network
import MobileCoreServices

// v2.12: 指南针——仿苹果原生指南针：指针固定指北，表盘随航向旋转
class CompassView: UIView {
    var heading: Double = 0 {
        didSet { updateSmooth() }
    }
    private var smoothedHeading: Double = 0

    private func updateSmooth() {
        let diff = heading - smoothedHeading
        let normDiff = atan2(sin(diff * .pi / 180), cos(diff * .pi / 180)) * 180 / .pi
        smoothedHeading += normDiff * 0.15
        if smoothedHeading < 0 { smoothedHeading += 360 }
        if smoothedHeading >= 360 { smoothedHeading -= 360 }
        setNeedsDisplay()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        setNeedsDisplay()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        setNeedsDisplay()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        let bounds = self.bounds
        let cx = bounds.midX
        let cy = bounds.midY
        let radius = min(bounds.width, bounds.height) / 2 - 18

        // 适配深浅色
        let isDark = traitCollection.userInterfaceStyle == .dark
        let dialColor = isDark ? UIColor(white: 0.10, alpha: 1.0) : UIColor(white: 0.95, alpha: 1.0)
        let ringColor = isDark ? UIColor(white: 0.28, alpha: 1.0) : UIColor(white: 0.75, alpha: 1.0)
        let tickColor = isDark ? UIColor(white: 0.40, alpha: 1.0) : UIColor(white: 0.55, alpha: 1.0)
        let labelColor = isDark ? UIColor.white : UIColor.black
        let numColor = isDark ? UIColor(white: 0.55, alpha: 1.0) : UIColor(white: 0.40, alpha: 1.0)

        // 背景圆
        let bgRect = CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
        let bgPath = UIBezierPath(ovalIn: bgRect)
        dialColor.setFill()
        bgPath.fill()
        ringColor.setStroke()
        bgPath.lineWidth = 2
        bgPath.stroke()

        // 表盘旋转——苹果指南针是表盘转、指针固定指北
        let headingRad = smoothedHeading * .pi / 180

        // 保存图形状态，旋转表盘
        let ctx = UIGraphicsGetCurrentContext()
        ctx?.saveGState()
        ctx?.translateBy(x: cx, y: cy)
        ctx?.rotate(by: headingRad)
        ctx?.translateBy(x: -cx, y: -cy)

        // 刻度线（每 30°，每 10° 短刻度）
        for i in 0..<36 {
            let angle = (Double(i) * 10.0 - 90.0) * .pi / 180
            let isMajor = (i % 3 == 0)  // 每 30° 主刻度
            let innerR = radius - (isMajor ? 14 : 8)
            let x1 = cx + cos(angle) * (radius - 4)
            let y1 = cy + sin(angle) * (radius - 4)
            let x2 = cx + cos(angle) * innerR
            let y2 = cy + sin(angle) * innerR
            let tickPath = UIBezierPath()
            tickPath.move(to: CGPoint(x: x1, y: y1))
            tickPath.addLine(to: CGPoint(x: x2, y: y2))
            tickColor.setStroke()
            tickPath.lineWidth = isMajor ? 2 : 1
            tickPath.stroke()
        }

        // 度数标签（每 30°：0, 30, 60, ... 330）
        let numAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: numColor
        ]
        for i in 0..<12 {
            let deg = Double(i) * 30.0
            let angle = (deg - 90.0) * .pi / 180
            let numR = radius - 26
            let x = cx + cos(angle) * numR - 8
            let y = cy + sin(angle) * numR + 4
            let degStr = deg == 0 ? "N" : String(format: "%.0f", deg)
            degStr.draw(at: CGPoint(x: x, y: y), withAttributes: numAttrs)
        }

        // N/E/S/W 标签（在表盘外侧）
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 14),
            .foregroundColor: labelColor
        ]
        let labelR = radius + 14
        "N".draw(at: CGPoint(x: cx - 6, y: cy - labelR - 10), withAttributes: labelAttrs)
        "E".draw(at: CGPoint(x: cx + labelR - 4, y: cy - 7), withAttributes: labelAttrs)
        "S".draw(at: CGPoint(x: cx - 6, y: cy + labelR - 4), withAttributes: labelAttrs)
        "W".draw(at: CGPoint(x: cx - labelR - 4, y: cy - 7), withAttributes: labelAttrs)

        ctx?.restoreGState()

        // ===== 指针——固定指北（红色三角朝上）=====
        let needleRad = radius - 16
        // 北半（红）——固定朝上
        let northPath = UIBezierPath()
        northPath.move(to: CGPoint(x: cx, y: cy - needleRad))
        northPath.addLine(to: CGPoint(x: cx - 7, y: cy))
        northPath.addLine(to: CGPoint(x: cx + 7, y: cy))
        northPath.close()
        UIColor(red: 0.90, green: 0.20, blue: 0.20, alpha: 1.0).setFill()
        northPath.fill()

        // 南半（灰）——固定朝下
        let southPath = UIBezierPath()
        southPath.move(to: CGPoint(x: cx, y: cy + needleRad))
        southPath.addLine(to: CGPoint(x: cx - 7, y: cy))
        southPath.addLine(to: CGPoint(x: cx + 7, y: cy))
        southPath.close()
        UIColor(white: 0.65, alpha: 1.0).setFill()
        southPath.fill()

        // 中心点
        let centerPath = UIBezierPath(ovalIn: CGRect(x: cx - 4, y: cy - 4, width: 8, height: 8))
        UIColor(white: 0.9, alpha: 1.0).setFill()
        centerPath.fill()
        UIColor(white: 0.3, alpha: 1.0).setStroke()
        centerPath.lineWidth = 1
        centerPath.stroke()
    }
}

class RelayViewController: UIViewController, CLLocationManagerDelegate {

    // MARK: - UI
    let titleLabel = UILabel()
    let statusPill = UILabel()
    let speedLabel = UILabel()
    let speedUnitLabel = UILabel()
    let latLonLabel = UILabel()
    let accLabel = UILabel()
    let brgLabel = UILabel()
    let localIpLabel = UILabel()
    let hintLabel = UILabel()
    let cardView = UIView()
    let ipCardView = UIView()
    let compassView = CompassView()

    // MARK: - 核心
    static let relayVersion = "v2.14"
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

        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.broadcastPosition()
            self?.refreshUI()
        }
        Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.pruneDeadConnections()
        }
        refreshUI()
    }

    // MARK: - UI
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

        // 速度大卡
        cardView.backgroundColor = .secondarySystemBackground
        cardView.layer.cornerRadius = 18

        speedLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 64, weight: .bold)
        speedLabel.textColor = .systemGreen
        speedLabel.textAlignment = .center
        speedLabel.text = "0"

        speedUnitLabel.text = "km/h · 车机 CAN 车速"
        speedUnitLabel.font = .systemFont(ofSize: 12)
        speedUnitLabel.textColor = .secondaryLabel
        speedUnitLabel.textAlignment = .center

        latLonLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        accLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        brgLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        [latLonLabel, accLabel, brgLabel].forEach {
            $0.textColor = .label
            $0.textAlignment = .center
            $0.numberOfLines = 1
        }

        let dataStack = UIStackView(arrangedSubviews: [speedLabel, speedUnitLabel, UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 8)), latLonLabel, accLabel, brgLabel])
        dataStack.axis = .vertical
        dataStack.spacing = 10
        dataStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(dataStack)

        // 指南针卡
        let compassCard = UIView()
        compassCard.backgroundColor = .secondarySystemBackground
        compassCard.clipsToBounds = false
        compassCard.layer.cornerRadius = 18
        compassCard.addSubview(compassView)
        compassView.translatesAutoresizingMaskIntoConstraints = false
        compassView.clipsToBounds = false
        NSLayoutConstraint.activate([
            compassView.centerXAnchor.constraint(equalTo: compassCard.centerXAnchor),
            compassView.centerYAnchor.constraint(equalTo: compassCard.centerYAnchor),
            compassView.widthAnchor.constraint(equalToConstant: 150),
            compassView.heightAnchor.constraint(equalToConstant: 150),
        ])

        // 本机 IP 卡
        ipCardView.backgroundColor = .secondarySystemBackground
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

        // 文件上传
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

        let root = UIStackView(arrangedSubviews: [head, cardView, compassCard, ipCardView, hintLabel, uploadStack])
        root.axis = .vertical
        root.spacing = 16
        root.translatesAutoresizingMaskIntoConstraints = false
        root.clipsToBounds = false
        view.addSubview(root)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            statusPill.widthAnchor.constraint(greaterThanOrEqualToConstant: 90),
            statusPill.heightAnchor.constraint(equalToConstant: 26),
            cardView.heightAnchor.constraint(greaterThanOrEqualToConstant: 250),
            dataStack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 26),
            dataStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            dataStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            dataStack.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -20),
            ipStack.topAnchor.constraint(equalTo: ipCardView.topAnchor, constant: 16),
            ipStack.leadingAnchor.constraint(equalTo: ipCardView.leadingAnchor, constant: 16),
            ipStack.trailingAnchor.constraint(equalTo: ipCardView.trailingAnchor, constant: -16),
            ipStack.bottomAnchor.constraint(lessThanOrEqualTo: ipCardView.bottomAnchor, constant: -16),
            compassCard.heightAnchor.constraint(equalToConstant: 210),
            compassCard.widthAnchor.constraint(greaterThanOrEqualToConstant: 200),
        ])
    }

    // v1.2: 取本机 IP——兼容热点（bridge/ap0 等所有非回环 IPv4）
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
                   !name.hasPrefix("lo") {  // v2.12: 不限 en——热点接口 bridge/ap0 也取
                    var addr = UnsafeRawPointer(sa).load(as: sockaddr_in.self)
                    if addr.sin_addr.s_addr != INADDR_ANY {
                        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        if inet_ntop(AF_INET, &addr.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                            let s = String(cString: buf)
                            if !s.hasPrefix("127.") {
                                // v2.12: 优先 WiFi（en），热点（bridge/ap0）兜底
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

    // MARK: - TCP Server (8888)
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

    // MARK: - UDP 发现应答（8889）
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
            "bearing": loc.course >= 0 ? loc.course : -1,
            "heading": lastHeading,
            "hacc": lastHeadingAcc,
            "accuracy": loc.horizontalAccuracy,
            "speed": lastCarSpeed,
            "ver": RelayViewController.relayVersion,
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
        if let l = locations.last {
            latLonLabel.text = String(format: "%.5f°N  %.5f°E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "精度 %.1f米", l.horizontalAccuracy)
            let displayBrg = l.course >= 0 ? l.course : (lastHeading >= 0 ? lastHeading : 0)
            brgLabel.text = String(format: "航向 %.0f°%@", displayBrg, degToDir(displayBrg))
            compassView.heading = displayBrg
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if newHeading.trueHeading >= 0 {
            lastHeading = newHeading.trueHeading
        } else if newHeading.headingAccuracy >= 0 {
            lastHeading = newHeading.magneticHeading
        }
        lastHeadingAcc = newHeading.headingAccuracy
        if lastHeading >= 0 {
            compassView.heading = lastHeading
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let cle = error as? CLError, cle.code == .denied {
            latLonLabel.text = "定位权限被拒——去设置开启"
            accLabel.text = "设置 → 隐私 → 定位"
            brgLabel.text = "授权「使用期间」"
        }
    }

    // MARK: - UI 刷新
    func refreshUI() {
        let loc = locManager.location
        speedLabel.text = String(format: "%.0f", lastCarSpeed)
        if let l = loc, l.coordinate.latitude != 0 {
            latLonLabel.text = String(format: "%.5f°N  %.5f°E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "精度 %.1f米", l.horizontalAccuracy)
            let displayBrg2 = l.course >= 0 ? l.course : (lastHeading >= 0 ? lastHeading : 0)
            brgLabel.text = String(format: "航向 %.0f°%@", displayBrg2, degToDir(displayBrg2))
            compassView.heading = displayBrg2
        } else {
            latLonLabel.text = "GPS 等待定位…"
            accLabel.text = "精度 --"
            brgLabel.text = "航向 --"
            if lastHeading >= 0 {
                compassView.heading = lastHeading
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

    // MARK: - 文件上传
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
        let chunkSize = 256 * 1024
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
            self.uploadProgressLabel.text = "上传中：\(currentChunk + 1)/\(totalChunks) 片…"
            self.sendChunks(base64: base64, chunkSize: chunkSize, totalChunks: totalChunks, currentChunk: currentChunk + 1, conn: conn)
        })
    }
}
