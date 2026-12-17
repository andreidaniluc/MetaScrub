import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Root

struct RootView: View {
    @EnvironmentObject private var options: Options
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var ui: UIState

    var body: some View {
        ZStack {
            AppBackground()
            if let loadError = options.loadError {
                Text(loadError).foregroundColor(Theme.red).padding()
            } else {
                HStack(spacing: 0) {
                    SideRail()
                    Group {
                        switch ui.section {
                        case .scrub: ScrubScreen(onStart: start)
                        case .report: ReportScreen()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .sheet(item: $ui.review) { filter in
            ReviewSheet(filter: filter)
                .environmentObject(cleaner)
                .environmentObject(ui)
        }
        .alert("MetaScrub", isPresented: Binding(
            get: { cleaner.errorMessage != nil },
            set: { if !$0 { cleaner.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(cleaner.errorMessage ?? "")
        }
    }

    private func start() {
        guard let config = options.config else { return }
        if options.removeIDs.isEmpty {
            cleaner.errorMessage = "Pick at least one kind of metadata to remove."
            return
        }
        let base = options.outputFolder ?? options.chooseOutputFolder(suggested: cleaner.droppedParent)
        guard let base else { return }
        cleaner.start(config: config, removing: options.removeIDs, verify: options.verify, outputBase: base)
    }
}

// MARK: - Side rail

struct SideRail: View {
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var ui: UIState

    var body: some View {
        VStack(spacing: 18) {
            AppLogo(size: 44)
                .shadow(color: Theme.pink.opacity(0.4), radius: 10, x: 0, y: 4)
                .padding(.top, 46)
                .padding(.bottom, 10)

            RailButton(symbol: "sparkles", label: "Scrub", selected: ui.section == .scrub, badge: nil, dimmed: false) {
                ui.section = .scrub
            }
            RailButton(symbol: "chart.bar.doc.horizontal", label: "Report", selected: ui.section == .report,
                       badge: cleaner.problemCount > 0 ? cleaner.problemCount : nil, dimmed: !cleaner.hasResults) {
                ui.section = .report
            }
            Spacer()
        }
        .frame(width: 86)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.16))
    }
}

struct RailButton: View {
    let symbol: String
    let label: String
    let selected: Bool
    let badge: Int?
    let dimmed: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: symbol)
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: 48, height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(selected ? Color.white.opacity(0.18) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.white.opacity(selected ? 0.22 : 0), lineWidth: 1)
                        )
                    if let badge {
                        Text("\(badge)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Capsule().fill(Theme.amber))
                            .offset(x: 6, y: -5)
                    }
                }
                Text(label).font(.system(size: 10, weight: .medium))
            }
            .foregroundColor(selected ? .white : Theme.text2)
            .opacity(dimmed ? 0.45 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Scrub screen

struct ScrubScreen: View {
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text("MetaScrub")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.text2)
                .padding(.top, 14)
            HStack(alignment: .top, spacing: 22) {
                HeroCard(onStart: onStart)
                CategoryPanel()
                    .frame(width: 600)
            }
            .padding(.horizontal, 26)
            .padding(.top, 18)
            .padding(.bottom, 26)
        }
    }
}

// MARK: - Hero card (drop zone, ring, controls)

struct HeroCard: View {
    let onStart: () -> Void
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var options: Options
    @EnvironmentObject private var ui: UIState

    private var phase: Cleaner.Phase { cleaner.phase }
    private var showsRunDetails: Bool { phase == .running || phase == .finished || phase == .stopped }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ringArea
                .frame(maxWidth: .infinity)
                .frame(height: 320)

            Spacer(minLength: 16)
            headline
            controls
                .padding(.top, 20)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard(radius: 30, fill: Color.white.opacity(cleaner.dropTargeted ? 0.13 : 0.07))
        .onDrop(of: [UTType.fileURL], isTargeted: $cleaner.dropTargeted) { providers in
            guard !cleaner.isBusy else { return false }
            loadFileURLs(from: providers) { cleaner.load(urls: $0) }
            return true
        }
        .animation(.easeInOut(duration: 0.3), value: phase)
    }

    // Ring

    private var ringGradient: AngularGradient {
        cleaner.dropTargeted ? Theme.dropGradient : Theme.ringGradient
    }

    private var glowColor: Color {
        if cleaner.dropTargeted { return Theme.pink }
        if phase == .finished && cleaner.problemCount > 0 { return Theme.amber }
        if phase == .finished { return Theme.green }
        return Theme.cyan
    }

    private var ringArea: some View {
        HStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [glowColor.opacity(0.26), .clear], center: .center, startRadius: 30, endRadius: 210))
                    .frame(width: 400, height: 400)
                if showsRunDetails {
                    SegmentedRing(segments: segments, lineWidth: 26, spinning: phase == .running && !cleaner.isPaused)
                        .frame(width: 220, height: 220)
                } else {
                    ProgressRing(progress: 1, gradient: ringGradient, glow: glowColor,
                                 spinning: false, lineWidth: cleaner.dropTargeted ? 20 : 16)
                        .frame(width: 268, height: 268)
                }
                centerContent
                    .frame(width: showsRunDetails ? 170 : 220)
            }
            .frame(width: showsRunDetails ? 230 : 280)
            if showsRunDetails {
                RingLegend()
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
    }

    /// Ring segments weighted by file size, in the order clean, notes, failed, skipped.
    private var segments: [RingSegment] {
        let total = Double(max(1, cleaner.totalBytes))
        return [
            RingSegment(fraction: Double(cleaner.bytes(for: .clean)) / total, color: Theme.cyan),
            RingSegment(fraction: Double(cleaner.bytes(for: .notes)) / total, color: Theme.amber),
            RingSegment(fraction: Double(cleaner.bytes(for: .failed)) / total, color: Theme.red),
            RingSegment(fraction: Double(cleaner.bytes(for: .skipped)) / total, color: Theme.violet)
        ]
    }

    @ViewBuilder private var centerContent: some View {
        switch phase {
        case .idle:
            VStack(spacing: 10) {
                Image(systemName: cleaner.dropTargeted ? "tray.and.arrow.down.fill" : "tray.and.arrow.down")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(LinearGradient(colors: [.white, Theme.cyan], startPoint: .top, endPoint: .bottom))
                Text(cleaner.dropTargeted ? "Let go to load" : "Drop a folder")
                    .font(.system(size: 20, weight: .semibold))
                Text("or photos and videos")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.text2)
            }
        case .scanning:
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text("Looking for files…")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.text2)
            }
        case .ready:
            VStack(spacing: 8) {
                Image(systemName: "photo.stack.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(LinearGradient(colors: [.white, Theme.cyan], startPoint: .top, endPoint: .bottom))
                Text(sourceTitle)
                    .font(.system(size: 18, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text("\(Format.files(cleaner.items.count)) · \(Format.bytes(cleaner.totalBytes))")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.text2)
                HStack(spacing: 8) {
                    if cleaner.imageCount > 0 { TypeBadge(symbol: "photo", text: "\(cleaner.imageCount)") }
                    if cleaner.videoCount > 0 { TypeBadge(symbol: "film", text: "\(cleaner.videoCount)") }
                }
                .padding(.top, 2)
            }
        case .running:
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(Int((cleaner.progress * 100).rounded()))")
                        .font(.system(size: 50, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("%")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                }
                Text("of \(Format.bytes(cleaner.totalBytes)) scrubbed")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.text2)
                Text(cleaner.isPaused ? "Paused" : "Scrubbing")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(cleaner.isPaused ? Theme.amber : Theme.cyan)
                    .padding(.top, 2)
            }
        case .finished, .stopped:
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(cleaner.cleanCount)")
                        .font(.system(size: 50, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("clean")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                }
                Text("of \(Format.files(cleaner.items.count))")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.text2)
                Image(systemName: finishSymbol)
                    .font(.system(size: 16))
                    .foregroundColor(finishColor)
                    .padding(.top, 4)
            }
        }
    }

    private var sourceTitle: String {
        cleaner.sourceNames.count == 1 ? cleaner.sourceNames[0] : "\(cleaner.sourceNames.count) items"
    }

    private var finishSymbol: String {
        if phase == .stopped { return "stop.circle.fill" }
        return cleaner.problemCount > 0 ? "exclamationmark.triangle.fill" : "checkmark.seal.fill"
    }

    private var finishColor: Color {
        if phase == .stopped { return Theme.amber }
        if cleaner.count(.failed) > 0 { return Theme.red }
        return cleaner.problemCount > 0 ? Theme.amber : Theme.green
    }

    // Headline, styled like "Mac Health: Excellent"

    private var headline: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(headTitle)
                .font(.system(size: 26, weight: .semibold))
            Text(headAccent)
                .font(.system(size: 26, weight: .regular))
                .foregroundColor(headAccentColor)
            Group {
                if phase == .running {
                    TimelineView(.periodic(from: Date(), by: 1)) { _ in
                        Text(runningSubtitle)
                    }
                } else {
                    Text(headSubtitle)
                }
            }
            .font(.system(size: 13))
            .foregroundColor(Theme.text2)
            .padding(.top, 6)
        }
    }

    private var selectedCount: Int { options.removeIDs.count }

    private var headTitle: String {
        switch phase {
        case .idle: return "Metadata check:"
        case .scanning: return "Loading:"
        case .ready: return "Ready to scrub:"
        case .running: return cleaner.isPaused ? "Paused:" : "Scrubbing:"
        case .finished: return "Scrub complete:"
        case .stopped: return "Stopped:"
        }
    }

    private var headAccent: String {
        switch phase {
        case .idle: return "Waiting for files"
        case .scanning: return "Looking for files"
        case .ready: return selectedCount == 0 ? "Nothing selected" : "\(selectedCount) categories selected"
        case .running: return "\(cleaner.finishedCount) of \(cleaner.items.count) files"
        case .finished: return cleaner.problemCount > 0 ? "\(Format.files(cleaner.problemCount)) need a look" : "Everything clean"
        case .stopped: return "\(cleaner.finishedCount - cleaner.count(.skipped)) of \(cleaner.items.count) done"
        }
    }

    private var headAccentColor: Color {
        switch phase {
        case .ready: return selectedCount == 0 ? Theme.amber : Theme.pink
        case .running: return cleaner.isPaused ? Theme.amber : Theme.cyan
        case .finished: return cleaner.problemCount > 0 ? Theme.amber : Theme.green
        case .stopped: return Theme.amber
        default: return Theme.cyan
        }
    }

    private var outputName: String { cleaner.outputRoots.first?.lastPathComponent ?? "a new folder" }

    private var headSubtitle: String {
        switch phase {
        case .idle: return "Drop a folder of photos or videos. Nothing changes until you press Start, and your originals stay untouched."
        case .scanning: return "Counting photos and videos."
        case .ready:
            if let base = options.outputFolder {
                return "Copies go to “\(sourceTitle) clean” inside “\(base.lastPathComponent)”. Pick what to remove on the right, then press Start."
            }
            return "Pick what to remove on the right, then press Start. You'll choose where the copies go."
        case .running: return ""
        case .finished: return "Copies are in “\(outputName)”. Open the report to see every file."
        case .stopped: return "Files after the stop weren't copied. The report lists them as skipped."
        }
    }

    private var runningSubtitle: String {
        if cleaner.isPaused { return "Files already in progress finish first. Press Resume to continue." }
        var text = "\(Format.duration(cleaner.elapsed)) elapsed"
        if let remaining = cleaner.remaining { text += " · about \(Format.duration(remaining)) left" }
        return text
    }

    // Controls

    @ViewBuilder private var controls: some View {
        HStack(spacing: 12) {
            switch phase {
            case .idle:
                Button {
                    if let urls = chooseItems() { cleaner.load(urls: urls) }
                } label: {
                    Label("Choose Folder…", systemImage: "folder")
                }
                .buttonStyle(PillButtonStyle(kind: .primary, large: true))
            case .scanning:
                EmptyView()
            case .ready:
                Button(action: onStart) {
                    Label("Start", systemImage: "play.fill")
                }
                .buttonStyle(PillButtonStyle(kind: .primary, large: true))
                .keyboardShortcut(.return, modifiers: [])
                Button {
                    options.chooseOutputFolder(suggested: cleaner.droppedParent)
                } label: {
                    Label(options.outputFolder.map { "Save to: \(Format.short($0.lastPathComponent, 16))" } ?? "Save To…", systemImage: "folder")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .help("Choose where the cleaned copies are saved")
                Button {
                    cleaner.clear()
                } label: {
                    Label("Clear", systemImage: "xmark")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
            case .running:
                Button {
                    if cleaner.isPaused { cleaner.resume() } else { cleaner.pause() }
                } label: {
                    Image(systemName: cleaner.isPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(RoundButtonStyle(tint: cleaner.isPaused ? Theme.cyan : .white))
                .help(cleaner.isPaused ? "Resume" : "Pause")
                Button {
                    cleaner.stop()
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(RoundButtonStyle(tint: Theme.red))
                .help("Stop")
                Text(cleaner.isPaused ? "Resume or stop" : "Pause or stop")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.text3)
                    .padding(.leading, 4)
            case .finished, .stopped:
                Button {
                    ui.section = .report
                } label: {
                    Label("View Report", systemImage: "chart.bar.doc.horizontal")
                }
                .buttonStyle(PillButtonStyle(kind: .primary))
                Button {
                    cleaner.revealOutput()
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                Button {
                    cleaner.clear()
                } label: {
                    Label("New Scrub", systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
            }
        }
    }
}

struct ProgressRing: View {
    let progress: Double
    let gradient: AngularGradient
    let glow: Color
    let spinning: Bool
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(max(0.002, min(1, progress))))
                .stroke(gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: glow.opacity(0.65), radius: 18)
                .animation(.easeInOut(duration: 0.5), value: progress)
            if spinning {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    Circle()
                        .trim(from: 0, to: 0.07)
                        .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 3) * 120))
                        .padding(lineWidth + 12)
                }
            }
        }
    }
}

