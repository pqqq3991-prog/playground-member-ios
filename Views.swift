import SwiftUI
import Foundation

let payMethods = ["微信", "支付宝", "现金"]

// MARK: - 前台核销

struct FrontDeskView: View {
    @EnvironmentObject var store: Store
    @State private var keyword = ""
    @State private var message = ""
    @State private var walkinPrice = "68"
    @State private var walkinMethod = "微信"
    @State private var ticketPrice = "68"

    var results: [Member] {
        if keyword.isEmpty { return [] }
        return store.data.members.filter {
            $0.childName.contains(keyword) || $0.parentName.contains(keyword) || $0.phone.contains(keyword)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("会员核销入场") {
                    TextField("输入手机号 / 孩子姓名 / 家长姓名", text: $keyword)
                        .keyboardType(.default)
                    HStack {
                        Text("储值卡单次扣费")
                        Spacer()
                        TextField("68", text: $ticketPrice).keyboardType(.decimalPad).frame(width: 70).multilineTextAlignment(.trailing)
                        Text("元")
                    }
                    ForEach(results) { m in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(m.childName).font(.headline)
                                Text("\(m.parentName) \(m.phone)").font(.caption).foregroundStyle(.secondary)
                                ForEach(store.cards(of: m)) { c in
                                    Text("\(c.name)：\(c.statusText)").font(.caption)
                                        .foregroundStyle(c.isValid ? Color.green : Color.red)
                                }
                            }
                            Spacer()
                            Button("核销入场") {
                                message = store.checkin(member: m, ticketPrice: Double(ticketPrice) ?? 0)
                            }.buttonStyle(.borderedProminent)
                        }
                    }
                    if !keyword.isEmpty && results.isEmpty {
                        Text("没找到会员，去「会员」页登记").foregroundStyle(.secondary)
                    }
                }
                Section("散客入场收费") {
                    HStack {
                        Text("单次票价")
                        Spacer()
                        TextField("68", text: $walkinPrice).keyboardType(.decimalPad).frame(width: 70).multilineTextAlignment(.trailing)
                        Text("元")
                    }
                    Picker("收款方式", selection: $walkinMethod) {
                        ForEach(payMethods, id: \.self) { Text($0).tag($0) }
                    }
                    Button("散客入场并收款") {
                        let amt = Double(walkinPrice) ?? 0
                        store.addTxn(kind: "散客", amount: amt, method: walkinMethod, note: "散客单次入场")
                        message = "散客入场成功，收款 \(money(amt))（\(walkinMethod)）"
                    }
                }
                if !message.isEmpty {
                    Section { Text(message).foregroundStyle(.blue) }
                }
                Section("最近记录") {
                    ForEach(Array(store.data.txns.prefix(10))) { t in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(t.note).font(.subheadline)
                                Text("\(fmtTime(t.date)) · \(t.kind) · \(t.method)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if t.amount > 0 { Text(money(t.amount)).font(.headline) }
                        }
                    }
                }
            }
            .navigationTitle("儿童乐园前台")
        }
    }
}

// MARK: - 会员

struct MembersView: View {
    @EnvironmentObject var store: Store
    @State private var keyword = ""
    @State private var showAdd = false

    var filtered: [Member] {
        if keyword.isEmpty { return store.data.members }
        return store.data.members.filter {
            $0.childName.contains(keyword) || $0.parentName.contains(keyword) || $0.phone.contains(keyword)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { m in
                    NavigationLink {
                        MemberDetailView(memberID: m.id)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(m.childName).font(.headline)
                            Text("\(m.parentName) \(m.phone)").font(.caption).foregroundStyle(.secondary)
                            ForEach(store.cards(of: m)) { c in
                                Text("\(c.name)：\(c.statusText)").font(.caption)
                                    .foregroundStyle(c.isValid ? Color.green : Color.red)
                            }
                        }
                    }
                }
                .onDelete { idx in
                    let ids = idx.map { filtered[$0].id }
                    store.data.members.removeAll { ids.contains($0.id) }
                    store.data.cards.removeAll { ids.contains($0.memberID) }
                }
            }
            .searchable(text: $keyword, prompt: "搜索姓名或手机号")
            .navigationTitle("会员（\(store.data.members.count)）")
            .toolbar {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
            .sheet(isPresented: $showAdd) { AddMemberView() }
        }
    }
}

struct AddMemberView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var child = ""
    @State private var parent = ""
    @State private var phone = ""
    @State private var birthday = ""
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("孩子姓名", text: $child)
                TextField("家长姓名", text: $parent)
                TextField("手机号", text: $phone).keyboardType(.phonePad)
                TextField("生日（如 2020-05-01）", text: $birthday)
                TextField("备注", text: $note)
            }
            .navigationTitle("登记会员")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.data.members.append(Member(childName: child, parentName: parent, phone: phone, birthday: birthday, note: note))
                        dismiss()
                    }.disabled(child.isEmpty || phone.isEmpty)
                }
            }
        }
    }
}

struct MemberDetailView: View {
    @EnvironmentObject var store: Store
    let memberID: UUID
    @State private var showCard = false
    @State private var topupCard: Card?

    var member: Member? { store.data.members.first { $0.id == memberID } }

