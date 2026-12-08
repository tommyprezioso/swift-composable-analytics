import AnalyticsCore
import Dependencies
import XCTest

/// A plain MVVM view model: no TCA anywhere.
private final class LoginViewModel {
	@Dependency(\.analyticsClient) var analyticsClient

	var username = ""

	func onAppear() {
		analyticsClient.send(.screen(name: "Login"))
	}

	func loginButtonTapped() {
		analyticsClient.send(.event(name: "LoginButtonTapped", properties: ["username": username]))
	}
}

final class AnalyticsCoreTests: XCTestCase {
	func testViewModelSendsEventThroughDependency() {
		let model = withDependencies {
			$0.analyticsClient.expect(.event(name: "LoginButtonTapped", properties: ["username": "blob"]))
		} operation: {
			LoginViewModel()
		}
		model.username = "blob"

		model.loginButtonTapped()
	}

	func testViewModelSendsScreen() {
		let model = withDependencies {
			$0.analyticsClient.expect(.screen(name: "Login"))
		} operation: {
			LoginViewModel()
		}

		model.onAppear()
	}

	func testSendArraySendsInOrder() {
		let received = LockIsolated<[AnalyticsData]>([])
		let client = AnalyticsClient { data in received.withValue { $0.append(data) } }

		client.send(["first", .screen(name: "Second"), .userId("third")])

		XCTAssertEqual(received.value, ["first", .screen(name: "Second"), .userId("third")])
	}

	func testMergeSendsToEveryClient() {
		let first = LockIsolated<[AnalyticsData]>([])
		let second = LockIsolated<[AnalyticsData]>([])
		let client = AnalyticsClient.merge(
			AnalyticsClient { data in first.withValue { $0.append(data) } },
			AnalyticsClient { data in second.withValue { $0.append(data) } }
		)

		client.send("Tapped")

		XCTAssertEqual(first.value, ["Tapped"])
		XCTAssertEqual(second.value, ["Tapped"])
	}
}