struct RingSegment {
    let fraction: Double
    let color: Color
}

/// A thick donut split by result, with small gaps between segments (after CleanMyMac's Memory ring).
struct SegmentedRing: View {
    let segments: [RingSegment]
    let lineWidth: CGFloat
    let spinning: Bool
    private let gap = 0.008

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.06))
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: lineWidth)
            ForEach(0..<segments.count, id: \.self) { index in
                let start = segments[..<index].reduce(0.0) { $0 + $1.fraction }
                let end = min(1, start + segments[index].fraction)
                if end - start > gap {
                    Circle()
                        .trim(from: CGFloat(start + gap / 2), to: CGFloat(end - gap / 2))
                        .stroke(segments[index].color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: segments[index].color.opacity(0.45), radius: 12)
                }
            }
            if spinning {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    Circle()
                        .trim(from: 0, to: 0.06)
                        .stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 3) * 120))
                        .padding(lineWidth / 2 + 12)
                }
            }
        }
        .padding(lineWidth / 2)
        .animation(.easeInOut(duration: 0.5), value: segments.map(\.fraction))
    }
}

/// The ring's legend. Each row opens the list of those files.
struct RingLegend: View {
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var ui: UIState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            row(.clean, color: Theme.cyan)
            row(.notes, color: Theme.amber)
            row(.failed, color: Theme.red)
            if cleaner.count(.skipped) > 0 {
                row(.skipped, color: Theme.violet)
            }
            let waiting = cleaner.items.count - cleaner.finishedCount
            if cleaner.phase == .running && waiting > 0 {
                HStack(alignment: .top, spacing: 10) {
                    Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 2).frame(width: 12, height: 12).padding(.top, 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Waiting").foregroundColor(Theme.text2).font(.system(size: 13))
                        Text(Format.files(waiting)).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                    }
                }
            }
        }
        .frame(width: 140, alignment: .leading)
    }

    private func row(_ filter: ReviewFilter, color: Color) -> some View {
        let count = cleaner.items.filter { filter.matches($0.status) }.count
        return Button {
            ui.review = filter
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Circle().fill(color).frame(width: 12, height: 12).padding(.top, 3)
                    .shadow(color: color.opacity(0.6), radius: 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(filter.title).foregroundColor(Theme.text2).font(.system(size: 13))
                    Text(Format.files(count)).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Theme.text3)
                    .padding(.top, 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Show the \(filter.title.lowercased()) files")
    }
}

struct TypeBadge: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            Text(text).monospacedDigit()
        }
        .font(.system(size: 11, weight: .semibold))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.12)))
    }
}

