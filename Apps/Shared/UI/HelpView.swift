import SwiftUI

/// Hilfe und Fehlersuche. Texte stehen im String Catalog (de und en).
struct HelpView: View {
    private struct Topic: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let body: LocalizedStringKey
    }

    private let topics: [Topic] = [
        Topic(id: "start", title: "Erste Schritte", body: "help.start"),
        Topic(id: "views", title: "Die Ansichten", body: "help.views"),
        Topic(id: "input", title: "Eingabe", body: "help.input"),
        Topic(id: "faders", title: "Fader und Seiten", body: "help.faders"),
        Topic(id: "encoders", title: "Encoder", body: "help.encoders"),
        Topic(id: "mobile", title: "Unterwegs", body: "help.mobile"),
        Topic(id: "trouble", title: "Fehlersuche", body: "help.trouble"),
        Topic(id: "limits", title: "Was die App nicht weiß", body: "help.limits"),
    ]

    var body: some View {
        List(topics) { t in
            DisclosureGroup {
                Text(t.body).font(.system(size: 14)).padding(.vertical, 4)
            } label: {
                Text(t.title).font(.headline)
            }
        }
        .navigationTitle("Hilfe")
    }
}
