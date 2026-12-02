import AppKit
import Network
import CryptoKit
import Security

enum GoogleService: String, Codable, CaseIterable {
    case tasks, calendar
    var scope: String { self == .tasks ? "https://www.googleapis.com/auth/tasks" : "https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.calendarlist.readonly" }
}
struct GoogleError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
struct DesktopClient: Codable {
    var client_id: String
    var client_secret: String
}
struct GoogleSession: Codable {
    var access: String
    var refresh: String
    var expiry: Date
    var subject: String
}

enum GoogleVault {
    static func write<T:Encodable>(_ value:T,key:String) throws {
        let data = try JSONEncoder().encode(value)
        let query = base(key)
        let status = SecItemUpdate(query as CFDictionary,[kSecValueData:data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query; add[kSecValueData] = data; add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(add as CFDictionary,nil) == errSecSuccess else { throw GoogleError(message:"Could not save the Google connection in Keychain.") }
        } else if status != errSecSuccess { throw GoogleError(message:"Could not update Keychain (\(status)).") }
    }
    static func read<T:Decodable>(_ type:T.Type,key:String) throws -> T? {
        var query = base(key); query[kSecReturnData] = true; query[kSecMatchLimit] = kSecMatchLimitOne
        var result:CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary,&result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw GoogleError(message:"Keychain is unavailable (\(status)).") }
        return try JSONDecoder().decode(type,from:data)
    }
    static func remove(_ key:String) throws {
        let status = SecItemDelete(base(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw GoogleError(message:"Could not disconnect (\(status)).") }
    }
    private static func base(_ key:String) -> [CFString:Any] {
        [kSecClass:kSecClassGenericPassword,kSecAttrService:"local.jey.PersianCalendar.Google",kSecAttrAccount:key]
    }
}

@MainActor final class GoogleLogin {
    private var listener:NWListener?
    private var wait:CheckedContinuation<String,Error>?
    private var timeout:Task<Void,Never>?
    private var redirect = ""
    private let state = UUID().uuidString
    private let verifier = (UUID().uuidString+UUID().uuidString).replacingOccurrences(of:"-",with:"")
    func authorize(_ service:GoogleService,client:DesktopClient) async throws -> GoogleSession {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:.any)
        let server = try NWListener(using:parameters); listener = server
        let code:String = try await withCheckedThrowingContinuation { completion in
            wait = completion
            server.stateUpdateHandler = { [weak self] status in
                Task { @MainActor in
                    guard let self else { return }
                    switch status {
                    case .ready:
                        guard let port = server.port else { self.finish(.failure(GoogleError(message:"Missing sign-in port."))); return }
                        self.redirect = "http://127.0.0.1:\(port.rawValue)/callback"
                        let digest = Data(SHA256.hash(data:Data(self.verifier.utf8))).base64EncodedString()
                            .replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
                        var url = URLComponents(string:"https://accounts.google.com/o/oauth2/v2/auth")!
                        url.queryItems = ["client_id":client.client_id,"response_type":"code","redirect_uri":self.redirect,
                                          "scope":"openid "+service.scope,"access_type":"offline","prompt":"consent",
                                          "state":self.state,"code_challenge":digest,"code_challenge_method":"S256"].map(URLQueryItem.init)
                        if !NSWorkspace.shared.open(url.url!) { self.finish(.failure(GoogleError(message:"Could not open the sign-in page."))) }
                    case .failed(let error): self.finish(.failure(error))
                    default:break
                    }
                }
            }
            server.newConnectionHandler = { [weak self] connection in
                connection.start(queue:.main)
                connection.receive(minimumIncompleteLength:1,maximumLength:16384) { [weak self] data,_,_,_ in
                    Task { @MainActor in
                        guard let self, let data,let line = String(data:data,encoding:.utf8)?.components(separatedBy:"\r\n").first else { connection.cancel(); return }
                        let fields = line.split(separator:" ")
                        guard fields.count == 3, fields[0] == "GET",let url = URLComponents(string:String(fields[1])),url.path == "/callback",
                              url.queryItems?.first(where:{$0.name == "state"})?.value == self.state else { connection.cancel(); return }
                        let code = url.queryItems?.first(where:{$0.name == "code"})?.value
                        let response = "HTTP/1.1 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nConnection: close\r\n\r\nReturn to DalCalendar to finish."
                        connection.send(content:Data(response.utf8),completion:.contentProcessed { _ in connection.cancel() })
                        if let code { self.finish(.success(code)) } else { self.finish(.failure(GoogleError(message:"Google sign-in was cancelled."))) }
                    }
                }
            }
            timeout = Task { try? await Task.sleep(for:.seconds(180)); if !Task.isCancelled { self.finish(.failure(GoogleError(message:"Google sign-in timed out."))) } }
            server.start(queue:.main)
        }
        let token = try await Self.exchange(["client_id":client.client_id,"client_secret":client.client_secret,"code":code,
                                             "code_verifier":verifier,"grant_type":"authorization_code","redirect_uri":redirect])
        guard let refresh = token.refresh_token else { throw GoogleError(message:"Google did not return offline access.") }
        var req = URLRequest(url:URL(string:"https://openidconnect.googleapis.com/v1/userinfo")!)
        req.setValue("Bearer "+token.access_token,forHTTPHeaderField:"Authorization")
        let (data,res) = try await URLSession.shared.data(for:req)
        guard (res as? HTTPURLResponse)?.statusCode == 200,let sub = (try JSONSerialization.jsonObject(with:data) as? [String:Any])?["sub"] as? String else { throw GoogleError(message:"Google account could not be identified.") }
        return .init(access:token.access_token,refresh:refresh,expiry:Date().addingTimeInterval(token.expires_in),subject:sub)
    }
    private func finish(_ result:Result<String,Error>) {
        listener?.cancel(); listener = nil; timeout?.cancel(); timeout = nil
        let cont = wait; wait = nil; cont?.resume(with:result)
    }
    struct Token:Decodable { var access_token:String; var refresh_token:String?; var expires_in:Double }
    static func exchange(_ values:[String:String]) async throws -> Token {
        var req = URLRequest(url:URL(string:"https://oauth2.googleapis.com/token")!); req.httpMethod = "POST"
        var fields = URLComponents(); fields.queryItems = values.map(URLQueryItem.init)
        req.httpBody = Data((fields.percentEncodedQuery ?? "").replacingOccurrences(of:"+",with:"%2B").utf8)
        req.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
        let (data,res) = try await URLSession.shared.data(for:req)
        guard (res as? HTTPURLResponse)?.statusCode == 200 else { throw GoogleError(message:"Google authorization failed. Check the desktop client or reconnect.") }
        return try JSONDecoder().decode(Token.self,from:data)
    }
}