// MARK: - Category buttons

struct CategoryPanel: View {
    @EnvironmentObject private var options: Options
    @EnvironmentObject private var cleaner: Cleaner

    var body: some View {
        let categories = options.config?.categories ?? []
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("What to remove")
                        .font(.system(size: 18, weight: .semibold))
                    Text("\(options.removeIDs.count) of \(categories.count) selected")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.text2)
                }
                Spacer()
                HStack(spacing: 6) {
                    SmallChipButton(title: "Defaults") { options.restoreDefaults() }
                    SmallChipButton(title: "All") { options.selectAll() }
                    SmallChipButton(title: "None") { options.selectNone() }
                }
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                        ForEach(Array(stride(from: 0, to: categories.count, by: 2)), id: \.self) { start in
                            GridRow {
                                ForEach(categories[start..<min(start + 2, categories.count)]) { category in
                                    ToggleTile(symbol: category.symbol, title: category.title, detail: category.detail,
                                               selected: options.removeIDs.contains(category.id), gradient: Theme.accentGradient) {
                                        options.toggle(category.id)
                                    }
                                }
                                if start + 1 >= categories.count {
                                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                                }
                            }
                        }
                    }

                    Text("Safety")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.text2)
                        .padding(.top, 4)
                    ToggleTile(symbol: "checkmark.shield.fill", title: "Verify pixels and sound",
                               detail: "Compares the image or video data before and after. A copy whose data changed is thrown away. Slower on very large files.",
                               selected: options.verify,
                               gradient: LinearGradient(colors: [Theme.cyan, Theme.blue], startPoint: .leading, endPoint: .trailing)) {
                        options.verify.toggle()
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .padding(22)
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard(radius: 30)
        .disabled(cleaner.isBusy)
        .opacity(cleaner.isBusy ? 0.5 : 1)
        .animation(.easeInOut(duration: 0.2), value: options.removeIDs)
    }
}

