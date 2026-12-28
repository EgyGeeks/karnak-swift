import Foundation

/// The static setup of a ``KarnakSwiftClient`` (`docs/integration.md`, Setup): a plain value the
/// host fills in and passes to the client. Creating or changing it does no work.
///
/// ```swift
/// var configuration = KarnakConfiguration(clientKey: "pk_live_…", baseUrl: "https://karnak.example.com")
/// configuration.debug = isDebugBuild
/// configuration.headers["X-App-Build"] = build
/// let karnak = try KarnakSwiftClient(configuration)
/// ```
public struct KarnakConfiguration {
  /// The project environment's public key, sent as `X-Karnak-Client-Key`. Not a secret.
  public var clientKey: String
  /// Where the Karnak server is mounted: an absolute `http(s)` URL with any path prefix.
  public var baseUrl: String
  /// The host app's version, sent as `X-Karnak-App-Version`. `nil` reads `CFBundleShortVersionString`.
  public var appVersion: String?
  /// The host's build mode, not the SDK's: developer misuse, such as a reserved header or params
  /// that can't be sent, throws in debug and is logged in release. `false` by default, since a
  /// library can't see the host's build settings; pass your own `DEBUG` flag.
  public var debug: Bool
  /// Receives diagnostics: every recovery, and misuse in release. `nil` logs with `NSLog`.
  /// It must not throw.
  public var log: (@Sendable (String) -> Void)?
  /// A branch preview key (`docs/integration.md`, Try a branch). Empty, the default, shows what is live. A store
  /// build should not carry one. Change it while the app runs with ``KarnakSwiftClient/setBranch(_:data:)``.
  public var branchKey: String = ""
  /// Whose data a branch is tried with. ``KarnakPreviewData/dev`` by default.
  public var data: KarnakPreviewData = .dev
  /// The `Accept-Language` value. `nil` sends the user's preferred languages.
  public var acceptLanguage: String?
  /// Answers the `Accept-Language` value for every request, for an app with its own language setting, such as
  /// `{ settings.language.tag }`. It wins over ``acceptLanguage``, is called off the main thread, must return quickly
  /// and must not throw. Tell the client when the answer changes with ``KarnakSwiftClient/languageChanged()``.
  public var acceptLanguageProvider: (@Sendable () -> String)?
  /// Whether newer content replaces what an open screen shows as soon as it arrives.
  public var liveUpdates: Bool
  /// How long a cached screen drawn before the release sync answers can still be updated, in seconds: the first Karnak
  /// request of a cold start carries `X-Karnak-Sync`, a cached screen draws at once, and when the answer within this
  /// time says the screen changed, its new body replaces the cached draw until the person first interacts. A screen
  /// the answer marked stale also waits at most this long for its network answer before it draws from the cache. `1`
  /// by default; `0` turns both off. Not negative.
  public var syncWait: TimeInterval
  /// Static headers every request carries. `X-Karnak-*` names belong to the SDK.
  public var headers: [String: String]
  /// Headers computed for every request, for a token that changes. It is called off the main
  /// thread, must return quickly and must not throw: refresh a token beforehand.
  public var headerProvider: (@Sendable () -> [String: String])?
  /// The app's sign-in gate (`docs/integration.md`, Sign-in gate): called on the main actor with a
  /// ``KarnakSignInRequest`` when an action the author marked as needing sign-in runs signed out, or a signed-in
  /// request gets a final `401`. Show the app's sign-in, then call `resume()` (the action runs once) or `cancel()`.
  /// `nil`, the default, cancels every such action.
  public var onSignInRequired: (@MainActor @Sendable (KarnakSignInRequest) -> Void)?
  /// How a signed-out person meets a screen marked `auth: "required"` that an `open_screen` action opens
  /// (`docs/integration.md`, Sign-in gate). ``KarnakSignInPresentation/placeholder``, the default, opens it locked with
  /// the SDK's sign-in placeholder and asks ``onSignInRequired`` once. ``KarnakSignInPresentation/appFirst`` shows only
  /// the app's sign-in: it asks ``onSignInRequired`` before anything opens, opens the screen on `resume()` and nothing
  /// on `cancel()`. Links, tabs and the app's own calls that land on a locked screen show the placeholder either way.
  public var signInPresentation: KarnakSignInPresentation
  /// The app's one refresh of the person's credentials (`docs/integration.md`, Tokens and refresh): get new ones,
  /// store them where the header providers read them, and return whether you got them. Every credentialed HTTP
  /// connection and auth profile of `KarnakDataHttp` that sets no `refreshToken` of its own uses it, one run at a
  /// time across all of them, so a refresh token that rotates is never spent twice. Each request waits for it at most
  /// until its own deadline. Return `false` at once when there is nothing to refresh, such as a guest. A failed
  /// refresh never signs the person out: call `setSession` yourself. `nil`, the default, sets none.
  public var refreshToken: (@Sendable () async -> Bool)?
  /// The folder in the app bundle that holds the bundled resources snapshot `karnak resources pull`
  /// wrote (`manifest.json`, `strings/<locale>.json`, `theme.json`): the offline copy of the
  /// strings and colors that ``KarnakSwiftClient/resources`` reads on first launch and without a
  /// network. Add the folder to the app as a blue folder reference. `nil` ships none.
  public var bundledResources: String?
  /// The path in the app bundle of the route manifest `karnak.routes.json`, such as
  /// `"karnak.routes.json"` for a file in the bundle's root (add it to the app target). With a
  /// manifest, a `navigate` to a route it does not declare, or with params of the wrong type, is
  /// dropped and logged and never reaches `onNavigate`. `nil` ships none: routes stay opaque ids.
  public var routeManifest: String?
  /// The route manifest as JSON text, for an app that has it in memory instead of in the bundle.
  /// It wins over ``routeManifest``.
  public var routeManifestJson: String?
  /// The most bytes of screens and themes kept on disk. `nil` keeps the default, 50 MiB.
  public var diskSize: Int64?
  /// About the most bytes of screens kept in memory. `nil` keeps the default, 4 MiB.
  public var memorySize: Int64?
  /// The project screen drawn while another screen loads, such as `"loading"`, or `nil` for none. The
  /// client prefetches it at start and draws it from the cache, statically (its sources never load and
  /// its actions do nothing), after a screen's own ``screenStates(_:)`` entry and before the default.
  /// It is never drawn, or waited for, while it isn't cached.
  public var loadingScreen: String?
  /// The client-event pipeline (ADR 0022): on by default, every session. See ``KarnakClientEventsConfiguration``.
  public var clientEvents: KarnakClientEventsConfiguration
  /// Hears every new client event, off the main thread (``KarnakListener``). `nil` hears none.
  public var listener: (any KarnakListener)?
  /// Opt-in modules plugged in at the composition root, such as `KarnakDataHttp`'s
  /// `KarnakHttpConnections`. An app that adds none carries none of their Swift code.
  public var modules: [any KarnakClientModule]

