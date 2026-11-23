import AuthenticationServices
import Combine
import CryptoKit
import Foundation
import Security
import UIKit

struct GmailAccount: Identifiable, Codable, Equatable {
    var email: String
    var needsReauthentication: Bool

    var id: String { email }
}

@MainActor
final class GmailAuthManager: NSObject, ObservableObject {
    static let shared = GmailAuthManager()

    @Published private(set) var accounts: [GmailAccount] = []
    @Published private(set) var isAuthenticating = false
    @Published var errorMessage: String?

    private let accountsDefaultsKey = "jarvis.gmail.accounts"
    private let clientID = "797823454065-k3uuar66uarf0ful4v694aelou1013ev.apps.googleusercontent.com"
    private let redirectScheme = "com.googleusercontent.apps.797823454065-k3uuar66uarf0ful4v694aelou1013ev"
    private let redirectURI = "com.googleusercontent.apps.797823454065-k3uuar66uarf0ful4v694aelou1013ev:/oauth2redirect"
    private let gmailReadOnlyScope = "https://www.googleapis.com/auth/gmail.readonly"

    private var authenticationSession: ASWebAuthenticationSession?
    private var accessTokens: [String: CachedAccessToken] = [:]

    private override init() {
        super.init()
        loadAccounts()
    }

    func addAccount() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        errorMessage = nil
        defer {
            isAuthenticating = false
            authenticationSession = nil
        }

        do {
            let verifier = try Self.makeRandomURLSafeString()
            let state = try Self.makeRandomURLSafeString()
            let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
            let authorizationURL = try makeAuthorizationURL(state: state, challenge: challenge)
            let callbackURL = try await startWebAuthentication(at: authorizationURL)

            guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                  components.scheme == redirectScheme,
                  components.path == "/oauth2redirect",
                  let returnedState = components.queryItems?.first(where: { $0.name == "state" })?.value,
                  returnedState == state else {
                throw GmailAuthError.invalidCallback
            }

            if let oauthError = components.queryItems?.first(where: { $0.name == "error" })?.value {
                throw GmailAuthError.authorizationRejected(oauthError)
            }

            guard let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
                throw GmailAuthError.invalidCallback
            }

            let tokens = try await exchangeAuthorizationCode(code, verifier: verifier)
            let userInfo = try await fetchUserInfo(accessToken: tokens.accessToken)
            guard userInfo.emailVerified else {
                throw GmailAuthError.unverifiedEmail
            }

            let email = userInfo.email.lowercased()
            let refreshToken = tokens.refreshToken ?? KeychainTokenStore.refreshToken(for: email)
            guard let refreshToken else {
                throw GmailAuthError.missingRefreshToken
            }

            guard KeychainTokenStore.save(refreshToken: refreshToken, for: email) else {
                throw GmailAuthError.keychainFailure
            }

