import SwiftUI
import Foundation

// MARK: - 数据模型

struct Member: Identifiable, Codable, Hashable {
    var id = UUID()
    var childName: String
    var parentName: String
    var phone: String
    var birthday: String
    var note: String
    var createdAt = Date()
}

struct Card: Identifiable, Codable, Hashable {
    var id = UUID()
    var memberID: UUID
    var type: String          // 次卡 / 期限卡 / 储值卡
    var name: String
    var remaining: Int        // 次卡剩余次数
    var balance: Double       // 储值卡余额
    var expiry: Date?         // 期限卡到期日
    var active: Bool = true

    var isValid: Bool {
        guard active else { return false }
        switch type {
        case "次卡": return remaining > 0
        case "储值卡": return balance > 0
        case "期限卡":
            if let e = expiry { return e >= Calendar.current.startOfDay(for: Date()) }
            return true
        default: return false
        }
    }
    var statusText: String {
        switch type {
        case "次卡": return "剩余 \(remaining) 次"
        case "储值卡": return "余额 ¥\(String(format: "%.0f", balance))"
        case "期限卡":
            if let e = expiry { return "到期 \(fmtDate(e))" }
            return "长期有效"
        default: return ""
        }
    }
}

struct Txn: Identifiable, Codable, Hashable {
    var id = UUID()
    var date = Date()
    var kind: String          // 入场 / 散客 / 办卡 / 充值 / 收银
    var amount: Double        // 收款金额，核销为 0
    var method: String        // 现金 / 微信 / 支付宝 / 刷卡核销
    var note: String
}

struct Product: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var price: Double
}

struct AppData: Codable {
    var members: [Member] = []
    var cards: [Card] = []
    var txns: [Txn] = []
    var products: [Product] = [
        Product(name: "防滑袜", price: 10),
        Product(name: "矿泉水", price: 5),
        Product(name: "饮料", price: 8),
        Product(name: "小玩具", price: 20)
    ]
}

func fmtDate(_ d: Date) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d)
}
func fmtTime(_ d: Date) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MM-dd HH:mm"; return f.string(from: d)
}
func money(_ v: Double) -> String { "¥" + String(format: "%.0f", v) }

// MARK: - 存储

final class Store: ObservableObject {
    @Published var data = AppData() { didSet { save() } }
    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("playground-data.json")
    }
    init() {
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
            data = decoded
        }
    }
    private func save() {
        if let raw = try? JSONEncoder().encode(data) {
            try? raw.write(to: fileURL, options: .atomic)
        }
    }
    func cards(of member: Member) -> [Card] { data.cards.filter { $0.memberID == member.id } }
    func addTxn(kind: String, amount: Double, method: String, note: String) {
        data.txns.insert(Txn(kind: kind, amount: amount, method: method, note: note), at: 0)
    }
    /// 核销入场，返回结果说明
    func checkin(member: Member, ticketPrice: Double) -> String {
        guard let idx = data.cards.firstIndex(where: { $0.memberID == member.id && $0.isValid }) else {
            return "该会员没有可用卡，请先办卡或充值"
        }
        var card = data.cards[idx]
        switch card.type {
        case "次卡":
            card.remaining -= 1
            data.cards[idx] = card
            addTxn(kind: "入场", amount: 0, method: "刷卡核销", note: "\(member.childName) 次卡扣1次，剩\(card.remaining)次")
            return "\(member.childName) 入场成功，次卡剩余 \(card.remaining) 次"
        case "期限卡":
            addTxn(kind: "入场", amount: 0, method: "刷卡核销", note: "\(member.childName) 期限卡入场")
            return "\(member.childName) 入场成功（期限卡）"
        case "储值卡":
            guard card.balance >= ticketPrice else { return "储值余额不足（\(money(card.balance))），请充值" }
            card.balance -= ticketPrice
            data.cards[idx] = card
            addTxn(kind: "入场", amount: 0, method: "刷卡核销", note: "\(member.childName) 储值扣\(money(ticketPrice))，剩\(money(card.balance))")
            return "\(member.childName) 入场成功，储值余额 \(money(card.balance))"
        default:
            return "卡类型异常"
        }
    }
}

// MARK: - App 入口

@main
struct PlaygroundApp: App {
    @StateObject var store = Store()
    var body: some Scene {
        WindowGroup {
            TabView {
                FrontDeskView().tabItem { Label("前台", systemImage: "person.badge.key") }
                MembersView().tabItem { Label("会员", systemImage: "person.2") }
                CashierView().tabItem { Label("收银", systemImage: "cart") }
                StatsView().tabItem { Label("统计", systemImage: "chart.bar") }
            }
            .environmentObject(store)
        }
    }
}
