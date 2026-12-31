import SwiftUI
import Security

enum Vault {
    private static let query: Object = [
        kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"io.github.zoilzo.qingyin.session",
        kSecAttrAccount as String:"current"
    ]
    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        var data: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&data) == errSecSuccess, let value = data as? Data else { return nil }
        return String(data:value,encoding:.utf8)
    }
    static func store(_ value: String) -> Bool {
        let fields: Object = [kSecValueData as String:Data(value.utf8), kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let code = SecItemUpdate(query as CFDictionary,fields as CFDictionary)
        if code == errSecItemNotFound {
            return SecItemAdd(query.merging(fields){_,v in v} as CFDictionary,nil) == errSecSuccess
        }
        return code == errSecSuccess
    }
    static func clear() { SecItemDelete(query as CFDictionary) }
}

struct ServiceError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor final class Account: ObservableObject {
    @Published var user = Object()
    @Published var status = ""
    @Published var busy = false
    @Published var challenge = ""
    @Published var signedIn = Vault.read() != nil
    @Published var snapshot = Object()
    private var session = Vault.read()
    private let base = "https://qingyin-account-api.pages.dev/api/v1/"
    var device: Object {
        let d = UserDefaults.standard
        let id = d.string(forKey:"auth.device") ?? UUID().uuidString.lowercased()
        d.set(id,forKey:"auth.device")
        return ["deviceId":id,"deviceName":"iPhone","platform":"ios"]
    }
    func reset() {
        Vault.clear(); session = nil; user = [:]; snapshot = [:]; signedIn = false; challenge = ""
    }
    func request(_ path: String,_ method: String = "GET",_ body: Object? = nil) async throws -> Object {
        guard let url = URL(string:base + path), url.host == "qingyin-account-api.pages.dev" else { throw URLError(.badURL) }
        var req = URLRequest(url:url)
        req.httpMethod = method
        if let session = session { req.setValue("Bearer "+session,forHTTPHeaderField:"Authorization") }
        if let body = body {
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject:body)
        }
        let (data,code) = try await Transport.shared.send(req,limit:10_000_000)
        if code == 204 { return [:] }
        let result = (try? JSONSerialization.jsonObject(with:data) as? Object) ?? [:]
        if code == 401 && signedIn && path == "me" && method == "GET" { reset() }
        guard (200..<300).contains(code),result["ok"] as? Bool == true else {
            let why = result.obj("error").str("message")
            throw ServiceError(message:why.isEmpty ? "服务暂不可用（\(code)）" : why)
        }
        if let rows = result["data"] as? [Object] { return ["items":rows] }
        return result.obj("data")
    }
    func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true; status = ""
        Task {
            defer { busy = false }
            do { try await operation(); if status.isEmpty { status = "操作成功" } }
            catch let error as ServiceError { status = error.message }
            catch { status = "连接失败，请检查网络后重试。写入请求请先刷新确认结果。" }
        }
    }
    func authenticate(_ path: String,_ body: Object) async throws {
        let result = try await request("auth/"+path,"POST",body)
        challenge = result.str("challengeId")
        if !challenge.isEmpty { status = "新设备验证，请查看邮箱。"; return }
        let value = result.str("token")
        guard !value.isEmpty, !result.obj("user").isEmpty else { throw ServiceError(message:"登录响应不完整") }
        session = value; user = result.obj("user"); signedIn = true
        snapshot = [:]
        if !Vault.store(value) { Vault.clear(); status = "钥匙串不可用，仅本次使用有效。" }
    }
}

