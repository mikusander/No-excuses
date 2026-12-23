import SwiftUI

/// Card riutilizzabile e uniforme per le righe scheda in `SchedeListView` e `SelectWorkoutView`.
struct SchedaRowCard<Trailing: View>: View {
    let scheda: Scheda
    var orderBadgeNumber: Int? = nil
    var isActive: Bool = false
    var folderName: String? = nil
    var lastExecutionDate: Date? = nil
    let onTap: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.light()
                onTap()
            } label: {
                HStack(spacing: 12) {
                    if let orderBadgeNumber {
                        Text("#\(orderBadgeNumber)")
                            .font(.caption.monospacedDigit().weight(.black))
                            .foregroundStyle(AppTheme.accent)
                            .frame(width: 40, height: 40)
                            .background(
                                AppTheme.accent.opacity(0.15),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(AppTheme.accent.opacity(0.15))
                                .frame(width: 44, height: 44)
                            Image(systemName: "dumbbell.fill")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(scheda.nome)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            if isActive {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(AppTheme.accent)
                                        .frame(width: 6, height: 6)
                                    Text("In corso")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(AppTheme.accent)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AppTheme.accent.opacity(0.15), in: Capsule())
                            }
                        }

                        HStack(spacing: 6) {
                            Text("\(scheda.exercises.count) esercizi")
                            if !scheda.estimatedDurationLabel.isEmpty {
                                Text("· \(scheda.estimatedDurationLabel)")
                                    .foregroundStyle(AppTheme.accentLight.opacity(0.9))
                            }
                            if let folderName {
                                Text("·")
                                Label(folderName, systemImage: "folder.fill")
                                    .labelStyle(.titleAndIcon)
                                    .foregroundStyle(AppTheme.accentLight)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)

                        if let lastExecutionDate {
                            Text("Ultima: \(Self.formatLastExecution(lastExecutionDate))")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(AppTheme.subtleText.opacity(0.85))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .pressScaleButtonStyle(scale: 0.985)

            trailing()
        }
        .padding(14)
        .fitnessCard(
            cornerRadius: 20,
            borderColor: isActive ? AppTheme.accent.opacity(0.45) : AppTheme.cardBorder
        )
    }

    static func formatLastExecution(_ date: Date, relativeTo now: Date = Date()) -> String {
        let cal = Calendar.current
        if cal.isDate(date, inSameDayAs: now) {
            return "Oggi"
        }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now),
            cal.isDate(date, inSameDayAs: yesterday)
        {
            return "Ieri"
        }
        let startFrom = cal.startOfDay(for: date)
        let startNow = cal.startOfDay(for: now)
        if let days = cal.dateComponents([.day], from: startFrom, to: startNow).day, days > 1 && days <= 14 {
            return "\(days) gg fa"
        }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "it_IT")))
    }
}

extension SchedaRowCard where Trailing == EmptyView {
    init(
        scheda: Scheda,
        orderBadgeNumber: Int? = nil,
        isActive: Bool = false,
        folderName: String? = nil,
        lastExecutionDate: Date? = nil,
        onTap: @escaping () -> Void
    ) {
        self.init(
            scheda: scheda,
            orderBadgeNumber: orderBadgeNumber,
            isActive: isActive,
            folderName: folderName,
            lastExecutionDate: lastExecutionDate,
            onTap: onTap,
            trailing: { EmptyView() }
        )
    }
}
