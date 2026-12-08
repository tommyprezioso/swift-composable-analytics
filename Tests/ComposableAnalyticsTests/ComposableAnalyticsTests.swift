import ComposableAnalytics
import ComposableArchitecture
import XCTest

private struct Counter: Reducer {
	struct State: Equatable {
		var count = 0
	}

	enum Action {
		case incrementButtonTapped
	}

	var body: some ReducerOf<Self> {
		AnalyticsReducer { _, action in
			switch action {
			case .incrementButtonTapped:
				return "IncrementButtonTapped"
			}
		}

		Reduce { state, action in
			switch action {
			case .incrementButtonTapped:
				state.count += 1
				return .none
			}
		}
	}
}

@MainActor
final class ComposableAnalyticsTests: XCTestCase {
	// `import ComposableAnalytics` alone must still expose the core types and dependency.
	func testReducerSendsAnalytics() async {
		let store = TestStore(initialState: Counter.State()) {
			Counter()
		}
		store.dependencies.analyticsClient.expect("IncrementButtonTapped")

		await store.send(.incrementButtonTapped) {
			$0.count = 1
		}
	}
}
