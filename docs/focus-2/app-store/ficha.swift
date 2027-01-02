// Arma las láminas de la ficha del App Store: una captura de la app, su frase y las órbitas de Focus cruzando de una a otra.
// Uso: ficha <lista.json> <carpeta de capturas> <carpeta de salida> <fuente semibold> <fuente medium> [ancho alto]
import SwiftUI
import CoreText
import ImageIO
import UniformTypeIdentifiers

struct Page: Decodable { var shot: String; var out: String; var title: String; var detail: String; var loose: Loose? }
/// Una foto suelta encima del teléfono: un trozo de otra captura (`crop`, en sus píxeles), un poco girado, como puesto ahí con la mano.
/// `at` es su centro y `width` su ancho, en una lámina de 1206 de ancho.
struct Loose: Decodable { var shot: String; var crop: [CGFloat]; var at: [CGFloat]; var width: CGFloat; var turn: Double }

func letter(_ path: String, _ size: CGFloat) -> Font {
    let all = (CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: path) as CFURL) as? [CTFontDescriptor]) ?? []
    return Font(CTFontCreateWithFontDescriptor(all[0], size, nil))
}
extension Color { init(_ hex: UInt) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) } }

struct Sheet: View {
    let page: Page, index: Int, count: Int, shot: CGImage, loose: CGImage?, size: CGSize, big: String, small: String
    var body: some View {
        let u = size.width / 1206, phone = 886 * u, ratio = CGFloat(shot.height) / CGFloat(shot.width), corner = 118 * u
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(0x10162B), Color(0x0B0F1D)], startPoint: .top, endPoint: .bottom)
            // Dos órbitas muy grandes que siguen de una lámina a la siguiente, como una sola imagen.
            ZStack {
                orbit([Color(0x5B8CFF), Color(0x8FB2FF)], 2.6)
                orbit([Color(0xB9A4FF), Color(0x8A6CFF)], -2.6)
            }
            .frame(width: size.width * CGFloat(count), height: size.height)
            .offset(x: size.width * (CGFloat(count - 1) / 2 - CGFloat(index)), y: 60 * u)
            RadialGradient(colors: [Color(0x6C9BFF).opacity(0.26), .clear], center: .init(x: 0.5, y: 0.34), startRadius: 0, endRadius: 900 * u)
            VStack(spacing: 32 * u) {
                Text(page.title).font(letter(big, 104 * u)).tracking(-2.4 * u).lineSpacing(2 * u).foregroundStyle(.white)
                Text(page.detail).font(letter(small, 46 * u)).tracking(-0.3 * u).foregroundStyle(Color(0xC4CDE6))
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(width: size.width - 110 * u, height: 470 * u, alignment: .center).padding(.top, 84 * u)
            Image(decorative: shot, scale: 1).resizable().interpolation(.high).frame(width: phone, height: phone * ratio)
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .padding(14 * u).background(Color(0x05070E), in: RoundedRectangle(cornerRadius: corner + 14 * u, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: corner + 14 * u, style: .continuous).strokeBorder(Color(0x56617F), lineWidth: 3 * u) }
                .shadow(color: .black.opacity(0.55), radius: 60 * u, y: 30 * u)
                .padding(.top, 606 * u)
            if let loose, let place = page.loose {
                let width = place.width * u, height = width * CGFloat(loose.height) / CGFloat(loose.width)
                Image(decorative: loose, scale: 1).resizable().interpolation(.high).frame(width: width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 10 * u, style: .continuous))
                    .padding(20 * u).background(.white, in: RoundedRectangle(cornerRadius: 24 * u, style: .continuous))
                    .rotationEffect(.degrees(place.turn)).shadow(color: .black.opacity(0.42), radius: 44 * u, y: 26 * u)
                    .offset(x: place.at[0] * u - size.width / 2, y: place.at[1] * u - height / 2)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top).clipped()
    }
    func orbit(_ colors: [Color], _ turn: Double) -> some View {
        Ellipse().stroke(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing), lineWidth: 6 * size.width / 1206)
            .frame(width: size.width * CGFloat(count) * 1.02, height: size.height * 0.6).rotationEffect(.degrees(turn)).opacity(0.62)
    }
}

@main struct Ficha {
    @MainActor static func main() throws {
        let a = CommandLine.arguments
        let pages = try JSONDecoder().decode([Page].self, from: Data(contentsOf: URL(fileURLWithPath: a[1])))
        let size = a.count > 7 ? CGSize(width: Double(a[6])!, height: Double(a[7])!) : CGSize(width: 1206, height: 2622)
        func picture(_ name: String) -> CGImage? { CGImageSourceCreateWithURL(URL(fileURLWithPath: a[2] + "/" + name) as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }
        for (index, page) in pages.enumerated() {
            guard let shot = picture(page.shot) else { print("sin captura:", page.shot); continue }
            let loose = page.loose.flatMap { piece in picture(piece.shot)?.cropping(to: CGRect(x: piece.crop[0], y: piece.crop[1], width: piece.crop[2], height: piece.crop[3])) }
            let renderer = ImageRenderer(content: Sheet(page: page, index: index, count: pages.count, shot: shot, loose: loose, size: size, big: a[4], small: a[5]))
            renderer.scale = 1
            guard let image = renderer.cgImage else { print("no se dibujó", page.out); continue }
            // Sin canal alfa: así lo pide App Store Connect.
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let flat = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            flat.draw(image, in: CGRect(origin: .zero, size: size))
            let out = URL(fileURLWithPath: a[3] + "/" + page.out)
            let file = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(file, flat.makeImage()!, nil); CGImageDestinationFinalize(file)
            print(page.out, image.width, image.height)
        }
    }
}
