import XCTest
@testable import Erteqaa

final class StubProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            guard let handler = Self.handler else { throw URLError(.badServerResponse) }
            let (status, payload) = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(payload.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

final class APITests: XCTestCase {
    private var session: URLSession!
    override func setUp() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        session = URLSession(configuration: config)
    }
    override func tearDown() { session.invalidateAndCancel(); StubProtocol.handler = nil }
    func testAuthenticatedRequestUsesNativeHeaders() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Platform"), "ios-native")
            XCTAssertEqual(request.url?.host, "alerteqaa.org")
            return (200, #"{"items":[]}"#)
        }
        _ = try await API(token: "test-token", session: session).request("/api/mobile/workspace?module=tasks")
    }
    func testLoginRequestHasNoAuthorizationHeader() async throws {
        StubProtocol.handler = { request in
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertEqual(request.httpMethod, "POST")
            return (200, #"{"token":"fixture-token","user":{"id":"a"}}"#)
        }
        let result = try await API(session: session).request("/api/mobile/auth/login", body: ["email": .string("a@example.invalid"), "password": .string("fixture")])
        XCTAssertEqual(result["token"].text, "fixture-token")
    }
    func testBearerCannotBeSentToAnExternalOrigin() async {
        do {
            _ = try await API(token: "secret", session: session).request("https://example.invalid/api/mobile/me")
            XCTFail("External URLs must be rejected")
        } catch { XCTAssertTrue(error is APIError) }
    }
    func testNonIdempotentMutationIsNotAutomaticallyRetried() async {
        var count = 0
        StubProtocol.handler = { _ in count += 1; return (503, #"{"error":"unavailable"}"#) }
        do {
            _ = try await API(token: "test", session: session).request("/api/mobile/workspace", body: ["action": .string("tasbih"), "delta": .number(10)])
            XCTFail("Expected server error")
        } catch { XCTAssertEqual(count, 1) }
    }
}
