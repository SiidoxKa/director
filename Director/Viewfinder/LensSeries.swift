import SwiftUI

// Manufacturer lens series grouped by brand. Focal lengths come from each
// manufacturer's published range; the selected series links to its source.
struct LensSeriesSection<Row: View>: View {
    let catalog: CameraCatalog
    let selectedID: String
    @ViewBuilder let row: (LensSet) -> Row
    private var brands: [String] {
        var seen: [String] = []
        for lens in catalog.lensSets { if let b = lens.brand, !seen.contains(b) { seen.append(b) } }
        return seen
    }
    var body: some View {
        Section {
            ForEach(brands, id: \.self) { brand in
                DisclosureGroup {
                    ForEach(catalog.lensSets.filter { $0.brand == brand }) { row($0) }
                } label: {
                    HStack {
                        Text(verbatim: brand)
                        Spacer()
                        if catalog.lensSets.contains(where: { $0.brand == brand && $0.id == selectedID }) {
                            Image(systemName: "checkmark").accessibilityLabel("Selected")
                        }
                    }
                }
            }
            if let lens = catalog.lensSets.first(where: { $0.id == selectedID }), let source = lens.source,
                let url = URL(string: source)
            {
                Link("Lens manufacturer source", destination: url)
            }
        } header: {
            Text("Lens series")
        } footer: {
            Text("Published focal lengths. Anamorphic series set their squeeze automatically.")
        }
    }
}
