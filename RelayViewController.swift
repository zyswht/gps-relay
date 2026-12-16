import UIKit
import CoreLocation
import Network
import MobileCoreServices

class RelayViewController: UIViewController, CLLocationManagerDelegate {
    
    // MARK: - UI（深色卡片风 v1.2）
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
    
    // MARK: - 核心
    static let relayVersion = "v1.7"  // 广播给车机显示
    let locManager = CLLocationManager()
    var lastHeading: Double = -1.0  // v1.7: 磁力计航向（trueHeading）
    var lastHeadingAcc: Double = -1.0  // v1.7: 磁力计航向精度（度，<30 才可信）
    var uploadProgressLabel: UILabel!  // v1.9: 上传进度提示
    var filePicker: UIDocumentPickerViewController?  // v2.0: 保持引用防释放
    var listener: NWListener?
    var udpListener: NWListener?
    var connections: [NWConnection] = []
    var lastCarSpeed: Double = 0.0
    var lastCarRxTs: TimeInterval = 0
    
    let pillBg = UIColor(red: 0.10, green: 0.45, blue: 0.25, alpha: 1.0)
    let pillBgOff = UIColor(red: 0.35, green: 0.20, blue: 0.20, alpha: 1.0)
    let cardBg = UIColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 1.0)
    let textDim = UIColor(white: 0.55, alpha: 1.0)
    let textMain = UIColor(white: 0.90, alpha: 1.0)
    let accent = UIColor(red: 0.30, green: 0.85, blue: 0.55, alpha: 1.0)
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.06, green: 0.09, blue: 0.13, alpha: 1.0)
        buildUI()
        
        locManager.delegate = self
        locManager.desiredAccuracy = kCLLocationAccuracyBest
        locManager.distanceFilter = kCLDistanceFilterNone  // v1.2: 无过滤——每拍都回调，界面数据活起来
        locManager.activityType = .otherNavigation
        locManager.allowsBackgroundLocationUpdates = true
        locManager.pausesLocationUpdatesAutomatically = false
        if locManager.authorizationStatus == .notDetermined {
            locManager.requestWhenInUseAuthorization()
        }
        locManager.startUpdatingLocation()
        // v1.7: 磁力计航向——校准车机陀螺漂移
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
        // 顶部标题 + 状态胶囊
        titleLabel.text = "GPS 中继 \(RelayViewController.relayVersion)"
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
        cardView.backgroundColor = cardBg
        cardView.layer.cornerRadius = 18
        
        speedLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 64, weight: .bold)
        speedLabel.textColor = accent
        speedLabel.textAlignment = .center
        speedLabel.text = "0"
        
        speedUnitLabel.text = "km/h · 车机 CAN 车速"
        speedUnitLabel.font = .systemFont(ofSize: 12)
        speedUnitLabel.textColor = textDim
        speedUnitLabel.textAlignment = .center
        
        latLonLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        accLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        brgLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        [latLonLabel, accLabel, brgLabel].forEach {
            $0.textColor = textMain
            $0.textAlignment = .center
            $0.numberOfLines = 1
        }
        
        let dataStack = UIStackView(arrangedSubviews: [speedLabel, speedUnitLabel, UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 8)), latLonLabel, accLabel, brgLabel])
        dataStack.axis = .vertical
        dataStack.spacing = 10
        dataStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(dataStack)
        
        // 本机 IP 卡
        ipCardView.backgroundColor = cardBg
        ipCardView.layer.cornerRadius = 14
        let ipTitle = UILabel()
        ipTitle.text = "本机 IP（车机连这个）"
        ipTitle.font = .systemFont(ofSize: 12)
        ipTitle.textColor = textDim
        ipTitle.textAlignment = .center
        localIpLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 24, weight: .bold)
        localIpLabel.textColor = accent
        localIpLabel.textAlignment = .center
        localIpLabel.text = "获取中…"
        let ipStack = UIStackView(arrangedSubviews: [ipTitle, localIpLabel])
        ipStack.axis = .vertical
        ipStack.spacing = 6
        ipStack.translatesAutoresizingMaskIntoConstraints = false
        ipCardView.addSubview(ipStack)
        
        hintLabel.text = "车机端勾「启用」IP 留空 → 自动发现（需同一 WiFi）"
        hintLabel.font = .systemFont(ofSize: 12)
        hintLabel.textColor = UIColor(white: 0.45, alpha: 1.0)
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0
        
        // v1.9: 文件上传——选文件发到车机 /sdcard/WirelessTransmission/
        let uploadBtn = UIButton(type: .system)
        uploadBtn.setTitle("上传文件到车机", for: .normal)
        uploadBtn.titleLabel?.font = .boldSystemFont(ofSize: 17)
        uploadBtn.titleLabel?.textColor = .white
        uploadBtn.backgroundColor = accent
        uploadBtn.layer.cornerRadius = 12
        uploadBtn.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        uploadBtn.addTarget(self, action: #selector(pickFile), for: .touchUpInside)
        
        uploadProgressLabel = UILabel()
        uploadProgressLabel.font = .systemFont(ofSize: 13)
        uploadProgressLabel.textColor = textDim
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
            cardView.heightAnchor.constraint(greaterThanOrEqualToConstant: 250),
            dataStack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 26),
            dataStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            dataStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            dataStack.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -20),
            ipStack.topAnchor.constraint(equalTo: ipCardView.topAnchor, constant: 16),
            ipStack.leadingAnchor.constraint(equalTo: ipCardView.leadingAnchor, constant: 16),
            ipStack.trailingAnchor.constraint(equalTo: ipCardView.trailingAnchor, constant: -16),
            ipStack.bottomAnchor.constraint(lessThanOrEqualTo: ipCardView.bottomAnchor, constant: -16),
        ])
    }
    
    // v1.2: 取 WiFi 本机 IP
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
                   name.hasPrefix("en") {
                    var addr = UnsafeRawPointer(sa).load(as: sockaddr_in.self)
                    if addr.sin_addr.s_addr != INADDR_ANY {
                        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        if inet_ntop(AF_INET, &addr.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                            let s = String(cString: buf)
                            if !s.hasPrefix("127.") {
                                address = s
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
    
    // v1.1: 车机保活——10s 没收到车机数据则断开等重连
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
            "bearing": loc.course >= 0 ? loc.course : -1,  // v1.5: 静止时 course 无效发 -1，车机保留陀螺航向（防拽向正北）
            "heading": lastHeading,  // v1.7: 磁力计航向——校准车机陀螺漂移
            "hacc": lastHeadingAcc,  // v1.7: 磁力计航向精度（度，<30 才可信，地库干扰大不校准）
            "accuracy": loc.horizontalAccuracy,
            "speed": lastCarSpeed,
            "ver": RelayViewController.relayVersion,  // v1.4: 车机端显示手机版本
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
        // v1.2: 每拍直接刷——坐标/航向实时动
        if let l = locations.last {
            latLonLabel.text = String(format: "%.5f°N  %.5f°E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "精度 %.1f米", l.horizontalAccuracy)
            brgLabel.text = String(format: "航向 %.0f°%@", l.course >= 0 ? l.course : 0, degToDir(l.course >= 0 ? l.course : 0))
        }
    }
    
    // v1.7: 磁力计航向——校准车机陀螺漂移
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if newHeading.trueHeading >= 0 {
            lastHeading = newHeading.trueHeading
            lastHeadingAcc = newHeading.headingAccuracy  // v1.7: 精度（度）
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
            brgLabel.text = String(format: "航向 %.0f°%@", l.course >= 0 ? l.course : 0, degToDir(l.course >= 0 ? l.course : 0))
        } else {
            latLonLabel.text = "GPS 等待定位…"
            accLabel.text = "精度 --"
            brgLabel.text = "航向 --"
        }
        if connections.isEmpty {
            statusPill.text = " 连接中… "
            statusPill.backgroundColor = pillBg
        } else {
            statusPill.text = " 已连接车机 "
            statusPill.backgroundColor = pillBg
        }
        localIpLabel.text = getLocalIp()
    }

    // v1.6: 航向方向文字
    func degToDir(_ deg: Double) -> String {
        let dirs = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let idx = Int((deg + 22.5) / 45.0) % 8
        return dirs[idx]
    }

    // v1.9: 选文件上传到车机 /sdcard/WirelessTransmission/
    @objc func pickFile() {
        // v2.3: 用旧 API（documentTypes 字符串）——更兼容 AltStore/SideStore 重签环境
        filePicker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .import)
        filePicker?.delegate = self
        present(filePicker!, animated: true)
    }
}

// v1.9: 文件上传委托
extension RelayViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        print("v2.2 picker callback: \(urls.count) files")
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
        // v2.5: 文件名只取纯文件名部分（去路径），不编码——车机侧 UTF-8 接收
        let fileName = url.lastPathComponent
        let fileSize = data.count
        uploadProgressLabel.text = "上传中：\(fileName) (\(fileSize) 字节)…"
        // v2.5: 分片发送——大文件一次 send 会失败，每 256KB 一片
        let chunkSize = 256 * 1024
        var offset = 0
        let base64 = data.base64EncodedString()
        let totalChunks = (base64.count + chunkSize - 1) / chunkSize
        var currentChunk = 0
        // 先发头
        let header = "FILE:\(fileName):\(fileSize):\(base64.count)\n"
        let headerData = header.data(using: .utf8)!
        let conn = connections.first!
        conn.send(content: headerData, completion: .contentProcessed { _ in
            // 分片发 base64 内容
            self.sendChunks(base64: base64, chunkSize: chunkSize, totalChunks: totalChunks, currentChunk: 0, conn: conn)
        })
    }
    
    // v2.5: 分片发送——每 256KB 一片，发完一片发下一片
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
        uploadProgressLabel.text = "读取文件…"
        guard let data = try? Data(contentsOf: url) else {
            uploadProgressLabel.text = "读取文件失败"
            return
        }
        let fileName = url.lastPathComponent
        let fileSize = data.count
        uploadProgressLabel.text = "上传中：\(fileName) (\(fileSize) 字节)…"
        // v2.4: base64 编码传输——避免二进制内容经 StringBuilder 损坏
        let base64 = data.base64EncodedString()
        let header = "FILE:\(fileName):\(fileSize):\(base64.count)\n"
        let fullData = (header + base64).data(using: .utf8)!
        let conn = connections.first!
        conn.send(content: fullData, completion: .contentProcessed { _ in
            self.uploadProgressLabel.text = "✓ \(fileName) 上传完成 → 车机 /sdcard/WirelessTransmission/"
        })
    }
}
