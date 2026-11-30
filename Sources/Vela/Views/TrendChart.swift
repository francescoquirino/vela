import SwiftUI
import Charts
import AppKit

struct TrendPoint: Identifiable, Equatable {
    let id: Int
    let date: Date
    let value: Double
    var secondary: Double? = nil
}

/// Line chart with a gradient area and hover read-out.
/// The X axis uses the point index, so nights and weekends don't leave gaps.
struct TrendChart: View {
    let points: [TrendPoint]
    let color: Color
    var baseline: Double? = nil
    var showsSecondary = false
    var axisDate: (Date) -> String
    var hoverDate: (Date) -> String
    var valueText: (Double) -> String
    var axisValue: (Double) -> String = { Fmt.axis($0) }
    var secondaryText: ((TrendPoint) -> String?)? = nil

    @State private var hoverIndex: Int?

    var body: some View {
        if points.count < 2 {
            Text("Not enough data for the chart")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            chart
        }
    }

    private var domain: ClosedRange<Double> {
        var lo = points.map(\.value).min() ?? 0
        var hi = points.map(\.value).max() ?? 1
        if showsSecondary {
            for p in points { if let s = p.secondary { lo = min(lo, s); hi = max(hi, s) } }
        }
        if let baseline { lo = min(lo, baseline); hi = max(hi, baseline) }
        let span = hi - lo
        let pad = span > 0 ? span * 0.12 : max(abs(hi) * 0.01, 1)
        return (lo - pad)...(hi + pad)
    }

    private var ticks: [Int] {
        let n = points.count
        return (0..<4).map { Int((Double($0) + 0.5) / 4 * Double(n - 1)) }
    }

    private var chart: some View {
        let d = domain
        let hovered = hoverIndex.flatMap { points.indices.contains($0) ? points[$0] : nil }

        return Chart {
            ForEach(points) { p in
                AreaMark(
                    x: .value("Index", p.id),
                    yStart: .value("Base", d.lowerBound),
                    yEnd: .value("Value", p.value)
                )
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.24), color.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)

                LineMark(x: .value("Index", p.id), y: .value("Value", p.value), series: .value("Series", "value"))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }

            if showsSecondary {
                ForEach(points) { p in
                    if let s = p.secondary {
                        LineMark(x: .value("Index", p.id), y: .value("Invested", s), series: .value("Series", "invested"))
                            .foregroundStyle(Color.secondary.opacity(0.8))
                            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [3, 4]))
                            .interpolationMethod(.stepEnd)
                    }
                }
            }

            if let baseline {
                RuleMark(y: .value("Previous close", baseline))
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
            }

            if let h = hovered {
                RuleMark(x: .value("Index", h.id))
                    .foregroundStyle(Color.primary.opacity(0.2))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                PointMark(x: .value("Index", h.id), y: .value("Value", h.value))
                    .symbol {
                        Circle()
                            .fill(color)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2))
                    }
            }
        }
        .onChange(of: points) { hoverIndex = nil }
        .chartXScale(domain: 0...(points.count - 1))
        .chartYScale(domain: d)
        .chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisValueLabel {
                    if let i = value.as(Int.self), points.indices.contains(i) {
                        Text(axisDate(points[i].date))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                AxisValueLabel {
                    if let v = value.as(Double.self) { Text(axisValue(v)) }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                guard let plot = proxy.plotFrame else { return }
                                let x = location.x - geo[plot].origin.x
                                if let v = proxy.value(atX: x, as: Double.self) {
                                    hoverIndex = min(max(Int(v.rounded()), 0), points.count - 1)
                                }
                            case .ended:
                                hoverIndex = nil
                            }
                        }

                    if let h = hovered, let plot = proxy.plotFrame, let px = proxy.position(forX: h.id) {
                        let frame = geo[plot]
                        let width: CGFloat = 176
                        let x = min(max(frame.minX + px - width / 2, frame.minX), frame.maxX - width)
                        tooltip(for: h)
                            .frame(width: width, alignment: .leading)
                            .offset(x: x, y: frame.minY + 2)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private func tooltip(for p: TrendPoint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(valueText(p.value))
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
            if let extra = secondaryText?(p) {
                Text(extra).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(hoverDate(p.date)).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.hairline))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
    }
}
