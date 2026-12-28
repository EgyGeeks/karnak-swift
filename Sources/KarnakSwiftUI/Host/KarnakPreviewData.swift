/// Whose connections and data a branch preview uses (`docs/integration.md`, Try a branch).
public enum KarnakPreviewData: String, Sendable, CaseIterable {
  case dev, staging, prod
}