/// One category as a button: frosted when off, filled with color and a check when on.
/// Shows the full description, so you can read exactly what gets removed.
struct ToggleTile: View {
    let symbol: String
    let title: String
    let detail: String
    let selected: Bool
    let gradient: LinearGradient
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(selected ? 0.24 : 0.09))
                        )
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundColor(selected ? .white : Color.white.opacity(0.3))
                }
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundColor(selected ? Color.white.opacity(0.9) : Theme.text2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundColor(.white)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(selected ? AnyShapeStyle(gradient) : AnyShapeStyle(Color.white.opacity(0.06)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(selected ? 0.28 : 0.12), lineWidth: 1)
            )
            .shadow(color: selected ? Theme.pink.opacity(0.25) : .clear, radius: 10, x: 0, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct SmallChipButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Report screen

struct ReportScreen: View {
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var ui: UIState

    var body: some View {
        VStack(spacing: 0) {
            Text("Report")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.text2)
                .padding(.top, 14)
            if cleaner.hasResults {
                content
            } else {
                emptyState
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 56, weight: .light))
                .foregroundColor(Theme.text2)
            Text("No report yet")
                .font(.system(size: 22, weight: .semibold))
            Text("Run a scrub and every file's result shows up here.")
                .foregroundColor(Theme.text2)
            Button {
                ui.section = .scrub
            } label: {
                Label("Go to Scrub", systemImage: "sparkles")
            }
            .buttonStyle(PillButtonStyle(kind: .primary, large: true))
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var notes: Int { cleaner.count(.warning) }
    private var failed: Int { cleaner.count(.failed) }
    private var skipped: Int { cleaner.count(.skipped) }

    private var headline: String {
        if cleaner.phase == .running { return "Scrub in progress." }
        if cleaner.problemCount == 0 { return "Everything came out clean." }
        return "\(Format.files(cleaner.problemCount)) need a look."
    }

    private var subline: String {
        if cleaner.problemCount == 0 { return "Every copy was written without notes. Open any card to see the files." }
        return "Review the notes and failures below, or open the copies in Finder."
    }

    private var content: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Text(headline)
                        .font(.system(size: 30, weight: .bold))
                    Text(subline)
                        .font(.system(size: 15))
                        .foregroundColor(Theme.text2)
                    if cleaner.problemCount > 0 {
                        Button {
                            ui.review = failed > 0 ? .failed : .notes
                        } label: {
                            Text(failed > 0 ? "Review Failed Files" : "Review Files with Notes")
                        }
                        .buttonStyle(PillButtonStyle(kind: .secondary))
                        .padding(.top, 6)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.top, 26)

                HStack(alignment: .top, spacing: 18) {
                    CleanCard()
                        .frame(maxWidth: 380)
                    VStack(spacing: 18) {
                        ReportCard(filter: .notes, count: notes, title: "With Notes",
                                   text: "The copy exists, but something needs a look. Layered PSD and TIFF files land here, because data inside Photoshop layers isn't touched.")
                        HStack(alignment: .top, spacing: 18) {
                            ReportCard(filter: .failed, count: failed, title: "Failed",
                                       text: "No copy was written. The list says why.")
                            if skipped > 0 {
                                ReportCard(filter: .skipped, count: skipped, title: "Skipped",
                                           text: "You stopped the run before these files.")
                            } else {
                                RunDetailsCard()
                            }
                        }
                    }
                }
                if skipped > 0 { RunDetailsCard() }
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 30)
        }
    }
}

