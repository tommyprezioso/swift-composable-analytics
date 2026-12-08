// Everything that doesn't need TCA lives in `AnalyticsCore`. Re-export it so
// `import ComposableAnalytics` keeps exposing `AnalyticsClient`, `AnalyticsData`
// and `\.analyticsClient` exactly as before.
@_exported import AnalyticsCore
