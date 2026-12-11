import GrimoireCore
import GrimoireShell
import SwiftUI

extension View {
    /// The rename and alias prompts, banish confirmation and error alert for a window's file actions.
    func fileActionPrompts(_ actions: FileActions, workspace: Workspace?, select: @escaping (URL) -> Void) -> some View
    {
        modifier(FileActionPrompts(actions: actions, workspace: workspace, select: select))
    }
}