struct CleanCard: View {
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var ui: UIState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(cleaner.cleanCount) Clean")
                .font(.system(size: 22, weight: .semibold))
            Text(cleaner.count(.verified) > 0 ? "Copies written, pixels and sound checked." : "Copies written without notes.")
                .font(.system(size: 13))
                .foregroundColor(Theme.text2)
            Spacer(minLength: 24)
            HStack(spacing: 26) {
                Spacer()
                Image(systemName: "photo.fill")
                    .font(.system(size: 30))
                    .foregroundColor(Theme.cyan.opacity(0.85))
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 86))
                    .foregroundStyle(LinearGradient(colors: [Theme.green, Theme.cyan], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Theme.green.opacity(0.55), radius: 22)
                Image(systemName: "film.fill")
                    .font(.system(size: 30))
                    .foregroundColor(Theme.pink.opacity(0.85))
                Spacer()
            }
            Spacer(minLength: 24)
            HStack(spacing: 10) {
                Spacer()
                Button("Review") { ui.review = .clean }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                Button("Show in Finder") { cleaner.revealOutput() }
                    .buttonStyle(PillButtonStyle(kind: .primary))
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 360, alignment: .topLeading)
        .glassCard(radius: 26, fill: Theme.green.opacity(0.08))
    }
}

