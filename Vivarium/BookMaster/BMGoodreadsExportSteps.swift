import SwiftUI
import UIKit

/// The numbered steps to take BookMaster's Goodreads file to Goodreads — shown beneath the export once the
/// file is saved: download the file again, open Goodreads' Import and Export page, and upload it there.
struct BMGoodreadsExportSteps: View {
    let fileName: String
    let downloading: Bool
    let onDownloadAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            step(1, title: "Download your file") {
                Text("Saved as \(fileName) — the share sheet offers it to Files, AirDrop or another app.")
                Button { onDownloadAgain() } label: {
                    Text(downloading ? "Preparing…" : "Download Again")
                }
                .ptButtonStyle()
                .disabled(downloading)
                .accessibilityLabel(downloading ? "Preparing the Goodreads file" : "Download the Goodreads file again")
            }
            BMRule()
            step(2, title: "Open Goodreads") {
                Text("It opens on Goodreads’ Import and Export page — the page where Goodreads takes an import.")
                Button {
                    UIApplication.shared.open(BMGoodreadsExport.page)
                } label: {
                    Label("Open Goodreads", systemImage: "safari")
                        .frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: true)
            }
            BMRule()
            step(3, title: "Upload the file there") {
                Text("Sign in to Goodreads as you normally would — your password goes to Goodreads, never here. If it offers to make a new account, choose Sign in. Then, under Import, choose \(fileName) and start the import. Goodreads adds the books in the background — a big library takes a while — and that page lists any it could not match.")
            }
        }
    }

    private func step<Content: View>(_ number: Int, title: String,
                                     @ViewBuilder body: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.ptFolio(.caption))
                .foregroundStyle(Color.ptAccent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.ptAccent.opacity(0.12)))
                .accessibilityLabel("Step \(number)")
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.ptSerif(.headline))
                    .accessibilityAddTraits(.isHeader)
                body()
                    .font(.subheadline)
                    .foregroundStyle(Color.ptMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
