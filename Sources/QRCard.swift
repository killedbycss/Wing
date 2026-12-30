import SwiftUI
import UniformTypeIdentifiers

struct QRCard: View {
    let image: NSImage
    let host: String

    static func show(_ text: String) {
        guard let url = Clip(text: text).url, let host = url.host, let image = Quick.code(text) else {
            Quick.feedback("Не удалось создать QR-код")
            return
        }
        Flyout.show(QRCard(image: image, host: host), height: 406, at: NSEvent.mouseLocation)
    }

    func copy() {
        Flyout.active?.dismiss()
        let board = NSPasteboard.general
        board.clearContents()
        Quick.feedback(board.writeObjects([image]) ? "QR-код скопирован" : "Буфер недоступен")
    }

    func save() {
        Flyout.active?.dismiss()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Wing.png"
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            guard let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            else {
                Quick.feedback("Ошибка преобразования в PNG")
                return
            }
            do {
                try png.write(to: url, options: .atomic)
                Quick.feedback("PNG сохранён")
            } catch {
                Quick.feedback("Не удалось сохранить PNG")
            }
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            FlyoutHeader(icon: "qrcode", title: "QR-код")
            Image(nsImage: image).interpolation(.none).resizable().scaledToFit()
                .frame(width: 230, height: 230).padding(6)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Ссылка на " + host)
            VStack(spacing: 4) {
                Text(verbatim: host).font(.headline).lineLimit(1).truncationMode(.middle)
                Text("Наведи камеру телефона на код").foregroundStyle(.secondary)
            }
            HStack {
                Button("Сохранить PNG…", action: save)
                Spacer()
                Button("→  Скопировать", action: copy).keyboardShortcut(.defaultAction)
            }
        }
        .padding(17)
        .onAppear { Flyout.active?.confirm = copy }
    }
}