struct ReportCard: View {
    let filter: ReviewFilter
    let count: Int
    let title: String
    let text: String
    @EnvironmentObject private var ui: UIState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(count) \(title)")
                        .font(.system(size: 20, weight: .semibold))
                    Text(text)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Image(systemName: filter.symbol)
                    .font(.system(size: 24))
                    .foregroundColor(filter.color)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(filter.color.opacity(0.16)))
            }
            Spacer(minLength: 16)
            HStack {
                Spacer()
                if count > 0 {
                    Button("Review") { ui.review = filter }
                        .buttonStyle(PillButtonStyle(kind: .secondary))
                } else {
                    Text("Nothing here")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.text3)
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .glassCard(radius: 26, fill: filter.color.opacity(count > 0 ? 0.10 : 0.04))
    }
}

struct RunDetailsCard: View {
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var ui: UIState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Run details")
                .font(.system(size: 20, weight: .semibold))
            VStack(alignment: .leading, spacing: 8) {
                DetailRow(symbol: "photo", text: "\(cleaner.imageCount) photos")
                DetailRow(symbol: "film", text: "\(cleaner.videoCount) videos")
                DetailRow(symbol: "internaldrive", text: Format.bytes(cleaner.totalBytes))
                DetailRow(symbol: "timer", text: Format.duration(cleaner.elapsed))
            }
            Spacer(minLength: 8)
            HStack {
                Spacer()
                Button {
                    cleaner.reload()
                    ui.section = .scrub
                } label: {
                    Label("Run Again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .help("Load the same files again, for example with other categories")
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .glassCard(radius: 26)
    }
}

struct DetailRow: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .frame(width: 18)
                .foregroundColor(Theme.cyan)
            Text(text)
                .monospacedDigit()
        }
        .font(.system(size: 13))
    }
}

