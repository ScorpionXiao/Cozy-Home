import SwiftUI

/// The big deck's task board (Rumik's doc, 18 Nov): today's three tasks and the treehouse's task, and your badges.
/// (This week's stars have their own board, the stars sign beside it: StarsBoardView.) Opened by tapping the notice board painted on the big deck's trunk, the level badge, or "Today's
/// tasks" in Activities.
/// In Rumik's look (TH / OB tokens), like the Shop.
struct TaskBoardView: View {
    @EnvironmentObject var store: HouseStore
    var onClose: () -> Void
    /// The same painted board is the scrapbook's noticeboard (Mia): how many pages are pinned and how many are new.
    var noticeboard: BoardTag? = nil
    /// Opens the noticeboard's drawings (nil: no link).
    var onNoticeboard: (() -> Void)? = nil

    enum Page: String, CaseIterable { case tasks = "Tasks", badges = "Badges" }
    @State private var page: Page = .tasks

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            pageChips
                .padding(.horizontal, 20).padding(.bottom, 10)
            if let onNoticeboard { noticeboardLink(onNoticeboard).padding(.horizontal, 20).padding(.bottom, 10) }
            TimelineView(.periodic(from: .now, by: 30)) { context in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        switch page {
                        case .tasks: tasksPage(now: context.date)
                        case .badges: badgesPage
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 30)
                }
            }
        }
        .foregroundStyle(TH.brown)
        .background(TH.panel.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .onAppear { store.refreshDay() }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Text("Task board").font(OB.title(26))
            Spacer()
            CoinPill(coins: store.wallet.coins, scale: 0.8)
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(TH.brown)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(TH.card))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 12)
    }

    private var pageChips: some View {
        HStack(spacing: 8) {
            ForEach(Page.allCases, id: \.self) { p in
                let on = p == page
                Button {
                    Haptics.selection()
                    Sound.play("ui_tab")
                    withAnimation(.easeOut(duration: 0.2)) { page = p }
                } label: {
                    HStack(spacing: 5) {
                        Text(p.rawValue).font(OB.title(14))
                        if p == .tasks, store.rewardsWaiting > 0 {
                            Circle().fill(TH.alert).frame(width: 8, height: 8)      // something to collect
                        }
                    }
                    .foregroundStyle(on ? TH.butter : TH.brown)
                    .padding(.horizontal, 14).frame(height: 34)
                    .background(Capsule().fill(on ? TH.brown : TH.card))
                    .overlay(Capsule().strokeBorder(on ? .clear : TH.honey, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// "Drawings on the noticeboard · 2 new >": the scrapbook's pages pinned to this board.
    private func noticeboardLink(_ open: @escaping () -> Void) -> some View {
        let pages = noticeboard?.pages ?? 0
        let fresh = noticeboard?.fresh ?? 0
        return Button { Haptics.selection(); open() } label: {
            HStack(spacing: 10) {
                Image(systemName: "pin.fill").font(.system(size: 15, weight: .bold))
                Text("Drawings on the noticeboard").font(OB.title(14.5)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if fresh > 0 {
                    Text("\(fresh) new").font(OB.title(12)).foregroundStyle(TH.card)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(TH.alert))
                } else {
                    Text(pages == 0 ? "None yet" : (pages == 1 ? "1 page" : "\(pages) pages"))
                        .font(OB.text(12)).foregroundStyle(TH.soft)
                }
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
            }
            .foregroundStyle(TH.brown)
            .padding(.horizontal, 14).frame(height: 44)
            .thCard(radius: 16)
        }
        .buttonStyle(.plain)
    }

    // MARK: Tasks

    @ViewBuilder
    private func tasksPage(now: Date) -> some View {
        levelCard
        sectionTitle("Together today")
        communityCard
        sectionTitle("Just for you")
        if let today = store.dayTasks, today.day == Progression.dayKey(now) {
            ForEach(today.tasks, id: \.self) { id in taskRow(id, today) }
            bonusRow(today)
        } else {
            Text("Today's tasks are on their way.")
                .font(OB.text(14)).foregroundStyle(TH.soft)
                .frame(maxWidth: .infinity).padding(18)
                .thCard(radius: 20)
        }
        Text("New tasks in \(Self.duration(from: now, to: Progression.nextDayStart(after: now))). Unfinished ones just go away, and anything done but not collected is collected for you.")
            .font(OB.text(12)).foregroundStyle(TH.soft)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(OB.title(18)).padding(.leading, 2).padding(.top, 6)
    }

    private var levelCard: some View {
        let step = Progression.inLevel(store.progress.xp)
        return HStack(spacing: 14) {
            LevelBadge(level: store.level, fraction: Double(step.have) / Double(max(step.need, 1)), size: 56)
            VStack(alignment: .leading, spacing: 6) {
                Text("Level \(store.level)").font(OB.title(19))
                XPBar(fraction: Double(step.have) / Double(max(step.need, 1)))
                Text("\(step.have) / \(step.need) XP to level \(store.level + 1)")
                    .font(OB.text(12)).foregroundStyle(TH.soft)
            }
        }
        .padding(16)
        .thCard(radius: 22)
    }

    @ViewBuilder
    private var communityCard: some View {
        if let today = store.community {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(today.title).font(OB.title(16))
                    Spacer(minLength: 6)
                    reward(coins: Progression.communityCoins, xp: Progression.communityXP)
                }
                XPBar(fraction: Double(today.count) / Double(max(today.goal, 1)))
                HStack(alignment: .center) {
                    Text(helpersLine(today)).font(OB.text(12)).foregroundStyle(TH.soft).lineLimit(2)
                    Spacer(minLength: 6)
                    if store.canCollectCommunity {
                        collectButton { store.collectCommunity() }
                    } else if today.isDone {
                        doneMark(today.helped(store.uid) ? "Collected" : "The house did it!")
                    } else {
                        Text("\(min(today.count, today.goal)) / \(today.goal)").font(OB.title(14))
                    }
                }
            }
            .padding(16)
            .thCard(radius: 22)
        } else {
            Text("Finding today's treehouse task…")
                .font(OB.text(14)).foregroundStyle(TH.soft)
                .frame(maxWidth: .infinity).padding(18)
                .thCard(radius: 22)
        }
    }

    /// "Kiki 4 · Mo 2 · you 1": a thank-you, not a ranking (in join order).
    private func helpersLine(_ today: CommunityDay) -> String {
        guard let house = store.house else { return "" }
        let parts = house.members.compactMap { member -> String? in
            let n = today.by[member] ?? 0
            guard n > 0 else { return nil }
            return "\(member == store.uid ? "you" : house.name(of: member)) \(n)"
        }
        return parts.isEmpty ? "Every chore that counts moves the bar." : parts.joined(separator: " · ")
    }

    private func taskRow(_ id: String, _ today: DayTasks) -> some View {
        let task = DailyTask.task(id)
        let target = task?.target ?? 1
        return HStack(spacing: 12) {
            Image(systemName: icon(task?.kind))
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14).fill(TH.panel))
            VStack(alignment: .leading, spacing: 3) {
                Text(task?.title ?? id).font(OB.title(15.5))
                reward(coins: Progression.taskCoins, xp: Progression.taskXP)
            }
            Spacer(minLength: 6)
            if today.isCollected(id) {
                doneMark("Done")
            } else if today.isDone(id) {
                collectButton { store.collectTask(id) }
            } else {
                VStack(alignment: .trailing, spacing: 5) {
                    Text("\(min(today.count(id), target)) / \(target)").font(OB.title(14))
                    if !today.swapped {
                        Button { Haptics.selection(); store.swapTask(id) } label: {
                            Text("Swap").font(OB.text(12)).underline().foregroundStyle(TH.soft)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Swap \(task?.title ?? "this task")")
                    }
                }
            }
        }
        .padding(.leading, 12).padding(.trailing, 14).padding(.vertical, 12)
        .thCard(radius: 20)
    }

    private func bonusRow(_ today: DayTasks) -> some View {
        HStack(spacing: 12) {
            Text("All three done").font(OB.title(15))
            reward(coins: Progression.allTasksCoins, xp: Progression.allTasksXP)
            Spacer(minLength: 6)
            if today.bonusCollected {
                doneMark("Done")
            } else if today.allDone {
                collectButton { store.collectBonus() }
            } else {
                Text("\(today.tasks.filter(today.isDone).count) / \(today.tasks.count)").font(OB.title(14))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20).strokeBorder(TH.honey, style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
    }

    private func icon(_ kind: DailyTask.Kind?) -> String {
        switch kind {
        case .social?: return "person.2.fill"
        case .medium?: return "star.fill"
        default: return "checkmark.circle.fill"
        }
    }

    // MARK: Badges

    @ViewBuilder
    private var badgesPage: some View {
        let earned = store.progress.badges.count
        let total = Badge.all.reduce(0) { $0 + $1.tiers.count }
        HStack {
            Text("My badges").font(OB.title(18))
            Spacer()
            Text("\(earned) of \(total)").font(OB.text(13)).foregroundStyle(TH.soft)
        }
        .padding(.leading, 2)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(Badge.all) { badge in badgeTile(badge) }
        }
        Text("Each badge is +\(Progression.badgeXP) XP. Bronze, silver and gold count as three.")
            .font(OB.text(12)).foregroundStyle(TH.soft)
            .frame(maxWidth: .infinity).padding(.top, 4)
    }

    private func badgeTile(_ badge: Badge) -> some View {
        let have = store.progress.stat(badge.stat)
        let tiersEarned = badge.tiers.indices.filter { store.progress.has(badge.key($0)) }.count
        let next = badge.tiers.indices.first { !store.progress.has(badge.key($0)) }
        let colours = [Color(hex: "#C98B5B"), Color(hex: "#AFB4BA"), TH.honey]    // bronze, silver, gold
        let tint = tiersEarned == 0 ? TH.off : (badge.tiers.count == 1 ? TH.honey : colours[tiersEarned - 1])
        return VStack(spacing: 6) {
            ZStack {
                Circle().fill(tiersEarned == 0 ? TH.card : tint.opacity(0.25))
                Circle().strokeBorder(tint, style: StrokeStyle(lineWidth: 3, dash: tiersEarned == 0 ? [5, 4] : []))
                Image(systemName: badge.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(tiersEarned == 0 ? TH.off : TH.brown)
            }
            .frame(width: 60, height: 60)
            Text(badge.name).font(OB.title(14)).multilineTextAlignment(.center)
            if badge.tiers.count > 1 {
                HStack(spacing: 4) {
                    ForEach(0..<badge.tiers.count, id: \.self) { t in
                        Circle().fill(t < tiersEarned ? colours[t] : TH.off.opacity(0.6)).frame(width: 7, height: 7)
                    }
                }
            }
            Text(next.map { "\(min(have, badge.tiers[$0])) / \(badge.tiers[$0]) \(badge.detail)" } ?? badge.detail)
                .font(OB.text(11)).foregroundStyle(TH.soft)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 168)
        .thCard(radius: 20)
        .accessibilityElement(children: .combine)
    }

    // MARK: Small pieces

    private func reward(coins: Int, xp: Int) -> some View {
        HStack(spacing: 4) {
            CoinDot(size: 13)
            Text("+\(coins)").font(OB.title(12.5))
            Text("+\(xp) XP").font(OB.title(12.5)).foregroundStyle(TH.soft).padding(.leading, 3)
        }
    }

    private func collectButton(_ action: @escaping () -> Void) -> some View {
        Button { Haptics.success(); action() } label: {
            THButtonLabel(title: "Collect", size: 14, height: 32)
                .overlay(alignment: .topTrailing) {
                    Circle().fill(TH.alert).frame(width: 10, height: 10).offset(x: 3, y: -3)   // "needs you"
                }
        }
        .buttonStyle(PressStyle())
    }

    private func doneMark(_ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy))
            Text(text).font(OB.text(12.5))
        }
        .foregroundStyle(TH.sage)
    }

    private static func duration(from now: Date, to date: Date) -> String {
        let mins = max(1, Int(date.timeIntervalSince(now) / 60))
        return mins >= 60 ? "\(mins / 60)h \(mins % 60)m" : "\(mins)m"
    }
}

/// A thin XP / progress bar.
struct XPBar: View {
    let fraction: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(TH.off.opacity(0.55))
                Capsule().fill(TH.brown).frame(width: max(10, g.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 10)
        .animation(.easeOut(duration: 0.3), value: fraction)
    }
}

/// Your level: the number in a cream circle, with a honey ring showing how far into the level you are.
struct LevelBadge: View {
    let level: Int
    let fraction: Double
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(TH.card)
            Circle().stroke(TH.off.opacity(0.6), lineWidth: size * 0.09).padding(size * 0.045)
            Circle().trim(from: 0, to: min(max(fraction, 0.02), 1))
                .stroke(TH.honey, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(size * 0.045)
            VStack(spacing: -size * 0.06) {
                Text("LV").font(OB.title(size * 0.2)).foregroundStyle(TH.soft)
                Text("\(level)").font(OB.title(size * 0.38)).foregroundStyle(TH.brown)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(level)")
    }
}

/// "Level 5!": what just unlocked in the Shop, with a way there.
struct LevelUpCard: View {
    let level: Int
    var onShop: () -> Void
    var onClose: () -> Void

    var body: some View {
        let pieces = Progression.newPieces(at: level)
        VStack(spacing: 12) {
            LevelBadge(level: level, fraction: 1, size: 74)
            Text("Level \(level)!").font(OB.title(28)).foregroundStyle(TH.brown)
            Text(pieces.isEmpty ? "Keep going: badges and the task board have more XP for you."
                                : "\(pieces.count) new \(pieces.count == 1 ? "piece" : "pieces") in the Shop")
                .font(OB.text(15)).foregroundStyle(TH.soft)
                .multilineTextAlignment(.center)
            if !pieces.isEmpty {
                HStack(spacing: 8) {
                    ForEach(pieces.prefix(4), id: \.id) { def in
                        ItemSwatch(def: def)
                            .padding(6)
                            .frame(width: 58, height: 58)
                            .background(RoundedRectangle(cornerRadius: 14).fill(TH.panel))
                    }
                }
            }
            HStack(spacing: 10) {
                Button(action: onClose) {
                    Text("Later").font(OB.title(16)).foregroundStyle(TH.brown)
                        .padding(.horizontal, 18).frame(height: 44)
                }
                .buttonStyle(PressStyle())
                if !pieces.isEmpty {
                    Button(action: onShop) { THButtonLabel(title: "See them", size: 17, height: 44) }
                        .buttonStyle(PressStyle())
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 24).padding(.vertical, 22)
        .frame(maxWidth: 330)
        .thCard(radius: 28, line: 2.5)
        .rotationEffect(.degrees(-1.5))
    }
}

/// What the stars sign on the big deck shows: this week's stars, each with the star's face and name. Drawn to a
/// picture (HouseView.starsSignImage) and laid on the sign's blank paper in the room.
struct StarsSignPaper: View {
    struct Row {
        let title: String
        let count: Int
        let unit: String
        let name: String?
        let look: AvatarLook?
    }
    let rows: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: "star.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(TH.honey)
                Text("THIS WEEK").font(OB.title(12)).kerning(0.8).foregroundStyle(TH.soft)
            }
            .frame(maxWidth: .infinity)
            ForEach(rows.indices, id: \.self) { i in
                let row = rows[i]
                HStack(spacing: 6) {
                    Group {
                        if row.name != nil {
                            AvatarFace(look: row.look, size: i == 0 ? 36 : 26)
                        } else {
                            Image(systemName: "questionmark").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(TH.off)
                        }
                    }
                    .frame(width: i == 0 ? 36 : 26, height: i == 0 ? 36 : 26)
                    .background(Circle().fill(TH.panel))
                    .overlay(Circle().strokeBorder(TH.honey, lineWidth: 1.5))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row.title).font(OB.text(i == 0 ? 10.5 : 9.5)).foregroundStyle(TH.soft)
                        Text(row.name ?? "Nobody yet").font(OB.title(i == 0 ? 15 : 12.5)).foregroundStyle(TH.brown)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
        }
        .padding(10)
        .frame(width: 150, height: 165, alignment: .top)
    }
}

// MARK: - The stars board (moved here from StarsBoardView.swift, so there is no extra file to add)

/// The stars board (Rumik, 18 Nov): this week's stars live only here, on the sign standing on the big deck. Tap the
/// sign to open it. Each category shows its star with their face and name, plus your own number. No ranking: ties
/// share the star, and a house with one player compares this week with last week.
struct StarsBoardView: View {
    @EnvironmentObject var store: HouseStore
    var onClose: () -> Void

    @State private var lastWeek = false

    private var solo: Bool { (store.house?.members.count ?? 1) < 2 }
    private var week: String { lastWeek ? Progression.lastWeekKey() : Progression.weekKey() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !solo { weekChips.padding(.horizontal, 20).padding(.bottom, 10) }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(solo ? "Just you so far: this week against last week."
                              : "One star for whoever did the most. Ties share it. New stars every Monday morning.")
                        .font(OB.text(12.5)).foregroundStyle(TH.soft)
                        .padding(.leading, 2)
                    ForEach(StarCategory.all) { category in
                        if solo { soloRow(category) } else { starCard(category) }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 30)
            }
        }
        .foregroundStyle(TH.brown)
        .background(TH.panel.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "star.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(TH.honey)
            Text(solo ? "Your week" : "Stars of the week").font(OB.title(26))
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(TH.brown)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(TH.card))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 12)
    }

    private var weekChips: some View {
        HStack(spacing: 8) {
            ForEach([false, true], id: \.self) { last in
                let on = last == lastWeek
                Button {
                    Haptics.selection()
                    Sound.play("ui_tab")
                    withAnimation(.easeOut(duration: 0.2)) { lastWeek = last }
                } label: {
                    Text(last ? "Last week" : "This week").font(OB.title(14))
                        .foregroundStyle(on ? TH.butter : TH.brown)
                        .padding(.horizontal, 14).frame(height: 34)
                        .background(Capsule().fill(on ? TH.brown : TH.card))
                        .overlay(Capsule().strokeBorder(on ? .clear : TH.honey, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// One category: its star(s) with a big face and their name, then your own number.
    private func starCard(_ category: StarCategory) -> some View {
        let star = store.stars(category, week: week)
        let mine = store.tally(of: store.uid, week: week).count(category.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: category.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(TH.panel))
                Text(category.title).font(OB.title(16))
                Spacer()
                if mine > 0, !star.players.contains(store.uid) {
                    Text("You: \(mine) \(category.unit)").font(OB.text(12)).foregroundStyle(TH.soft)
                }
            }
            if star.players.isEmpty {
                Text("Nobody yet. Be the first!")
                    .font(OB.text(13)).foregroundStyle(TH.soft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(star.players, id: \.self) { player in starFace(player, count: star.count, unit: category.unit) }
                    }
                }
            }
        }
        .padding(14)
        .thCard(radius: 22)
    }

    /// The star: face in a honey ring with a little star, their name, and their number.
    private func starFace(_ player: String, count: Int, unit: String) -> some View {
        HStack(spacing: 10) {
            AvatarFace(look: store.displayLook(of: player), size: 52)
                .frame(width: 56, height: 56)
                .background(Circle().fill(TH.butter))
                .overlay(Circle().strokeBorder(TH.honey, lineWidth: 2.5))
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(TH.honey)
                        .padding(3)
                        .background(Circle().fill(TH.card))
                        .offset(x: 4, y: -4)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(name(player)).font(OB.title(17)).lineLimit(1)
                Text("\(count) \(unit)").font(OB.text(12.5)).foregroundStyle(TH.soft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func soloRow(_ category: StarCategory) -> some View {
        let now = store.tally(of: store.uid, week: Progression.weekKey()).count(category.id)
        let before = store.tally(of: store.uid, week: Progression.lastWeekKey()).count(category.id)
        return HStack(spacing: 12) {
            Image(systemName: category.symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 42, height: 42)
                .background(Circle().fill(TH.panel))
            Text(category.title).font(OB.title(15.5))
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(now) \(category.unit)").font(OB.title(14))
                Text("last week \(before)").font(OB.text(11.5)).foregroundStyle(TH.soft)
            }
        }
        .padding(.leading, 12).padding(.trailing, 14).padding(.vertical, 10)
        .thCard(radius: 20)
    }

    private func name(_ player: String) -> String {
        player == store.uid ? "You" : (store.house?.name(of: player) ?? "Player")
    }
}
