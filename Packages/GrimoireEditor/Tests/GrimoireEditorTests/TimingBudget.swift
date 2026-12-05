import Foundation

/// A timing budget, stretched on slower machines. Virtualized machines set
/// `GRIMOIRE_PERF_BUDGET_SCALE` so timing budgets fail on regressions, not on hardware.
/// Each package's test target keeps an identical copy, since packages can't share test code.
func budget(_ duration: Duration) -> Duration {
    duration * budgetScale
}

private let budgetScale: Int = {
    let value = ProcessInfo.processInfo.environment["GRIMOIRE_PERF_BUDGET_SCALE"]
    return value.flatMap { Int($0) }.map { max($0, 1) } ?? 1
}()
