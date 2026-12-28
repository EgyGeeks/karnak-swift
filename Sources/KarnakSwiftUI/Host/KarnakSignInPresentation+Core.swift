import KarnakCore

extension KarnakSignInPresentation {
  /// The Kotlin client's presentation of the same name.
  var core: SignInPresentation {
    switch self {
    case .placeholder: .placeholder
    case .appFirst: .appfirst
    }
  }
}
