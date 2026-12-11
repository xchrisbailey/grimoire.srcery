import GrimoireCore
import GrimoireShell
import SwiftUI

struct DestructiveLifecycleSheet: View {
    let plan: DestructiveLifecyclePlan
    let actions: FileActions
    let workspace: Workspace?

    var body: some View {
        #if os(iOS)
        DestructiveLifecycleIOSBody(plan: plan, actions: actions, workspace: workspace)
        #else
        DestructiveLifecycleMacBody(plan: plan, actions: actions, workspace: workspace)
        #endif
    }
}