            accessTokens[email] = CachedAccessToken(
                value: tokens.accessToken,
                expiresAt: Date.now.addingTimeInterval(TimeInterval(tokens.expiresIn))
            )
            upsertAccount(GmailAccount(email: email, needsReauthentication: false))
        } catch {
            if (error as? ASWebAuthenticationSessionError.Code) != .canceledLogin {
                errorMessage = error.localizedDescription
            }
        }
    }

    func removeAccount(_ account: GmailAccount) {
        KeychainTokenStore.remove(for: account.email)
        accessTokens[account.email] = nil
        accounts.removeAll { $0.email == account.email }
        persistAccounts()
    }

    func accessToken(for email: String) async throws -> String {
        let accountEmail = email.lowercased()
        if let cached = accessTokens[accountEmail], cached.expiresAt.timeIntervalSinceNow > 60 {
            return cached.value
        }

        guard let refreshToken = KeychainTokenStore.refreshToken(for: accountEmail) else {
            markNeedsReauthentication(accountEmail)
            throw GmailAuthError.missingRefreshToken
        }

        do {
            let refreshed = try await refreshAccessToken(using: refreshToken)
            accessTokens[accountEmail] = CachedAccessToken(
                value: refreshed.accessToken,
                expiresAt: Date.now.addingTimeInterval(TimeInterval(refreshed.expiresIn))
            )
            markSignedIn(accountEmail)
            return refreshed.accessToken
        } catch {
            markNeedsReauthentication(accountEmail)
            throw GmailAuthError.refreshFailed
        }
    }

    func accountSnapshot() -> [GmailAccount] {
        accounts
    }

    func accessTokensForAccounts(_ requestedEmails: Set<String>? = nil) async -> [(email: String, token: String)] {
        let selectedAccounts = accounts.filter { account in
            guard let requestedEmails else { return true }
            return requestedEmails.contains(account.email.lowercased())
        }

        var results: [(email: String, token: String)] = []
        for account in selectedAccounts where !account.needsReauthentication {
            if let token = try? await accessToken(for: account.email) {
                results.append((account.email, token))
            }
        }
        return results
    }

    func requireSignInAgain(for email: String) {
        markNeedsReauthentication(email.lowercased())
    }

    private func makeAuthorizationURL(state: String, challenge: String) throws -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email \(gmailReadOnlyScope)"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent select_account")
        ]
        guard let url = components?.url else { throw GmailAuthError.invalidAuthorizationURL }
        return url
    }

    private func startWebAuthentication(at url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: redirectScheme
            ) { callbackURL, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else {
                    continuation.resume(throwing: GmailAuthError.invalidCallback)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            authenticationSession = session

            if !session.start() {
                authenticationSession = nil
                continuation.resume(throwing: GmailAuthError.couldNotStartAuthentication)
            }
        }
    }

    private func exchangeAuthorizationCode(_ code: String, verifier: String) async throws -> OAuthTokenResponse {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formEncoded([
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI
        ])

        return try await performTokenRequest(request)
    }

    private func refreshAccessToken(using refreshToken: String) async throws -> OAuthTokenResponse {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formEncoded([
            "client_id": clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ])

        return try await performTokenRequest(request)
    }

    private func performTokenRequest(_ request: URLRequest) async throws -> OAuthTokenResponse {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw GmailAuthError.tokenRequestFailed
        }
        return try JSONDecoder().decode(OAuthTokenResponse.self, from: data)
    }

    private func fetchUserInfo(accessToken: String) async throws -> GoogleUserInfo {
        var request = URLRequest(url: URL(string: "https://openidconnect.googleapis.com/v1/userinfo")!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw GmailAuthError.userInfoRequestFailed
        }

        let userInfo = try JSONDecoder().decode(GoogleUserInfo.self, from: data)
        guard !userInfo.email.isEmpty else { throw GmailAuthError.userInfoRequestFailed }
        return userInfo
    }

    private func upsertAccount(_ account: GmailAccount) {
        if let index = accounts.firstIndex(where: { $0.email == account.email }) {
            accounts[index] = account
        } else {
            accounts.append(account)
        }
        accounts.sort { $0.email.localizedCaseInsensitiveCompare($1.email) == .orderedAscending }
        persistAccounts()
    }

    private func markNeedsReauthentication(_ email: String) {
        guard let index = accounts.firstIndex(where: { $0.email == email }) else { return }
        accounts[index].needsReauthentication = true
        persistAccounts()
    }

    private func markSignedIn(_ email: String) {
        guard let index = accounts.firstIndex(where: { $0.email == email }) else { return }
        accounts[index].needsReauthentication = false
        persistAccounts()
    }

    private func loadAccounts() {
        guard let data = UserDefaults.standard.data(forKey: accountsDefaultsKey),
              let savedAccounts = try? JSONDecoder().decode([GmailAccount].self, from: data) else {
            return
        }
        accounts = savedAccounts
    }

    private func persistAccounts() {
        guard let data = try? JSONEncoder().encode(accounts) else { return }
        UserDefaults.standard.set(data, forKey: accountsDefaultsKey)
    }

    private static func makeRandomURLSafeString() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = bytes.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, buffer.count, baseAddress)
        }
        guard status == errSecSuccess else { throw GmailAuthError.randomGenerationFailed }
        return base64URL(Data(bytes))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formEncoded(_ values: [String: String]) -> Data? {
        var components = URLComponents()
        components.queryItems = values.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.percentEncodedQuery?.data(using: .utf8)
    }
}

extension GmailAuthManager: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? UIWindow()
    }
}

private struct CachedAccessToken {
    let value: String
    let expiresAt: Date
}

private struct OAuthTokenResponse: Decodable {
    let accessToken: String
    let expiresIn: Int
    let refreshToken: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
    }
}

private struct GoogleUserInfo: Decodable {
    let email: String
    let emailVerified: Bool

    enum CodingKeys: String, CodingKey {
        case email
        case emailVerified = "email_verified"
    }
}

private enum GmailAuthError: LocalizedError {
    case invalidAuthorizationURL
    case invalidCallback
    case authorizationRejected(String)
    case unverifiedEmail
    case missingRefreshToken
    case keychainFailure
    case randomGenerationFailed
    case couldNotStartAuthentication
    case tokenRequestFailed
    case userInfoRequestFailed
    case refreshFailed

    var errorDescription: String? {
        switch self {
        case .invalidAuthorizationURL: "Could not start Google sign-in."
        case .invalidCallback: "Google returned an invalid sign-in response."
        case .authorizationRejected: "Google did not authorize Jarvis. Check the consent screen and test-user settings."
        case .unverifiedEmail: "Google did not confirm this email address."
        case .missingRefreshToken: "Google did not provide offline access. Try adding the account again."
        case .keychainFailure: "Jarvis could not securely save the Google refresh token."
        case .randomGenerationFailed: "Jarvis could not start secure sign-in. Please try again."
        case .couldNotStartAuthentication: "Google sign-in could not be opened."
        case .tokenRequestFailed: "Google could not exchange the sign-in code."
        case .userInfoRequestFailed: "Jarvis could not read the Google account address."
        case .refreshFailed: "Sign in again to reconnect this Gmail account."
        }
    }
}

private enum KeychainTokenStore {
    private static let service = "Jarvis.Gmail.RefreshToken"

    static func save(refreshToken: String, for email: String) -> Bool {
        let query = baseQuery(for: email)
        let tokenData = Data(refreshToken.utf8)
        let update = SecItemUpdate(query as CFDictionary, [kSecValueData: tokenData] as CFDictionary)
        if update == errSecSuccess { return true }
        guard update == errSecItemNotFound else { return false }

        var addQuery = query
        addQuery[kSecValueData] = tokenData
        addQuery[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    static func refreshToken(for email: String) -> String? {
        var query = baseQuery(for: email)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func remove(for email: String) {
        let query = baseQuery(for: email)
        SecItemDelete(query as CFDictionary)
    }

    private static func baseQuery(for email: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: email
        ]
    }
}
