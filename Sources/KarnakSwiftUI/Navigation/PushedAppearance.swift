import KarnakCore

/// The color mode and the direction of one pushed detail pane. Its levels inherit them from the stack, which keeps them
/// up to date, but not what the app forces on the screen that opened the pane. That screen knows what is forced on it,
/// but hears no change of the stack's environment while it is covered, unless it is the stack's root. So the pane
/// follows the stack, except while the screen's value is seen to be its own.
struct PushedAppearance {
  private var mode = OpenerValue<ColorMode>()
  private var direction = OpenerValue<KarnakLayoutDirection>()

  /// `opener` with the pane's color mode and direction, its own or those of `stack`; its size classes stay.
  mutating func environment(
    opener: ScreenEnvironment, stack: ScreenEnvironment
  ) -> ScreenEnvironment {
    opener.withChanges(
      colorMode: mode.resolve(opener: opener.colorMode, stack: stack.colorMode),
      layoutDirection: direction.resolve(
        opener: opener.layoutDirection, stack: stack.layoutDirection),
      sizeClass: opener.sizeClass, reachableSizeClasses: opener.reachableSizeClasses)
  }
}

/// One value of the screen that opened a pane, against the stack's. The two are compared when the pane is pushed and
/// when the screen's value changes, never because the stack's did: the value of a covered screen may be an old one then.
private struct OpenerValue<Value: Equatable> {
  private var heard: Value?
  /// Whether the screen's value differed from the stack's when the two were last compared; it is the pane's then.
  private var wins = false

  mutating func resolve(opener: Value, stack: Value) -> Value {
    if opener != heard {
      heard = opener
      wins = opener != stack
    }
    return wins ? opener : stack
  }
}
