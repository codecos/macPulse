import SwiftUI

struct FanCardView: View {
    let fans: FanStats

    private var primaryFraction: Double {
        fans.fans.compactMap { $0.speedFraction }.max() ?? 0
    }

    private var isPassive: Bool {
        fans.status == FanSampler.passiveStatus
    }

    private var badgeColor: Color {
        isPassive ? .secondary : Theme.usageColor(primaryFraction)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "fanblades.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(badgeColor)
                Text("风扇")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                if fans.isAvailable {
                    StatusBadge(text: fans.status, color: badgeColor)
                }
            }
            .frame(height: 18)

            if fans.isAvailable, !fans.fans.isEmpty {
                if fans.fans.count == 1 {
                    singleFanLayout(fans.fans[0])
                } else {
                    multiFanLayout(Array(fans.fans.prefix(2)))
                }
            } else {
                unavailableLayout
            }
        }
    }

    private func singleFanLayout(_ fan: FanInfo) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 2)
            FanGaugeView(fan: fan, compact: false)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Text(fanSummary(fan))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
            }
            .frame(height: 14)
        }
    }

    private func multiFanLayout(_ list: [FanInfo]) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 2)
            HStack(alignment: .top, spacing: 6) {
                ForEach(list) { fan in
                    VStack(spacing: 2) {
                        FanGaugeView(fan: fan, compact: true)
                        Text("\(fan.name) · \(fan.mode)")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Text(targetSummary(list))
                    .font(.system(size: 9.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(Int((primaryFraction * 100).rounded()))%")
                    .font(.system(size: 9.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .frame(height: 14)
        }
    }

    private var unavailableLayout: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            Image(systemName: "fanblades")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(.tertiary)
            Text(fans.note ?? "风扇数据不可用")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if fans.status != "不可用" {
                Text(fans.status)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func fanSummary(_ fan: FanInfo) -> String {
        if let target = fan.targetRPM {
            return "\(fan.mode) · 目标 \(Int(target.rounded()))"
        }
        return fan.mode
    }

    private func targetSummary(_ list: [FanInfo]) -> String {
        let values = list.compactMap { $0.targetRPM?.rounded() }.map { String(format: "%.0f", $0) }
        if values.isEmpty { return list.first?.mode ?? "" }
        return "目标 \(values.joined(separator: " / "))"
    }
}

struct FanGaugeView: View {
    let fan: FanInfo
    var compact: Bool = false

    var body: some View {
        let fraction = min(1, max(0, fan.speedFraction ?? 0))
        let color = Theme.usageColor(fraction)
        let diameter: CGFloat = compact ? 86 : 166
        let lineWidth: CGFloat = compact ? 6 : 9
        // 描边以路径为中心向两侧扩展 lineWidth/2，必须内缩同样的距离再裁剪，
        // 否则半圆的顶部与左右两端会被切平。
        let strokeInset = lineWidth / 2 + 1
        let visibleHeight = diameter / 2 + lineWidth / 2 + 2
        VStack(spacing: compact ? 0 : 2) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.5)
                    .stroke(Color.primary.opacity(0.08), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(180))
                    .padding(strokeInset)
                Circle()
                    .trim(from: 0, to: fraction <= 0.004 ? 0 : 0.5 * max(0.012, fraction))
                    .stroke(
                        LinearGradient(colors: [color.opacity(0.55), color], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(180))
                    .padding(strokeInset)
                VStack(spacing: compact ? -1 : 0) {
                    Text(fan.currentRPM.map { String(format: "%.0f", $0) } ?? "--")
                        .font(.system(size: compact ? 16 : 27, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("RPM")
                        .font(.system(size: compact ? 7 : 8.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                }
                .offset(y: compact ? -11 : -17)
            }
            .frame(width: diameter, height: diameter)
            .frame(width: diameter, height: visibleHeight, alignment: .top)
            .clipped()

            if !compact {
                HStack {
                    Text("\(Int(FanSampler.scaleMinRPM))")
                    Spacer()
                    Text("\(Int(FanSampler.scaleMaxRPM))")
                }
                .font(.system(size: 9.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .frame(width: diameter + 8)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
