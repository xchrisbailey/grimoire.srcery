import Bedrock
import SwiftUI

/// The project's name field in the edit sheet.
struct ProjectNameField: View {
    @Binding var name: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Name")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            TextField("Project Name", text: $name)
                .textFieldStyle(.plain)
                .bedrockType(.body)
                .padding(.horizontal, Space.s3)
                .padding(.vertical, Space.s2)
                .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
                .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.borderStrong) }
        }
    }
}
