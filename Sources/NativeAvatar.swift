import SwiftUI

struct NativeAvatar:View {
    let source:String
    let fallback:String
    var size:CGFloat = 34
    @State private var image:UIImage?

    var body:some View {
        Group {
            if let image {
                Image(uiImage:image).resizable().scaledToFill()
                    .accessibilityIdentifier("account-avatar-image")
            } else {
                Text(String(fallback.prefix(1)).uppercased()).font(.system(size:size*0.36))
                    .foregroundStyle(Blue.ink).frame(maxWidth:.infinity,maxHeight:.infinity).background(Blue.soft)
            }
        }.frame(width:size,height:size).clipShape(Circle())
            .task(id:source) { image = Self.decode(source) }
    }

    static func decode(_ source:String) -> UIImage? {
        guard source.utf8.count <= 180000,
              let comma = source.firstIndex(of:","),
              ["data:image/jpeg;base64","data:image/png;base64","data:image/webp;base64"].contains(String(source[..<comma])),
              let data = Data(base64Encoded:String(source[source.index(after:comma)...])) else { return nil }
        return UIImage(data:data)
    }
}
