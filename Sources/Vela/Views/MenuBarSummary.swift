import SwiftUI
import AppKit

struct MenuBarLabel: View {
    let store: PortfolioStore

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "sailboat.fill")
            if !store.positions.isEmpty {
                Text(Fmt.pct(store.summary.dayChangePct, decimals: 1)).monospacedDigit()
            }
        }
    }
}

/// Quick summary from the menu bar.
struct MenuBarSummary: View {
    @Environment(PortfolioStore.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = store.summary
        let movers = Array(store.positions.sorted { abs($0.dayChangePct) > abs($1.dayChangePct) }.prefix(4))

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 22, height: 22)
                Text("Vela").font(.headline)
                Spacer()
                if let updated = store.lastUpdated {
                    Text("at \(Fmt.time(updated))").font(.caption).foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(Fmt.eur(s.value))
                    .font(.system(size: 28, weight: .semibold))
                    .tracking(-0.5)
                    .monospacedDigit()
                HStack(spacing: 18) {
                    figure("Today", s.dayChange, s.dayChangePct)
                    figure("Total", s.gain, s.gainPct)
                }
            }

            if store.positions.isEmpty {
                Text("Add your stocks to see today's summary here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !movers.isEmpty {
                Divider()
                Text("Today's biggest movers").font(.caption).foregroundStyle(.secondary)
                VStack(spacing: 8) {
                    ForEach(movers) { p in
                        HStack(spacing: 8) {
                            TickerBadge(symbol: p.symbol, name: p.name, size: 20)
                            Text(p.name).lineLimit(1)
                            Spacer()
                            Text(Fmt.pct(p.dayChangePct))
                                .monospacedDigit()
                                .fontWeight(.medium)
                                .foregroundStyle(Color.trend(p.dayChangePct))
                        }
                        .font(.callout)
                    }
                }
            }

            Divider()

            HStack {
                Button("Open Vela") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                Spacer()
                Button { Task { await store.refresh(force: true) } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(store.isLoading)
                .help("Refresh")
                Button { NSApp.terminate(nil) } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.borderless)
                .help("Quit Vela")
            }
        }
        .padding(16)
        .frame(width: 300)
    }

    private func figure(_ title: String, _ amount: Double, _ pct: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text("\(Fmt.signedEUR(amount))  \(Fmt.pct(pct, decimals: 1))")
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.trend(amount))
        }
    }
}
