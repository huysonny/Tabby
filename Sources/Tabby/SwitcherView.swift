import SwiftUI

struct SwitcherView: View {
    @ObservedObject var model: SwitcherModel
    var onPick: (Int) -> Void
    var onAction: (SwitcherAction, Int) -> Void

    static let cell = CGSize(width: 280, height: 214)
    static let hintHeight: CGFloat = 26
    static let spacing: CGFloat = 10
    static let padding: CGFloat = 16

    /// Chọn tỉ lệ ô lớn nhất (≤ 1) để bảng vừa màn hình cả hai chiều. Ô nhỏ lại thì mỗi hàng chứa được nhiều ô hơn.
    static func layout(for count: Int, maxWidth: CGFloat, maxHeight: CGFloat) -> (scale: CGFloat, columns: Int, size: CGSize) {
        let n = max(count, 1)
        var best: (CGFloat, Int, CGSize)?
        for step in stride(from: 1.0, through: 0.4, by: -0.05) {
            let s = CGFloat(step)
            let w = cell.width * s, h = cell.height * s
            let cols = max(1, min(n, Int((maxWidth - padding * 2 + spacing) / (w + spacing))))
            let rows = Int(ceil(Double(n) / Double(cols)))
            let size = CGSize(width: max(CGFloat(cols) * (w + spacing) - spacing + padding * 2, 420),
                              height: CGFloat(rows) * (h + spacing) - spacing + padding * 2 + hintHeight)
            best = (s, cols, size)
            if size.height <= maxHeight { break }
        }
        return best!
    }

    var body: some View {
        GeometryReader { _ in
            let cols = model.columns
            VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cell.width * model.scale), spacing: Self.spacing), count: cols),
                      spacing: Self.spacing) {
                ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, w in
                    cellView(w, selected: index == model.selected)
                        .onTapGesture { onPick(index) }
                        .onHover { if $0 { model.selected = index } }
                }
            }
            .padding(Self.padding)
            Text(model.needsScreenPermission
                 ? "Cấp quyền Ghi màn hình cho Tabby (Cài đặt → Quyền hệ thống) để xem ảnh từng cửa sổ"
                 : "W đóng cửa sổ   ·   M thu nhỏ   ·   Q thoát app   ·   F buộc thoát (Force Quit)")
                .font(.caption).foregroundStyle(.secondary)
                .frame(height: Self.hintHeight, alignment: .top)
            }
            .frame(maxWidth: .infinity)
        }
        .background(VisualEffect().clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)))
    }

    @ViewBuilder
    private func cellView(_ w: SwitchableWindow, selected: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let thumb = model.thumbnails[w.id] {
                        Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fit)
                            .opacity(w.isMinimized ? 0.6 : 1) // cửa sổ đang minimize: ảnh mờ hơn
                    } else {
                        Image(nsImage: w.icon).resizable().aspectRatio(contentMode: .fit).padding(28)
                            .opacity(w.isMinimized ? 0.5 : 1)
                    }
                }
                // Chữ tiêu đề + lề (~48 điểm) không co theo tỉ lệ → ảnh nhường phần còn lại
                .frame(width: Self.cell.width * model.scale - 16, height: max(24, Self.cell.height * model.scale - 48))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                if model.thumbnails[w.id] != nil {
                    Image(nsImage: w.icon).resizable().frame(width: 32, height: 32).offset(x: 6, y: 6)
                }
            }
            .overlay(alignment: .topTrailing) {
                if selected { actionButtons(index: model.windows.firstIndex(where: { $0.id == w.id }) ?? 0) }
            }
            Text(w.title)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity)
        }
        .padding(8)
        .frame(width: Self.cell.width * model.scale, height: Self.cell.height * model.scale)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.35) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
    }
}

extension SwitcherView {
    @ViewBuilder
    func actionButtons(index: Int) -> some View {
        HStack(spacing: 4) {
            actionButton("minus", help: "Thu nhỏ (M)", color: .yellow) { onAction(.minimize, index) }
            actionButton("xmark", help: "Đóng cửa sổ (W)", color: .orange) { onAction(.closeWindow, index) }
            actionButton("power", help: "Thoát app (Q)", color: .gray) { onAction(.quit, index) }
            actionButton("bolt.fill", help: "Buộc thoát – Force Quit (F)", color: .red) { onAction(.forceQuit, index) }
        }
        .padding(5)
    }

    private func actionButton(_ symbol: String, help: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(color.opacity(0.9)))
                .shadow(radius: 2)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}
