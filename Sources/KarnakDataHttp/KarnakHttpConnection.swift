import Foundation
import KarnakCore
import KarnakSwiftUI

/// A request as an interceptor sees it: the connection's `GET` or a post's write, with the headers it is about to
/// send; its body is not shown. The interceptor cannot move it, or change its method or body.
public struct KarnakHttpRequest: Sendable {
  public var url: String
  public var method: String
  public var headers: [String: String]

  public init(url: String, method: String = "GET", headers: [String: String] = [:]) {
    self.url = url
    self.method = method
    self.headers = headers
  }
}

/// One write the app lets `post` actions make on a connection (ADR 0035, D3): a method (`POST`, `PUT`, `PATCH` or
/// `DELETE`) and the full path prefix, base path included. The path matches by whole segments, as
/// ``KarnakHttpConnection/allowedPrefixes`` do: `/v1/cart` matches `/v1/cart` and `/v1/cart/items/x`, never
/// `/v1/cartography`. A trailing slash is ignored.
public struct KarnakHttpWrite: Sendable {
  public var method: String
  public var pathPrefix: String

  public init(method: String, pathPrefix: String) {
    self.method = method
    self.pathPrefix = pathPrefix
  }
}

/// An API the app lets HTTP sources call (ADR 0018, D12): the only place a request's host comes
/// from, and the boundary it must stay inside. Source documents only name a connection; its URL,
/// credentials and kill switch stay in app code.
///
/// ```swift
/// var shop = KarnakHttpConnection(
///   name: "shop_api", baseUrl: "https://api.shop.example/v2", allowedPrefixes: ["/v2/products"])
/// shop.headerProvider = { ["Authorization": "Bearer \(tokens.current)"] }
/// ```
public struct KarnakHttpConnection: Sendable {
  /// What source documents refer to: letters, digits, `_` and `-`, up to 64.
  public var name: String
  /// `https://host[:port][/base/path]`. The host comes only from here; `http` is for
  /// ``isInternal`` connections only.
  public var baseUrl: String
  /// Where the connection goes while a branch is tried, by the data asked for. ``baseUrl`` is never used then:
  /// with no address for the data, the connection's sources are skipped and its posts refused. Default: none.
  public var dataBaseUrls: [KarnakPreviewData: String] = [:]
  /// The full paths, base path included, a request may start with, on a segment boundary. With
  /// none, nothing is allowed.
  public var allowedPrefixes: [String]
  /// The header names a source may send on this connection, such as `X-Store-Id`: a source names a
  /// header and the screen param that fills it, and any name not listed here is dropped and logged.
  /// `Authorization`, `Cookie`, `Host`, the headers that frame a request and the SDK's own cannot be
  /// listed (the connection is then invalid); credentials come from ``headerProvider``, which wins
  /// over a source header of the same name. Default: none.
  public var allowedHeaders: [String] = []
  /// The writes `post` actions may make on this connection (ADR 0035, D3), such as
  /// `KarnakHttpWrite(method: "POST", pathPrefix: "/v1/cart")`. Sources stay `GET`: a dashboard author cannot turn a
  /// connection into a write path, only the app can. A post whose method and bound path match no entry fails on the
  /// device as `method_not_allowed`, before ``headerProvider`` runs. At most 32. Default: none.
  public var allowedWrites: [KarnakHttpWrite] = []
  /// Whether the API is on a private network, so private addresses and `http` are allowed.
  public var isInternal = false
  /// Marks an app-wide key rather than the user's token: a secret connection is never executed on
  /// the device and its sources are skipped.
  public var isSecret = false
  /// Whether the connection's answers are no one's: a catalogue, a price list, the same for every person. A public
  /// connection's stored answers are kept apart from the person's, and a sign-out, an account switch or a change of
  /// the user id never clears them. Default `false`: every connection is treated as personal, since an endpoint that
  /// reads a cookie or personalises its answer looks public to the SDK. A public connection that sends credentials
  /// (``headerProvider``, ``refreshToken``) is logged once in debug.
  public var isPublic = false
  /// Whether sources may run now, read for every request: switch the connection off from your own
  /// remote config. Default: always on.
  public var isEnabled: @Sendable () -> Bool = { true }
  /// The request headers, such as the user's token, computed for every request off the main thread
  /// and only after the destination was validated. It must return quickly. `X-Karnak-*`,
  /// `Accept-Language` and the framing headers are the SDK's and are ignored.
  public var headerProvider: (@Sendable () -> [String: String])?
  /// Signs or logs requests, run in order after ``headerProvider``. The destination is checked again
  /// on what an interceptor returns, so it cannot move a request to another host or path, or
  /// change its method.
  public var interceptors: [@Sendable (KarnakHttpRequest) -> KarnakHttpRequest] = []
  /// What a `401` does: refresh the person's credentials and return whether you got new ones. It runs once at a time
  /// for this connection (requests that get a `401` together share one run); with `true` the request is sent once
  /// more and ``headerProvider`` runs again. A second `401`, `false`, or no answer before the request's deadline fails
  /// the source; the refresh goes on for the requests still waiting. A final `401` while the person is signed in calls
  /// the client's `onSignInRequired` (at most once per session change); signed out, it calls nothing. A post's write
  /// is retried the same way, with the same `Idempotency-Key`. `nil`, the default, uses the client's
  /// ``KarnakConfiguration/refreshToken`` when ``headerProvider`` is set.
  public var refreshToken: (@Sendable () async -> Bool)?
  /// The most requests in flight at once, between 1 and 32. `nil` keeps the default, 4.
  public var maxInFlight: Int?
  /// The deadline of one request in milliseconds. `nil` keeps the default, 4000.
  public var timeoutMillis: Int64?
  /// How long past its freshness a stored response may answer when the API cannot (offline, a
  /// timeout or a `5xx`), in milliseconds, at most 30 days. `nil` keeps `0`: never serve a stale
  /// response.
  public var offlineStaleMillis: Int64?

  public init(name: String, baseUrl: String, allowedPrefixes: [String] = []) {
    self.name = name
    self.baseUrl = baseUrl
    self.allowedPrefixes = allowedPrefixes
  }
}
