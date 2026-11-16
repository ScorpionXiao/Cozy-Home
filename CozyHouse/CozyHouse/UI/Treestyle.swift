//
//  Treestyle.swift
//  CozyHouse
//
//  Created by Rumik He on 11/16/26.
//

import SwiftUI

/// The treehouse screens in the onboarding's look (Rumik's design): Grandstander titles,
/// Quicksand text, cream / honey / brown, thin honey outlines and soft shadows instead of
/// dark outlines and hard drop shadows. Orange-red is kept for one thing only: "something needs you".
///
/// Only colours, fonts and shapes live here; nothing in this file changes what a screen does.
enum TH {
    static let brown = OB.brown                     // text, buttons
    static let honey = OB.gold                      // outlines, tab bar
    static let butter = OB.butter                   // text on brown
    static let panel = OB.cream                     // #FFECBD: sheets and panels
    static let card = OB.white                      // #FFFBF0: cards and tiles
    static let page = OB.paper                      // #FDFAF1: page background
    static let soft = OB.soft                       // secondary text
    static let sage = OB.green                      // done, allowed
    static let alert = Color(hex: "#E8693F")        // the "needs you" highlight
    static let off = Color(hex: "#E3CFA8")          // a disabled button
    static let danger = Color(hex: "#C0603A")       // put away, delete
    static let shadow = Color(hex: "#996C42").opacity(0.28)
}

extension View {
    /// A cream card with a thin honey outline and a soft shadow.
    func thCard(radius: CGFloat = 20, fill: Color = TH.card, line: CGFloat = 2) -> some View {
        background(RoundedRectangle(cornerRadius: radius).fill(fill).shadow(color: TH.shadow, radius: 8, y: 4))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(TH.honey, lineWidth: line))
    }
}

/// A brown button face with butter text (the onboarding's big button, smaller).
struct THButtonLabel: View {
    let title: String
    var size: CGFloat = 16
    var height: CGFloat = 40
    var enabled = true
    var full = false

    var body: some View {
        Text(title)
            .font(OB.title(size))
            .padding(.top, 2)
            .foregroundStyle(enabled ? TH.butter : TH.card)
            .padding(.horizontal, 16)
            .frame(maxWidth: full ? .infinity : nil)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: height * 0.4).fill(enabled ? TH.brown : TH.off))
    }
}

/// Section titles in the settings sheets.
struct THHeader: View {
    let text: String
    var body: some View {
        Text(text).font(OB.title(15)).foregroundStyle(TH.brown).textCase(nil)
    }
}

/// The settings sheets (House, My treehouses) keep the system list, dressed in the treehouse colours.
struct THListStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(TH.panel.ignoresSafeArea())
            .font(OB.text(15))
            .foregroundStyle(TH.brown)
            .tint(TH.brown)
            .toolbarBackground(TH.panel, for: .navigationBar)
    }
}

extension View {
    func thList() -> some View { modifier(THListStyle()) }
}

/// Title bar of the settings sheets: the title in the middle, a plain brown Done button on the right.
struct THSheetHeader: View {
    let title: String
    var onDone: (() -> Void)?

    var body: some View {
        ZStack {
            Text(title).font(OB.title(21)).foregroundStyle(TH.brown)
            if let onDone {
                HStack {
                    Spacer()
                    Button { Sound.play("ui_sheet_down"); onDone() } label: { THButtonLabel(title: "Done", size: 15, height: 34) }
                        .buttonStyle(PressStyle())
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18).padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .background(TH.panel)
    }
}
