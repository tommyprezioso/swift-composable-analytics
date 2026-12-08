# Composable Analytics

A decoupled, testable way to add analytics to an iOS app, so analytics code doesn't get tangled up with feature code. It works with **plain MVVM** (SwiftUI or UIKit) and with **The Composable Architecture (TCA)**.

* [Which library do I import?](#which-library-do-i-import)
* [Installation](#installation)
* [The basics: `AnalyticsData` and `AnalyticsClient`](#the-basics-analyticsdata-and-analyticsclient)
* [MVVM apps (no TCA)](#mvvm-apps-no-tca)
  * [1. Configure the client at app launch](#1-configure-the-client-at-app-launch)
  * [2. Send analytics from a view model](#2-send-analytics-from-a-view-model)
  * [3. Child view models](#3-child-view-models)
  * [4. UIKit](#4-uikit)
  * [5. Testing view models](#5-testing-view-models)
  * [Without `@Dependency`: plain initializer injection](#without-dependency-plain-initializer-injection)
* [Composable Architecture apps](#composable-architecture-apps)
  * [Configure the client on the store](#configure-the-client-on-the-store)
  * [`AnalyticsReducer`](#analyticsreducer)
  * [`MultipleAnalyticsReducer`](#multipleanalyticsreducer)
  * [Analytics when state changes](#analytics-when-state-changes)
  * [Testing reducers](#testing-reducers)
* [Apps that mix MVVM and TCA](#apps-that-mix-mvvm-and-tca)
* [Custom analytics clients](#custom-analytics-clients)
* [Migrating from earlier versions](#migrating-from-earlier-versions)

## Which library do I import?

The package has two libraries:

| Library | Use it for | Depends on |
| --- | --- | --- |
| `AnalyticsCore` | MVVM / plain SwiftUI or UIKit code, and analytics clients (Firebase etc.) | [swift-dependencies](https://github.com/pointfreeco/swift-dependencies) only |
| `ComposableAnalytics` | TCA features (`AnalyticsReducer`, `.analyticsOnChange`, …) | `AnalyticsCore` + TCA |

`ComposableAnalytics` re-exports `AnalyticsCore`, so TCA code only needs `import ComposableAnalytics`.

An MVVM module that depends only on `AnalyticsCore` never compiles or links TCA.

## Installation

Add the package:

```swift
.package(url: "https://github.com/tommyprezioso/swift-composable-analytics", from: "1.2.0"),
```

Then add the library you need to your target:

```swift
// MVVM target
.target(
  name: "LoginFeature",
  dependencies: [
    .product(name: "AnalyticsCore", package: "swift-composable-analytics"),
  ]
),

// TCA target
.target(
  name: "SettingsFeature",
  dependencies: [
    .product(name: "ComposableAnalytics", package: "swift-composable-analytics"),
  ]
),
```

## The basics: `AnalyticsData` and `AnalyticsClient`

Each analytics message is an `AnalyticsData` value:

```swift
public enum AnalyticsData: Equatable {
  case event(name: String, properties: [String: String] = [:])
  case screen(name: String)
  case userId(String)
  case userProperty(name: String, value: String)
  case error(Error)
}
```

Most events have no properties, so `AnalyticsData` can be written as a string literal: `"LoginButtonTapped"` is the same as `.event(name: "LoginButtonTapped")`.

An `AnalyticsClient` is the thing that sends `AnalyticsData` somewhere (the console, Firebase, …). It's available everywhere as a dependency, `@Dependency(\.analyticsClient)`, with these defaults:

| Context | Default client |
| --- | --- |
| App (live) | `unimplemented`: **you must provide one** (see below) |
| Tests | `unimplemented`: any analytics you didn't `expect` fails the test |
| SwiftUI previews | `consoleLogger`: previews just work |

## MVVM apps (no TCA)

### 1. Configure the client at app launch

Set the live client once, before any view model is created. With recent versions of swift-dependencies, use `prepareDependencies`:

```swift
import AnalyticsCore
import SwiftUI

@main
struct MyApp: App {
  init() {
    prepareDependencies {
      $0.analyticsClient = .merge(.consoleLogger, .firebaseClient)
    }
  }

  var body: some Scene {
    WindowGroup { RootView() }
  }
}
```

If your swift-dependencies version doesn't have `prepareDependencies` yet, create your root view model inside `withDependencies` instead:

```swift
@main
struct MyApp: App {
  @State private var model = withDependencies {
    $0.analyticsClient = .merge(.consoleLogger, .firebaseClient)
  } operation: {
    RootViewModel()
  }

  var body: some Scene {
    WindowGroup { RootView(model: model) }
  }
}
```

### 2. Send analytics from a view model

Declare the dependency and call `send(_:)`:

```swift
import AnalyticsCore
import Observation

@MainActor
@Observable
final class LoginViewModel {
  var username = ""
  var isLoggedIn = false

  @ObservationIgnored
  @Dependency(\.analyticsClient) var analyticsClient

  func onAppear() {
    analyticsClient.send(.screen(name: "Login"))
  }

  func loginButtonTapped() async {
    analyticsClient.send(.event(name: "LoginButtonTapped", properties: ["username": username]))
    do {
      try await performLogin()
      isLoggedIn = true
      analyticsClient.send(["LoginSucceeded", .userId(username)])  // several, in order
    } catch {
      analyticsClient.send(.error(error))
    }
  }
}
```

```swift
struct LoginView: View {
  @State var model: LoginViewModel

  var body: some View {
    Form {
      TextField("Username", text: $model.username)
      Button("Log in") { Task { await model.loginButtonTapped() } }
    }
    .onAppear { model.onAppear() }
  }
}
```

Notes:

* Mark `@Dependency` as `@ObservationIgnored` inside `@Observable` classes. With `ObservableObject` you don't need anything extra.
* Keep analytics calls in the view model, not the view, so they can be tested.
* `send` is synchronous and fire-and-forget, so you can call it from anywhere.

### 3. Child view models

`@Dependency` reads the dependencies that are in effect **when the object is created**. If a parent view model creates a child later (for example when navigating), create it with `withDependencies(from: self)` so the child gets the same client as its parent. This matters most in tests:

```swift
@MainActor
@Observable
final class RootViewModel {
  var destination: LoginViewModel?

  @ObservationIgnored
  @Dependency(\.analyticsClient) var analyticsClient

  func loginTapped() {
    destination = withDependencies(from: self) {
      LoginViewModel()
    }
  }
}
```

If you configure the client with `prepareDependencies` and don't override it anywhere, plain `LoginViewModel()` also works. `withDependencies(from:)` is still the safe default.

### 4. UIKit

The same `@Dependency` works in any class, including view controllers:

```swift
import AnalyticsCore
import UIKit

final class SettingsViewController: UIViewController {
  @Dependency(\.analyticsClient) var analyticsClient

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    analyticsClient.send(.screen(name: "Settings"))
  }

  @objc func logoutTapped() {
    analyticsClient.send("LogoutTapped")
  }
}
```

### 5. Testing view models

In tests the client is `unimplemented`, so **every analytics message must be expected**. Create the model inside `withDependencies` and call `expect` for each message you expect to be sent:

```swift
import AnalyticsCore
import XCTest
@testable import LoginFeature

@MainActor
final class LoginViewModelTests: XCTestCase {
  func testOnAppearSendsScreen() {
    let model = withDependencies {
      $0.analyticsClient.expect(.screen(name: "Login"))
    } operation: {
      LoginViewModel()
    }

    model.onAppear()
  }

  func testLoginTapSendsEvent() async {
    let model = withDependencies {
      $0.analyticsClient.expect(.event(name: "LoginButtonTapped", properties: ["username": "blob"]))
      $0.analyticsClient.expect("LoginSucceeded")
      $0.analyticsClient.expect(.userId("blob"))
      // ...override the login dependency here too
    } operation: {
      LoginViewModel()
    }
    model.username = "blob"

    await model.loginButtonTapped()
  }
}
```

The expectations are exhaustive in both directions:

* The test fails if an expected message is **never sent**.
* The test fails if a message that **wasn't expected** is sent.

`expect` doesn't check order. To check exact order, or to inspect what was sent, record the messages instead:

```swift
func testLoginSendsAnalyticsInOrder() async {
  let sent = LockIsolated<[AnalyticsData]>([])
  let model = withDependencies {
    $0.analyticsClient = AnalyticsClient { data in sent.withValue { $0.append(data) } }
  } operation: {
    LoginViewModel()
  }
  model.username = "blob"

  await model.loginButtonTapped()

  XCTAssertEqual(sent.value, [
    .event(name: "LoginButtonTapped", properties: ["username": "blob"]),
    "LoginSucceeded",
    .userId("blob"),
  ])
}
```

### Without `@Dependency`: plain initializer injection

If you'd rather not use swift-dependencies in your view models, `AnalyticsClient` is a plain struct that you can pass in yourself:

```swift
final class CheckoutViewModel: ObservableObject {
  private let analytics: AnalyticsClient

  init(analytics: AnalyticsClient) {
    self.analytics = analytics
  }

  func payTapped() {
    analytics.send("PayTapped")
  }
}

// App
let model = CheckoutViewModel(analytics: .merge(.consoleLogger, .firebaseClient))

// Test
var analytics = AnalyticsClient { _ in XCTFail("Unexpected analytics") }
analytics.expect("PayTapped")
CheckoutViewModel(analytics: analytics).payTapped()
```

## Composable Architecture apps

### Configure the client on the store

Provide the live client when you create the root `Store`:

```swift
import ComposableAnalytics
import ComposableArchitecture

let store = Store(initialState: AppFeature.State()) {
  AppFeature()
} withDependencies: {
  $0.analyticsClient = .merge(.consoleLogger, .firebaseClient)
}
```

Every child feature scoped from this store picks up the same client automatically.

### `AnalyticsReducer`

Add an `AnalyticsReducer` to a feature's `body`. It takes a closure that maps `(state, action)` to an optional `AnalyticsData`. Return `nil` when an action shouldn't send anything:

```swift
@Reducer
struct LoginFeature {
  @ObservableState
  struct State: Equatable {
    var username = ""
  }

  enum Action {
    case onAppear
    case loginButtonTapped
    case loginResponse(Result<User, Error>)
  }

  var body: some ReducerOf<Self> {
    AnalyticsReducer { state, action in
      // `state` is read-only here, so analytics can never change app behaviour.
      switch action {
      case .onAppear:
        return .screen(name: "Login")
      case .loginButtonTapped:
        return .event(name: "LoginButtonTapped", properties: ["username": state.username])
      case .loginResponse(.failure(let error)):
        return .error(error)
      default:
        return nil
      }
    }

    Reduce { state, action in
      // Feature logic stays exactly as it was, with no analytics mixed in.
      ...
    }
  }
}
```

All of a feature's analytics live in one place, separate from its logic. A `default: return nil` at the end keeps the switch short.

### `MultipleAnalyticsReducer`

Use this when one action should send several messages. They're sent in order:

```swift
MultipleAnalyticsReducer { state, action in
  switch action {
  case .loginResponse(.success(let user)):
    return ["LoginSucceeded", .userId(user.id), .userProperty(name: "plan", value: user.plan)]
  default:
    return nil
  }
}
```

### Analytics when state changes

`.analyticsOnChange(of:)` sends analytics whenever a piece of state changes, whichever action changed it:

```swift
Reduce { state, action in
  // feature logic
}
.analyticsOnChange(of: \.count) { oldValue, newValue in
  .event(name: "CountChanged", properties: ["from": "\(oldValue)", "to": "\(newValue)"])
}
```

### Testing reducers

Set expectations on the `TestStore`'s dependencies:

```swift
import ComposableAnalytics
import ComposableArchitecture
import XCTest
@testable import LoginFeature

@MainActor
final class LoginFeatureTests: XCTestCase {
  func testLoginButtonTapped() async {
    let store = TestStore(initialState: LoginFeature.State(username: "blob")) {
      LoginFeature()
    }
    store.dependencies.analyticsClient.expect(
      .event(name: "LoginButtonTapped", properties: ["username": "blob"])
    )

    await store.send(.loginButtonTapped)
    // ...
  }
}
```

The same rules apply as for MVVM: the test fails if expected analytics aren't sent, and if unexpected analytics are sent.

## Apps that mix MVVM and TCA

Both styles use the same `\.analyticsClient` dependency, so one client can serve the whole app:

* `prepareDependencies` at launch sets the client for MVVM view models **and** TCA stores. Use it if you can.
* `Store(...) withDependencies:` only affects that store and its features. View models created outside it still need their own configuration (`prepareDependencies` or `withDependencies`).

## Custom analytics clients

The package ships with `AnalyticsClient.consoleLogger`, which prints in DEBUG builds. To add your own client, extend `AnalyticsClient`. Import `AnalyticsCore` (not `ComposableAnalytics`) so MVVM apps can use the client without TCA:

```swift
import AnalyticsCore
import FirebaseAnalytics
import FirebaseCrashlytics

public extension AnalyticsClient {
  static var firebaseClient: Self {
    .init { analyticsData in
      switch analyticsData {
      case let .event(name, properties):
        Analytics.logEvent(name, parameters: properties)
      case let .screen(name):
        Analytics.logEvent(AnalyticsEventScreenView, parameters: [AnalyticsParameterScreenName: name])
      case let .userId(id):
        Analytics.setUserID(id)
        Crashlytics.crashlytics().setUserID(id)
      case let .userProperty(name, value):
        Analytics.setUserProperty(value, forName: name)
      case let .error(error):
        Crashlytics.crashlytics().record(error: error)
      }
    }
  }
}
```

Use `merge` to send to several clients at once:

```swift
let analytics = AnalyticsClient.merge(.consoleLogger, .firebaseClient)
```

## Migrating from earlier versions

Nothing breaks. `import ComposableAnalytics` still gives you everything it did before: `AnalyticsClient`, `AnalyticsData`, `\.analyticsClient`, `expect` and the reducers.

What's new:

* The `AnalyticsCore` library, for code that shouldn't depend on TCA. Consider switching shared analytics clients (like a Firebase client) to `import AnalyticsCore`, so MVVM apps can use them.
* `AnalyticsClient.send(_:)` for one message or an ordered array.
* `AnalyticsClient` is now `Sendable`.