    var body: some View {
        List {
            if let m = member {
                Section("会员资料") {
                    LabeledContent("孩子", value: m.childName)
                    LabeledContent("家长", value: m.parentName)
                    LabeledContent("手机号", value: m.phone)
                    if !m.birthday.isEmpty { LabeledContent("生日", value: m.birthday) }
                    if !m.note.isEmpty { LabeledContent("备注", value: m.note) }
                }
                Section("卡包") {
                    ForEach(store.cards(of: m)) { c in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(c.name).font(.headline)
                                Text("\(c.type) · \(c.statusText)").font(.caption)
                                    .foregroundStyle(c.isValid ? Color.green : Color.red)
                            }
                            Spacer()
                            Button("充值/续卡") { topupCard = c }.buttonStyle(.bordered)
                        }
                    }
                    Button("＋ 办新卡") { showCard = true }
                }
            } else {
                Text("会员不存在")
            }
        }
        .navigationTitle(member?.childName ?? "会员")
        .sheet(isPresented: $showCard) {
            if let m = member { NewCardView(member: m) }
        }
        .sheet(item: $topupCard) { c in TopupView(cardID: c.id) }
    }
}

struct NewCardView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let member: Member
    @State private var type = "次卡"
    @State private var name = "20次卡"
    @State private var times = "20"
    @State private var balance = "500"
    @State private var months = "1"
    @State private var price = "680"
    @State private var method = "微信"

    var body: some View {
        NavigationStack {
            Form {
                Picker("卡类型", selection: $type) {
                    ForEach(["次卡", "期限卡", "储值卡"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
                TextField("卡名称（如 20次卡/月卡）", text: $name)
                if type == "次卡" {
                    HStack { Text("次数"); Spacer(); TextField("20", text: $times).keyboardType(.numberPad).frame(width: 80).multilineTextAlignment(.trailing) }
                } else if type == "期限卡" {
                    HStack { Text("有效期（月）"); Spacer(); TextField("1", text: $months).keyboardType(.numberPad).frame(width: 80).multilineTextAlignment(.trailing) }
                } else {
                    HStack { Text("储值金额"); Spacer(); TextField("500", text: $balance).keyboardType(.decimalPad).frame(width: 80).multilineTextAlignment(.trailing) }
                }
                HStack { Text("收款金额"); Spacer(); TextField("680", text: $price).keyboardType(.decimalPad).frame(width: 80).multilineTextAlignment(.trailing) }
                Picker("收款方式", selection: $method) { ForEach(payMethods, id: \.self) { Text($0).tag($0) } }
            }
            .navigationTitle("给\(member.childName)办卡")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("办卡收款") {
                        var card = Card(memberID: member.id, type: type, name: name.isEmpty ? type : name, remaining: 0, balance: 0, expiry: nil)
                        if type == "次卡" { card.remaining = Int(times) ?? 0 }
                        if type == "储值卡" { card.balance = Double(balance) ?? 0 }
                        if type == "期限卡" {
                            card.expiry = Calendar.current.date(byAdding: .month, value: Int(months) ?? 1, to: Date())
                        }
                        store.data.cards.append(card)
                        let amt = Double(price) ?? 0
                        if amt > 0 { store.addTxn(kind: "办卡", amount: amt, method: method, note: "\(member.childName) 办\(card.name)") }
                        dismiss()
                    }
                }
            }
        }
    }
}

struct TopupView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let cardID: UUID
    @State private var addTimes = "10"
    @State private var addBalance = "200"
    @State private var addMonths = "1"
    @State private var price = "300"
    @State private var method = "微信"

    var card: Card? { store.data.cards.first { $0.id == cardID } }

    var body: some View {
        NavigationStack {
            Form {
                if let c = card {
                    LabeledContent("卡", value: "\(c.name)（\(c.statusText)）")
                    if c.type == "次卡" {
                        HStack { Text("增加次数"); Spacer(); TextField("10", text: $addTimes).keyboardType(.numberPad).frame(width: 80).multilineTextAlignment(.trailing) }
                    } else if c.type == "储值卡" {
                        HStack { Text("充值金额"); Spacer(); TextField("200", text: $addBalance).keyboardType(.decimalPad).frame(width: 80).multilineTextAlignment(.trailing) }
                    } else {
                        HStack { Text("延长（月）"); Spacer(); TextField("1", text: $addMonths).keyboardType(.numberPad).frame(width: 80).multilineTextAlignment(.trailing) }
                    }
                    HStack { Text("收款金额"); Spacer(); TextField("300", text: $price).keyboardType(.decimalPad).frame(width: 80).multilineTextAlignment(.trailing) }
                    Picker("收款方式", selection: $method) { ForEach(payMethods, id: \.self) { Text($0).tag($0) } }
                }
            }
            .navigationTitle("充值 / 续卡")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认收款") {
                        guard let idx = store.data.cards.firstIndex(where: { $0.id == cardID }) else { dismiss(); return }
                        var c = store.data.cards[idx]
                        if c.type == "次卡" { c.remaining += Int(addTimes) ?? 0 }
                        if c.type == "储值卡" { c.balance += Double(addBalance) ?? 0 }
                        if c.type == "期限卡" {
                            let base = max(c.expiry ?? Date(), Date())
                            c.expiry = Calendar.current.date(byAdding: .month, value: Int(addMonths) ?? 1, to: base)
                        }
                        c.active = true
                        store.data.cards[idx] = c
                        let amt = Double(price) ?? 0
                        if amt > 0 { store.addTxn(kind: "充值", amount: amt, method: method, note: "\(c.name) 充值续卡") }
                        dismiss()
                    }
                }
            }
        }
    }
}