// MARK: - Review sheet

struct ReviewSheet: View {
    let filter: ReviewFilter
    @EnvironmentObject private var cleaner: Cleaner
    @EnvironmentObject private var ui: UIState

    private var rows: [Cleaner.Item] { cleaner.items.filter { filter.matches($0.status) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: filter.symbol)
                    .font(.system(size: 22))
                    .foregroundColor(filter.color)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(filter.color.opacity(0.16)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(filter.title)
                        .font(.system(size: 20, weight: .semibold))
                    Text(Format.files(rows.count))
                        .font(.system(size: 12))
                        .foregroundColor(Theme.text2)
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach([ReviewFilter.clean, .notes, .failed, .skipped], id: \.self) { other in
                        Button {
                            ui.review = other
                        } label: {
                            Image(systemName: other.symbol)
                                .foregroundColor(other == filter ? .white : other.color)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(other == filter ? other.color.opacity(0.7) : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .help(other.title)
                    }
                }
                Button("Done") { ui.review = nil }
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                    .padding(.leading, 8)
            }
            .padding(20)

            Rectangle().fill(Theme.cardStroke).frame(height: 1)

            if rows.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.system(size: 40, weight: .light))
                        .foregroundColor(Theme.text3)
                    Text("Nothing here")
                        .foregroundColor(Theme.text2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(rows) { item in
                            ReviewRow(item: item)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(AppBackground())
        .preferredColorScheme(.dark)
    }
}

struct ReviewRow: View {
    let item: Cleaner.Item
    @EnvironmentObject private var cleaner: Cleaner

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.isVideo ? "film" : "photo")
                .font(.system(size: 15))
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.09)))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let note = item.note {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundColor(item.status.color)
                        .lineLimit(3)
                }
                Text(Format.bytes(item.bytes))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.text3)
            }
            Spacer(minLength: 12)
            Button("Original") { cleaner.reveal([item.source]) }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .help("Show the original in Finder")
            if let copy = item.destination, FileManager.default.fileExists(atPath: copy.path) {
                Button("Copy") { cleaner.reveal([copy]) }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                    .help("Show the cleaned copy in Finder")
            }
        }
        .padding(12)
        .glassCard(radius: 14)
    }
}

extension Cleaner.Status {
    var color: Color {
        switch self {
        case .verified, .done: return Theme.green
        case .warning: return Theme.amber
        case .failed: return Theme.red
        case .skipped, .waiting: return Theme.text2
        case .working: return Theme.cyan
        }
    }
}

// MARK: - Helpers

func chooseItems() -> [URL]? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = true
    panel.prompt = "Load"
    panel.message = "Choose folders, photos or videos to clean"
    return panel.runModal() == .OK ? panel.urls : nil
}

func loadFileURLs(from providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
    let group = DispatchGroup()
    let lock = NSLock()
    var urls: [URL] = []
    for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            defer { group.leave() }
            var url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                url = direct
            }
            if let url {
                lock.lock()
                urls.append(url)
                lock.unlock()
            }
        }
    }
    group.notify(queue: .main) {
        if !urls.isEmpty { completion(urls) }
    }
}
