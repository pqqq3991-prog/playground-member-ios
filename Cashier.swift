import SwiftUI
import Foundation

// MARK: - 收银

struct CashierView: View {
    @EnvironmentObject var store: Store
    @State private var cart: [UUID: Int] = [:]
    @State private var method = "微信"
    @State private var message = ""
    @State private var showAddProduct = false

    var total: Double {
        cart.reduce(0.0) { sum, item in
            let p = store.data.products.first { $0.id == item.key }?.price ?? 0
            return sum + p * Double(item.value)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("商品（点 + 加入购物车）") {
                    ForEach(store.data.products) { p in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(p.name)
                                Text(money(p.price)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let n = cart[p.id], n > 0 {
                                Button("−") {
                                    if n <= 1 { cart[p.id] = nil } else { cart[p.id] = n - 1 }
                                }.buttonStyle(.bordered)
                                Text("\(n)").frame(width: 28)
                            }
                            Button("＋") { cart[p.id] = (cart[p.id] ?? 0) + 1 }.buttonStyle(.borderedProminent)
                        }
                    }
                    .onDelete { idx in
                        let ids = idx.map { store.data.products[$0].id }
                        store.data.products.removeAll { ids.contains($0.id) }
                    }
                    Button("＋ 添加商品") { showAddProduct = true }
                }
                Section("结算") {
                    Picker("收款方式", selection: $method) { ForEach(payMethods, id: \.self) { Text($0).tag($0) } }
                    HStack {
                        Text("合计").font(.headline)
                        Spacer()
                        Text(money(total)).font(.title3.bold())
                    }
                    Button("收款完成") {
                        let detail = cart.compactMap { item -> String? in
                            guard let p = store.data.products.first(where: { $0.id == item.key }) else { return nil }
                            return "\(p.name)×\(item.value)"
                        }.joined(separator: "、")
                        store.addTxn(kind: "收银", amount: total, method: method, note: detail)
                        message = "已收款 \(money(total))（\(method)）：\(detail)"
                        cart = [:]
                    }.disabled(cart.isEmpty)
                    if !message.isEmpty { Text(message).foregroundStyle(.blue).font(.subheadline) }
                }
            }
            .navigationTitle("收银")
            .sheet(isPresented: $showAddProduct) { AddProductView() }
        }
    }
}

struct AddProductView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var price = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("商品名（如 防滑袜）", text: $name)
                TextField("价格", text: $price).keyboardType(.decimalPad)
            }
            .navigationTitle("添加商品")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.data.products.append(Product(name: name, price: Double(price) ?? 0))
                        dismiss()
                    }.disabled(name.isEmpty)
                }
            }
        }
    }
}

// MARK: - 统计

struct StatsView: View {
    @EnvironmentObject var store: Store

    var todayTxns: [Txn] { store.data.txns.filter { Calendar.current.isDateInToday($0.date) } }
    var monthTxns: [Txn] {
        store.data.txns.filter { Calendar.current.isDate($0.date, equalTo: Date(), toGranularity: .month) }
    }
    func entryCount(_ txns: [Txn]) -> Int { txns.filter { $0.kind == "入场" || $0.kind == "散客" }.count }
    func revenue(_ txns: [Txn]) -> Double { txns.reduce(0) { $0 + $1.amount } }
    struct MethodSum: Identifiable {
        var id: String { method }
        let method: String
        let sum: Double
    }
    var methodSums: [MethodSum] {
        payMethods.compactMap { m in
            let sum = todayTxns.filter { $0.method == m }.reduce(0.0) { $0 + $1.amount }
            return sum > 0 ? MethodSum(method: m, sum: sum) : nil
        }
    }

    var lowCards: [Card] {
        store.data.cards.filter { c in
            (c.type == "次卡" && c.remaining > 0 && c.remaining <= 3) ||
            (c.type == "期限卡" && c.expiry != nil && c.expiry! <= Calendar.current.date(byAdding: .day, value: 7, to: Date())! && c.isValid)
        }
    }
    func memberName(_ id: UUID) -> String {
        store.data.members.first { $0.id == id }?.childName ?? "?"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("今日") {
                    LabeledContent("入场人次", value: "\(entryCount(todayTxns))")
                    LabeledContent("收款", value: money(revenue(todayTxns)))
                    ForEach(methodSums) { row in
                        LabeledContent("  \(row.method)", value: money(row.sum))
                    }
                }
                Section("本月") {
                    LabeledContent("入场人次", value: "\(entryCount(monthTxns))")
                    LabeledContent("收款", value: money(revenue(monthTxns)))
                    LabeledContent("会员总数", value: "\(store.data.members.count)")
                }
                if !lowCards.isEmpty {
                    Section("提醒：次数不足 / 快到期") {
                        ForEach(lowCards) { c in
                            Text("\(memberName(c.memberID)) · \(c.name)：\(c.statusText)")
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Section("全部记录") {
                    ForEach(Array(store.data.txns.prefix(50))) { t in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(t.note).font(.subheadline)
                                Text("\(fmtTime(t.date)) · \(t.kind) · \(t.method)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if t.amount > 0 { Text(money(t.amount)) }
                        }
                    }
                }
            }
            .navigationTitle("经营统计")
        }
    }
}
