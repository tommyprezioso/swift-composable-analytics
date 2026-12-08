// swift-tools-version: 5.8

import PackageDescription

let package = Package(
	name: "swift-composable-analytics",
	platforms: [
		.iOS(.v16),
		.macOS(.v10_15),
		.tvOS(.v13),
		.watchOS(.v6),
	],
	products: [
		// TCA-free: `AnalyticsClient`, `AnalyticsData` and `@Dependency(\.analyticsClient)`.
		// Use this from MVVM / plain SwiftUI or UIKit code.
		.library(name: "AnalyticsCore", targets: ["AnalyticsCore"]),
		// TCA reducers (`AnalyticsReducer`, `.analyticsOnChange`, ...). Re-exports `AnalyticsCore`.
		.library(name: "ComposableAnalytics", targets: ["ComposableAnalytics"]),
	],
	dependencies: [
		.package(url: "https://github.com/pointfreeco/swift-composable-architecture", .upToNextMajor(from: "1.0.0")),
		.package(url: "https://github.com/pointfreeco/swift-dependencies", .upToNextMajor(from: "1.0.0")),
	],
	targets: [
		.target(
			name: "AnalyticsCore",
			dependencies: [
				.product(name: "Dependencies", package: "swift-dependencies"),
			]
		),
		.target(
			name: "ComposableAnalytics",
			dependencies: [
				"AnalyticsCore",
				.product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
			]
		),
		.testTarget(
			name: "AnalyticsCoreTests",
			dependencies: [
				"AnalyticsCore",
				.product(name: "Dependencies", package: "swift-dependencies"),
			]
		),
		.testTarget(
			name: "ComposableAnalyticsTests",
			dependencies: [
				"ComposableAnalytics",
				.product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
			]
		),
	]
)
