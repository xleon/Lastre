import ComposableArchitecture

/// Stub: the issue that builds the "Power and temperatures" section fills in its state, actions and effects.
@Reducer
public struct PowerFeature {
    @ObservableState
    public struct State: Equatable {
        public init() {}
    }

    public enum Action: Equatable {
        case tick
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { _, action in
            switch action {
            case .tick: .none
            }
        }
    }
}
