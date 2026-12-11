import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The template choices and broken sources a destructive lifecycle plan removes or leaves.
struct AffectedTemplateChoices: View {
    let plan: DestructiveLifecyclePlan
    let workspace: Workspace?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            if !plan.removedChoices.isEmpty {
                Text("Choices to remove").bedrockType(.title3)
                ForEach(plan.removedChoices) { assignment in
                    Text(referencePath(assignment.owner))
                        .bedrockType(.callout)
                    switch assignment.choice {
                    case .noTemplate:
                        Text("No template")
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                    case .useSource(let source):
                        Text(referencePath(source))
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                    }
                }
            }
            if !plan.brokenDependencies.isEmpty {
                Text("Remaining assignments with broken sources").bedrockType(.title3)
                ForEach(plan.brokenDependencies) { assignment in
                    Text(referencePath(assignment.owner))
                        .bedrockType(.callout)
                    if case .useSource(let source) = assignment.choice {
                        Text(referencePath(source))
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                    }
                }
            }
        }
    }

    private func referencePath(_ reference: FileReference) -> String {
        TemplatePathText.of(reference, in: workspace)
    }
}
