import UIKit
import CoreLocation
import Network
import MobileCoreServices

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

    // MARK: - 鏍稿績
    static let relayVersion = "v2.15"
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

    // MARK: - UI
    func buildUI() {
        titleLabel.text = "GPS 涓户 \(RelayViewController.relayVersion)"
        titleLabel.font = .boldSystemFont(ofSize: 22)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .left

        statusPill.text = " 鍚姩涓€?"
        statusPill.font = .boldSystemFont(ofSize: 13)
        statusPill.textColor = .white
        statusPill.textAlignment = .center
        statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        statusPill.layer.cornerRadius = 13
        statusPill.clipsToBounds = true

        let head = UIStackView(arrangedSubviews: [titleLabel, UIView(), statusPill])
        head.axis = .horizontal
        head.spacing = 12

        // 閫熷害澶у崱
        cardView.backgroundColor = .secondarySystemBackground
        cardView.layer.cornerRadius = 18

        speedLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 64, weight: .bold)
        speedLabel.textColor = .systemGreen
        speedLabel.textAlignment = .center
        speedLabel.text = "0"

        speedUnitLabel.text = "km/h 路 杞︽満 CAN 杞﹂€?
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

        // 鏈満 IP 鍗?        ipCardView.backgroundColor = .secondarySystemBackground
        ipCardView.layer.cornerRadius = 14
        let ipTitle = UILabel()
        ipTitle.text = "鏈満 IP锛堣溅鏈鸿繛杩欎釜锛?
        ipTitle.font = .systemFont(ofSize: 12)
        ipTitle.textColor = .secondaryLabel
        ipTitle.textAlignment = .center
        localIpLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 24, weight: .bold)
        localIpLabel.textColor = .systemGreen
        localIpLabel.textAlignment = .center
        localIpLabel.text = "鑾峰彇涓€?
        let ipStack = UIStackView(arrangedSubviews: [ipTitle, localIpLabel])
        ipStack.axis = .vertical
        ipStack.spacing = 6
        ipStack.translatesAutoresizingMaskIntoConstraints = false
        ipCardView.addSubview(ipStack)

        hintLabel.text = "杞︽満绔嬀銆屽惎鐢ㄣ€岻P 鐣欑┖ 鈫?鑷姩鍙戠幇锛堥渶鍚屼竴 WiFi锛?
        hintLabel.font = .systemFont(ofSize: 12)
        hintLabel.textColor = .tertiaryLabel
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0

        // 鏂囦欢涓婁紶
        let uploadBtn = UIButton(type: .system)
        uploadBtn.setTitle("涓婁紶鏂囦欢鍒拌溅鏈?, for: .normal)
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

    // v1.2: 鍙栨湰鏈?IP鈥斺€斿吋瀹圭儹鐐癸紙bridge/ap0 绛夋墍鏈夐潪鍥炵幆 IPv4锛?    func getLocalIp() -> String {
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
        return address ?? "鏈幏鍙栧埌锛堟鏌?WiFi锛?
    }

    // MARK: - TCP Server (8888)
    func startServer() {
        do {
            listener = try NWListener(using: .tcp, on: 8888)
            listener?.stateUpdateHandler = { state in
                if case .ready = state {
                    self.statusPill.text = " 杩炴帴涓€?"
                    self.statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
                }
                if case .failed = state {
                    self.statusPill.text = " 绔彛鍗犵敤 "
                    self.statusPill.backgroundColor = UIColor.systemRed.withAlphaComponent(0.7)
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

    // MARK: - UDP 鍙戠幇搴旂瓟锛?889锛?    func startDiscoveryListener() {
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
            "bearing": loc.course >= 0 ? loc.course : -1,
            "heading": lastHeading,
            "hacc": lastHeadingAcc,
            "accuracy": loc.horizontalAccuracy,
            "speed": lastCarSpeed,
            "ver": RelayViewController.relayVersion,
            "ts": Int(loc.timestamp.timeIntervalSince1970 * 1000),  // v70: GPS fix 鏃堕棿
            "fixMs": Int(Date().timeIntervalSince1970 * 1000)
        ]

        if let data = try? JSONSerialization.data(withJSONObject: response) {
            for conn in connections {
                conn.send(content: data, completion: .contentProcessed { _ in })
            }
        }
    }

    // MARK: - GPS 鍥炶皟
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let l = locations.last {
            latLonLabel.text = String(format: "%.5f掳N  %.5f掳E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "绮惧害 %.1f绫?, l.horizontalAccuracy)
            let displayBrg = l.course >= 0 ? l.course : (lastHeading >= 0 ? lastHeading : 0)
            brgLabel.text = String(format: "鑸悜 %.0f掳%@", displayBrg, degToDir(displayBrg))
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
            latLonLabel.text = "瀹氫綅鏉冮檺琚嫆鈥斺€斿幓璁剧疆寮€鍚?
            accLabel.text = "璁剧疆 鈫?闅愮 鈫?瀹氫綅"
            brgLabel.text = "鎺堟潈銆屼娇鐢ㄦ湡闂淬€?
        }
    }

    // MARK: - UI 鍒锋柊
    func refreshUI() {
        let loc = locManager.location
        speedLabel.text = String(format: "%.0f", lastCarSpeed)
        if let l = loc, l.coordinate.latitude != 0 {
            latLonLabel.text = String(format: "%.5f掳N  %.5f掳E", l.coordinate.latitude, l.coordinate.longitude)
            accLabel.text = String(format: "绮惧害 %.1f绫?, l.horizontalAccuracy)
            let displayBrg2 = l.course >= 0 ? l.course : (lastHeading >= 0 ? lastHeading : 0)
            brgLabel.text = String(format: "鑸悜 %.0f掳%@", displayBrg2, degToDir(displayBrg2))
        } else {
            latLonLabel.text = "GPS 绛夊緟瀹氫綅鈥?
            accLabel.text = "绮惧害 --"
            brgLabel.text = "鑸悜 --"
            if lastHeading >= 0 {
                brgLabel.text = String(format: "鑸悜 %.0f掳%@", lastHeading, degToDir(lastHeading))
            }
        }
        if connections.isEmpty {
            statusPill.text = " 杩炴帴涓€?"
            statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        } else {
            statusPill.text = " 宸茶繛鎺ヨ溅鏈?"
            statusPill.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        }
        localIpLabel.text = getLocalIp()
    }

    func degToDir(_ deg: Double) -> String {
        let dirs = ["鍖?, "涓滃寳", "涓?, "涓滃崡", "鍗?, "瑗垮崡", "瑗?, "瑗垮寳"]
        let idx = Int((deg + 22.5) / 45.0) % 8
        return dirs[idx]
    }

    // MARK: - 鏂囦欢涓婁紶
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
            uploadProgressLabel.text = "鏈繛鎺ヨ溅鏈猴紝鏃犳硶涓婁紶"
            return
        }
        uploadProgressLabel.text = "璇诲彇鏂囦欢鈥?
        guard let data = try? Data(contentsOf: url) else {
            uploadProgressLabel.text = "璇诲彇鏂囦欢澶辫触"
            return
        }
        let fileName = url.lastPathComponent
        let fileSize = data.count
        uploadProgressLabel.text = "涓婁紶涓細\(fileName) (\(fileSize) 瀛楄妭)鈥?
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
            uploadProgressLabel.text = "鉁?涓婁紶瀹屾垚 鈫?杞︽満 /sdcard/WirelessTransmission/"
            return
        }
        let start = currentChunk * chunkSize
        let end = min(start + chunkSize, base64.count)
        let chunk = String(base64[base64.index(base64.startIndex, offsetBy: start)..<base64.index(base64.startIndex, offsetBy: end)])
        conn.send(content: chunk.data(using: .utf8)!, completion: .contentProcessed { _ in
            self.uploadProgressLabel.text = "涓婁紶涓細\(currentChunk + 1)/\(totalChunks) 鐗団€?
            self.sendChunks(base64: base64, chunkSize: chunkSize, totalChunks: totalChunks, currentChunk: currentChunk + 1, conn: conn)
        })
    }
}
