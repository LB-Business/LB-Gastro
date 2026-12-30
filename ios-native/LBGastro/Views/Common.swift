import SwiftUI
import Combine
import UIKit

extension Color {
    static let gastroNavy = Color(red:13/255,green:36/255,blue:55/255)
    static let gastroTeal = Color(red:0,green:127/255,blue:96/255)
    static let gastroMint = Color(red:0,green:185/255,blue:133/255)
    static let gastroMuted = Color(red:96/255,green:119/255,blue:133/255)
    static let gastroPaper = Color(red:243/255,green:247/255,blue:247/255)
}
@MainActor struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment:.leading,spacing:12) { content }
            .frame(maxWidth:.infinity,alignment:.leading).padding(17)
            .background(Color.white).clipShape(RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.gastroMuted.opacity(0.16)))
    }
}
@MainActor struct Heading: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).font(.title3.weight(.bold)).foregroundColor(.gastroNavy).accessibilityAddTraits(.isHeader) }
}
@MainActor struct Sub: View {
    let label: String
    init(_ label: String) { self.label = label }
    var body: some View { Text(label).font(.caption).foregroundColor(.gastroMuted).fixedSize(horizontal:false,vertical:true) }
}
@MainActor struct Amount: View {
    let label: String, cents: Int64
    var color: Color = .gastroNavy
    var body: some View {
        HStack(alignment:.firstTextBaseline) {
            Text(label).foregroundColor(.gastroMuted).font(.subheadline)
            Spacer(minLength:8)
            Text(AR.money(cents)).font(.subheadline.weight(.semibold)).foregroundColor(color).multilineTextAlignment(.trailing)
        }
    }
}
@MainActor struct Metric: View {
    let label: String, value: String, icon: String
    var body: some View {
        Card {
            Image(systemName:icon).font(.title3).foregroundColor(.gastroTeal)
            Text(value).font(.title2.bold()).foregroundColor(.gastroNavy).lineLimit(1).minimumScaleFactor(0.55)
            Sub(label)
        }
    }
}
@MainActor struct ErrorBox: View {
    let message: String; var retry: (() -> Void)? = nil
    var body: some View {
        Card {
            Label(message,systemImage:"exclamationmark.circle").font(.subheadline).foregroundColor(.red)
            if let retry = retry { Button("Reintentar",action:retry).buttonStyle(.bordered) }
        }
    }
}
@MainActor struct EmptyBox: View {
    let message: String, icon: String
    var body: some View { Card { Label(message,systemImage:icon).foregroundColor(.gastroMuted).font(.subheadline) } }
}
@MainActor struct PrimaryButton: View {
    let title: String; var busy = false; var action: () -> Void
    var body: some View {
        Button(action:action) {
            HStack { Spacer(); if busy { ProgressView().tint(.white) }; Text(title).fontWeight(.semibold); Spacer() }
                .padding(13).foregroundColor(.white).background(Color.gastroTeal).cornerRadius(13)
        }.disabled(busy)
    }
}
@MainActor struct Brand: View {
    var size: CGFloat = 38
    private var logo: Image {
        #if GASTRO_XTOOL_TEST
        if let url = Bundle.module.url(forResource:"Brand",withExtension:"png"),
           let bitmap = UIImage(contentsOfFile:url.path) {
            return Image(uiImage:bitmap)
        }
        return Image(systemName:"fork.knife")
        #else
        return Image("Brand")
        #endif
    }
    var body: some View { logo.resizable().scaledToFill().frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:size*0.24)).accessibilityLabel("LB Gastro") }
}
@MainActor struct SheetHeader: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack { Heading(title); Spacer(); Button { dismiss() } label: { Image(systemName:"xmark.circle.fill").font(.title2).foregroundColor(.gastroMuted) }.accessibilityLabel("Cerrar") }
    }
}
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems:[url],applicationActivities:nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