  /// The data adapters registered with `dataAdapter(_:_:)`, in order.
  var dataAdapters: [(name: String, adapter: KarnakDataAdapter)] = []

  /// The custom action handlers registered with ``customAction(_:_:)``, in order.
  var customActions: [CustomActionRegistration] = []

  /// The per-screen custom action handlers registered with ``screenCustomActions(_:_:)``, in order.
  var screenCustomActions: [(String, [CustomActionRegistration])] = []

  /// The form handlers registered with ``formHandler(_:_:)`` and ``screenFormHandlers(_:_:)``, in order.
  var formHandlers: [FormHandlerRegistration] = []

  /// The analytics destinations registered with ``analytics(_:)``, in order, and the last consent check set.
  var analyticsDestinations: [(key: String, destination: any KarnakAnalyticsDestination)] = []
  var analyticsConsent: ((String) -> Bool)?

  /// The custom component renderers registered with ``components(_:)``, by type.
  var componentRenderers: [String: CustomRenderer] = [:]

  /// The loading and error views registered with ``screenStates(_:)``.
  var screenStatesFactories = ScreenStatesFactories()

  /// Creates a configuration with the required settings; every other one has its default.
  public init(clientKey: String, baseUrl: String) {
    self.clientKey = clientKey
    self.baseUrl = baseUrl
    debug = false
    liveUpdates = false
    syncWait = 1
    signInPresentation = .placeholder
    headers = [:]
    clientEvents = KarnakClientEventsConfiguration()
    modules = []
  }
}

/// How a locked screen an `open_screen` opens meets a signed-out person: see
/// ``KarnakConfiguration/signInPresentation``.
public enum KarnakSignInPresentation: Sendable {
  /// The screen opens locked, with the SDK's sign-in placeholder, and asks the app once.
  case placeholder
  /// Only the app's sign-in: asked before anything opens; the screen opens on `resume()`, nothing on `cancel()`.
  case appFirst
}
