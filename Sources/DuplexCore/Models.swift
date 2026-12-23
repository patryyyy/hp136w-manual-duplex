import Foundation

public enum FlipEdge: String, Codable, CaseIterable {
    case long
    case short

    public var displayName: String {
        switch self {
        case .long: return "长边（像翻书）"
        case .short: return "短边（像翻日历）"
        }
    }
}

public enum BackOrder: String, Codable, CaseIterable {
    case asc
    case desc

    public var displayName: String {
        switch self {
        case .asc: return "正序"
        case .desc: return "逆序"
        }
    }
}

public enum BlankSide: String, Codable, CaseIterable {
    case leading
    case trailing

    public var displayName: String {
        switch self {
        case .leading: return "开头"
        case .trailing: return "结尾"
        }
    }
}

public enum HandoffMode: String, Codable, CaseIterable {
    /// 正面完成后由 Mac 端确认（Enter / 对话框 / 自动继续）。
    case mac
    /// 单个 QPDL 任务里由打印机暂停，翻面后按打印机面板按键继续。
    case printerButton = "printer-button"

    public var displayName: String {
        switch self {
        case .mac: return "Mac 上确认"
        case .printerButton: return "打印机面板按键"
        }
    }
}

public struct DuplexConfig: Codable {
    /// 上次使用的队列名；为空时自动发现 136w。
    public var queue: String?
    public var flip: FlipEdge
    /// 0 或 180
    public var rotation: Int
    public var backOrder: BackOrder
    public var blankSide: BlankSide
    /// 背面内容相对正面在 PDF 坐标中的偏移（mm）；仅高级手动调整用。
    public var offsetX: Double
    public var offsetY: Double
    public var media: String
    public var calibrated: Bool
    public var printerModel: String?
    public var calibratedAt: Date?
    /// 正面与背面之间的交接方式。
    public var handoff: HandoffMode

    private enum CodingKeys: String, CodingKey {
        case queue, flip, rotation, backOrder, blankSide
        case offsetX, offsetY, media, calibrated, printerModel, calibratedAt, handoff
    }

    public init(
        queue: String? = nil,
        flip: FlipEdge = .long,
        rotation: Int = 0,
        backOrder: BackOrder = .desc,
        blankSide: BlankSide = .leading,
        offsetX: Double = 0,
        offsetY: Double = 0,
        media: String = "A4",
        calibrated: Bool = false,
        printerModel: String? = nil,
        calibratedAt: Date? = nil,
        handoff: HandoffMode = .printerButton
    ) {
        self.queue = queue
        self.flip = flip
        self.rotation = rotation
        self.backOrder = backOrder
        self.blankSide = blankSide
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.media = media
        self.calibrated = calibrated
        self.printerModel = printerModel
        self.calibratedAt = calibratedAt
        self.handoff = handoff
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        queue = try container.decodeIfPresent(String.self, forKey: .queue)
        flip = try container.decodeIfPresent(FlipEdge.self, forKey: .flip) ?? .long
        rotation = try container.decodeIfPresent(Int.self, forKey: .rotation) ?? 0
        backOrder = try container.decodeIfPresent(BackOrder.self, forKey: .backOrder) ?? .desc
        blankSide = try container.decodeIfPresent(BlankSide.self, forKey: .blankSide) ?? .leading
        offsetX = try container.decodeIfPresent(Double.self, forKey: .offsetX) ?? 0
        offsetY = try container.decodeIfPresent(Double.self, forKey: .offsetY) ?? 0
        media = try container.decodeIfPresent(String.self, forKey: .media) ?? "A4"
        calibrated = try container.decodeIfPresent(Bool.self, forKey: .calibrated) ?? false
        printerModel = try container.decodeIfPresent(String.self, forKey: .printerModel)
        calibratedAt = try container.decodeIfPresent(Date.self, forKey: .calibratedAt)
        handoff = try container.decodeIfPresent(HandoffMode.self, forKey: .handoff) ?? .printerButton
    }

    public static let `default` = DuplexConfig()

    public var normalizedRotation: Int {
        ((rotation % 360) + 360) % 360
    }
}

public enum ConfigStore {
    public static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HP136wDuplex", isDirectory: true)
    }

    public static var fileURL: URL {
        directory.appendingPathComponent("config.json")
    }

    public static func load(from url: URL? = nil) -> DuplexConfig {
        let target = url ?? fileURL
        guard let data = try? Data(contentsOf: target) else { return .default }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(DuplexConfig.self, from: data)) ?? .default
    }

    public static func save(_ config: DuplexConfig) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(config).write(to: fileURL, options: .atomic)
    }
}