struct AccountPanel: View {
    @ObservedObject var player: Player
    @StateObject private var api = Account()
    @Environment(\.presentationMode) private var presentation
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var nickname = ""
    @State private var invite = ""
    @State private var nextPassword = ""
    @State private var mode = 0
    @State private var avatar = 0
    @State private var agreed = false
    @State private var deleting = false
    @State private var notices = [Object]()
    @State private var feedback = [Object]()
    @State private var content = ""
    @State private var category = "suggestion"
    var body: some View {
        NavigationView {
            VStack {
                Status(api:api)
                Form {
                    if api.signedIn {
                        profile
                        Section {
                            NavigationLink("云收藏与歌单",destination:CloudPanel(player:player,api:api))
                            NavigationLink("分享社区",destination:Community(player:player,api:api))
                        }
                        support
                        security
                    } else { login }
                    announcements
                    Section(header:Text("隐私与使用说明")) {
                        Text("仅导入有权使用的音乐。离线播放无需账号。轻音账号独立于 Apple 账户。登录会发送邮箱、随机设备标识及设备类型到轻音账号中心。会话保存在本机钥匙串。云端只接收你选择同步的平台曲目信息。社区发布内容公开，请勿填写个人隐私。")
                    }
                }.disabled(api.busy)
            }.navigationTitle("账号中心").navigationBarItems(trailing:Button("完成"){presentation.wrappedValue.dismiss()})
            .onAppear { if api.signedIn && api.user.isEmpty { refresh() } }
        }.navigationViewStyle(StackNavigationViewStyle())
    }
    private func refresh() {
        api.run { api.user = try await api.request("me"); nickname = api.user.str("nickname") }
    }
    private var login: some View {
        Section(header:Text("轻音账号 · 请勿输入 Apple 账户密码")) {
            Picker("操作",selection:$mode) {
                Text("登录").tag(0); Text("注册").tag(1); Text("找回密码").tag(2)
            }.pickerStyle(SegmentedPickerStyle()).onChange(of:mode) { _ in api.challenge = ""; code = ""; password = "" }
            if api.challenge.isEmpty {
                TextField("邮箱",text:$email).keyboardType(.emailAddress).autocapitalization(.none).disableAutocorrection(true)
                SecureField(mode == 2 ? "新密码" : "轻音密码",text:$password)
                if mode == 1 {
                    TextField("昵称（可选）",text:$nickname)
                    TextField("邀请码（如需要）",text:$invite)
                    Toggle("我已阅读并同意下方使用与隐私说明",isOn:$agreed)
                }
                if mode != 0 {
                    Button("发送邮箱验证码") {
                        api.run { _ = try await api.request("auth/send-code","POST",["email":email,"purpose":mode == 1 ? "register":"reset_password"]) }
                    }.disabled(mode == 1 && !agreed)
                    SecureField("邮箱验证码",text:$code).keyboardType(.numberPad)
                }
                Button(["登录","创建账号","重置密码"][mode]) {
                    api.run {
                        if mode == 2 {
                            _ = try await api.request("auth/password/reset","POST",["email":email,"code":code,"newPassword":password])
                            mode = 0
                        } else {
                            var body = api.device
                            body["email"] = email.trimmingCharacters(in:.whitespaces)
                            body["password"] = password
                            if mode == 1 {
                                body["code"] = code
                                if !nickname.isEmpty { body["nickname"] = nickname }
                                if !invite.isEmpty { body["inviteCode"] = invite }
                            }
                            try await api.authenticate(mode == 1 ? "register":"login",body)
                            nickname = api.user.str("nickname")
                        }
                        password = ""; code = ""
                    }
                }.disabled(email.isEmpty || password.isEmpty || (mode == 1 && !agreed))
            } else {
                SecureField("新设备邮箱验证码",text:$code).keyboardType(.numberPad)
                Button("验证并登录") {
                    api.run {
                        try await api.authenticate("login/verify",["challengeId":api.challenge,"code":code])
                        nickname = api.user.str("nickname"); code = ""
                    }
                }
                Button("返回登录") { api.challenge = ""; code = "" }
            }
        }
    }
    private var profile: some View {
        Section(header:Text(api.user.str("email"))) {
            Label(api.user.str("nickname"),systemImage:"person.circle.fill")
            TextField("昵称",text:$nickname)
            Picker("头像",selection:$avatar) {
                Text("保持不变").tag(0)
                ForEach(1...8,id:\.self) { i in Text("预设 \(i)").tag(i) }
            }
            Button("保存资料") {
                api.run {
                    var patch: Object = ["nickname":nickname]
                    if avatar > 0 { patch["avatar"] = ["kind":"preset","value":"preset:0\(avatar)"] }
                    api.user = try await api.request("me","PATCH",patch)
                }
            }.disabled(nickname.isEmpty)
            Button("刷新资料",action:refresh)
        }
    }
    private var security: some View {
        Section(header:Text("账号安全")) {
            DisclosureGroup("修改密码或注销账号") {
                SecureField("当前密码",text:$password)
                SecureField("新密码（仅改密）",text:$nextPassword)
                Button("发送改密验证码") { api.run { _ = try await api.request("me/password/code","POST") } }
                SecureField("邮箱验证码",text:$code)
                Button("修改密码") {
                    api.run {
                        _ = try await api.request("me/password","POST",["oldPassword":password,"newPassword":nextPassword,"code":code])
                        password = ""; nextPassword = ""; code = ""; api.reset()
                    }
                }
                Button("发送注销专用验证码") { api.run { _ = try await api.request("me/delete/code","POST") } }
                Button("永久注销账号") { deleting = true }.foregroundColor(.red).disabled(code.isEmpty || password.isEmpty)
                    .alert(isPresented:$deleting) {
                        Alert(title:Text("永久注销轻音账号？"),message:Text("云端账号和数据将删除，无法撤销。本地音乐保留。"),
                              primaryButton:.destructive(Text("确认永久注销")) {
                                api.run {
                                    _ = try await api.request("me/delete","POST",["password":password,"code":code])
                                    password = ""; code = ""; api.reset()
                                }
                              },secondaryButton:.cancel())
                    }
            }
            Button("退出登录") {
                api.run {
                    do { _ = try await api.request("auth/logout","POST") }
                    catch { api.status = "已退出本机，未确认服务端会话失效。" }
                    api.reset(); password = ""; code = ""; nextPassword = ""; nickname = ""; email = ""
                    notices = []; feedback = []; content = ""; avatar = 0
                }
            }
        }
    }
    private var support: some View {
        Section(header:Text("反馈与回复")) {
            Picker("类型",selection:$category) {
                Text("建议").tag("suggestion"); Text("故障").tag("bug"); Text("其他").tag("other")
            }
            TextField("请勿填写密码、验证码等敏感信息",text:$content)
            Button("提交反馈") {
                api.run { _ = try await api.request("feedback","POST",["type":category,"content":content,"appVersion":"2.47.4","device":"iPhone"]); content = "" }
            }.disabled(content.isEmpty)
            Button("查看我的反馈") { api.run { feedback = try await api.request("feedback/me").rows("items") } }
            ForEach(feedback.indices,id:\.self) { i in
                Text(feedback[i].str("content") + "\n" + feedback[i].str("adminReply"))
            }
        }
    }
    private var announcements: some View {
        Section(header:Text("公告")) {
            Button("加载公告") { api.run { notices = try await api.request("announcements").rows("items") } }
            ForEach(notices.indices,id:\.self) { i in
                DisclosureGroup(notices[i].str("title")) {
                    Text(notices[i].str("body"))
                    if api.signedIn && notices[i]["read"] as? Bool != true {
                        Button("标记已读") {
                            api.run { _ = try await api.request("announcements/"+notices[i].str("id")+"/read","POST"); notices[i]["read"] = true }
                        }
                    }
                }
            }
        }
    }
}
struct Status: View {
    @ObservedObject var api: Account
    var body: some View {
        if api.busy { ProgressView() }
        else if !api.status.isEmpty { Text(api.status).font(.footnote).foregroundColor(.secondary).padding(.horizontal) }
    }
}
