import SwiftUI
import AppKit

// MARK: - 侧边栏

struct SidebarView: View {
    @Binding var section: SidebarSection

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 62, height: 62)
                Text("小右键: \(rightyVersion)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(UI.sidebarText)
                Button("GitHub") { openExternal(rightyRepoURL) }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(red: 0.38, green: 0.67, blue: 1.0))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
            .padding(.bottom, 26)
            .background(WindowDragArea())

            VStack(spacing: 0) {
                ForEach(SidebarSection.allCases) { item in
                    SidebarNavRow(item: item, selected: section == item) {
                        withAnimation(.easeOut(duration: 0.12)) { section = item }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .frame(width: 236)
        .frame(maxHeight: .infinity)
        .background(
            LinearGradient(colors: [UI.sidebarTop, UI.sidebarBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
    }
}

struct SidebarNavRow: View {
    let item: SidebarSection
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                NavIcon(section: item)
                Text(item.title)
                    .font(.system(size: 14.5, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? Color.white : UI.sidebarText.opacity(0.86))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? UI.sidebarSelected : (hovering ? Color.white.opacity(0.07) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// 新菜单图标本身带白底，直接铺上；工具箱、使用说明补同尺寸的白底
struct NavIcon: View {
    let section: SidebarSection

    var body: some View {
        Group {
            switch section {
            case .newFiles:
                uiImage("ui_new_file")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            case .commonDirs:
                uiImage("ui_common_dir")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            case .toolbox:
                ZStack {
                    tile
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(red: 1.0, green: 0.72, blue: 0.36), Color(red: 0.92, green: 0.48, blue: 0.16)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            case .guide:
                ZStack {
                    tile
                    Image(systemName: "questionmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(red: 0.28, green: 0.55, blue: 1.0), Color(red: 0.10, green: 0.34, blue: 0.86)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            }
        }
        .frame(width: 30, height: 30)
    }

    private var tile: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom))
            .frame(width: 28, height: 28)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.28), radius: 1.5, x: 0, y: 1)
    }
}
