import KarnakCore

extension Dictionary where Key == String, Value == Any {
  /// The JSON host values of a map Kotlin hands over, with Swift's own `Bool` at every depth instead of Kotlin's box,
  /// which `JSONSerialization` writes as `1`. Every map on its way to the app is made with this. A number stays the
  /// `NSNumber` it is, which casts to an `Int` and to a `Double`.
  init(kotlin map: [String: Any]) {
    self = map.mapValues(swiftValue)
  }
}

private func swiftValue(_ value: Any) -> Any {
  switch value {
  case let flag as KotlinBoolean: flag.boolValue
  case let map as [String: Any]: [String: Any](kotlin: map)
  case let list as [Any]: list.map(swiftValue)
  default: value
  }
}
