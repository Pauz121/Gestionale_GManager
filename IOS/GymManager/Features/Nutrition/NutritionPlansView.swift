import SwiftUI

@MainActor
final class NutritionPlansViewModel: ObservableObject {
    @Published var plans: [NutritionPlan] = []
    @Published var isLoading = false
    @Published var error: String?

    func load(clientID: UUID) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do { plans = try await GymManagerRepository.shared.nutritionPlans(clientID: clientID) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare i piani alimentari.").localizedDescription }
    }
}

struct NutritionPlansView: View {
    let client: Client
    @StateObject private var model = NutritionPlansViewModel()

    var body: some View {
        List {
            if model.isLoading && model.plans.isEmpty { GMLoadingView() }
            else if let error = model.error { GMErrorView(message: error) { Task { await model.load(clientID: client.id) } } }
            else if model.plans.isEmpty { GMEmptyState(symbol: "fork.knife", title: "Nessun piano", message: "I piani vengono creati dal gestionale Desktop.") }
            else {
                planSection("Piano attivo", rows: model.plans.filter { $0.status == "active" })
                planSection("Bozze", rows: model.plans.filter { $0.status == "draft" })
                planSection("Storico", rows: model.plans.filter { $0.status != "active" && $0.status != "draft" })
            }
        }
        .gmPageBackground()
        .refreshable { await model.load(clientID: client.id) }
        .task { await model.load(clientID: client.id) }
    }

    @ViewBuilder
    private func planSection(_ title: String, rows: [NutritionPlan]) -> some View {
        if !rows.isEmpty {
            Section(title) {
                ForEach(rows) { plan in
                    NavigationLink { NutritionDetailView(plan: plan) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text(plan.name).font(.headline); Spacer(); GMBadge(text: plan.status, tint: plan.status == "active" ? GMColors.success : GMColors.warning) }
                            Text(modeLabel(plan.scheduleMode)).font(.subheadline).foregroundStyle(.secondary)
                            if let notes = plan.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private func modeLabel(_ mode: String) -> String {
        switch mode.lowercased() {
        case "on_off", "on/off": "Giorni ON/OFF"
        case "reverse": "Reverse"
        case "carb_to_fat", "shift_carb_to_fat": "Shift carboidrati → grassi"
        case "fat_to_carb", "shift_fat_to_carb": "Shift grassi → carboidrati"
        default: "Standard"
        }
    }
}

@MainActor
private final class NutritionDetailViewModel: ObservableObject {
    @Published var tree: NutritionTree?
    @Published var isLoading = false
    @Published var error: String?
    func load(plan: NutritionPlan) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do { tree = try await GymManagerRepository.shared.nutritionTree(plan: plan) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile aprire il piano alimentare.").localizedDescription }
    }
}

private struct NutritionDetailView: View {
    let plan: NutritionPlan
    @StateObject private var model = NutritionDetailViewModel()
    @State private var selectedDayID: UUID?

    var body: some View {
        ScrollView {
            GMAsyncContent(value: model.tree, isLoading: model.isLoading, error: model.error) {
                Task { await model.load(plan: plan) }
            } content: { tree in
                VStack(spacing: GMSpacing.large) {
                    GMCard {
                        Text(tree.plan.name).font(GMTypography.sectionTitle)
                        if let notes = tree.plan.notes, !notes.isEmpty { Text(notes).foregroundStyle(.secondary).padding(.top, 5) }
                        macroGrid(tree.plan)
                    }
                    if let strategy = tree.strategy { strategyCard(strategy) }
                    if !tree.days.isEmpty {
                        Picker("Giorno", selection: Binding(get: { selectedDayID ?? tree.days.first?.id }, set: { selectedDayID = $0 })) {
                            ForEach(tree.days) { Text($0.day.name).tag($0.id as UUID?) }
                        }
                        .pickerStyle(.menu)
                        .padding(.horizontal)
                        if let day = tree.days.first(where: { $0.id == (selectedDayID ?? tree.days.first?.id) }) {
                            dayContent(day)
                        }
                    }
                }
                .padding(GMSpacing.large)
            } empty: {
                GMEmptyState(symbol: "fork.knife", title: "Piano vuoto", message: "Non sono presenti giornate.")
            }
        }
        .background(GMColors.canvas)
        .navigationTitle("Piano alimentare")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load(plan: plan) }
    }

    private func macroGrid(_ plan: NutritionPlan) -> some View {
        let kcal = plan.calculatedTargetKcal ?? plan.targetKcal
        return VStack(alignment: .leading, spacing: GMSpacing.small) {
            Divider().padding(.vertical, 4)
            HStack {
                macro("Kcal", kcal.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "—", GMColors.brand)
                macro("Proteine", plan.targetProteinG.map { GMFormat.quantity($0, unit: "g") } ?? "—", GMColors.brand)
            }
            HStack {
                macro("Carboidrati", plan.targetCarbohydratesG.map { GMFormat.quantity($0, unit: "g") } ?? "—", GMColors.warning)
                macro("Grassi", plan.targetFatG.map { GMFormat.quantity($0, unit: "g") } ?? "—", GMColors.ink)
            }
        }
    }

    private func macro(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.headline).foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(GMSpacing.small).background(tint.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func strategyCard(_ strategy: NutritionStrategy) -> some View {
        GMCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("STRATEGIA").font(.caption2.bold()).foregroundStyle(GMColors.brand)
                    Text(strategyLabel(strategy.strategyMode)).font(GMTypography.cardTitle)
                }
                Spacer()
                GMBadge(text: strategy.strategyMode, tint: GMColors.info)
            }
            if strategy.strategyMode == "on_off" {
                Divider().padding(.vertical, 6)
                Text("ON · P \(amount(strategy.onProteinG)) · C \(amount(strategy.onCarbohydratesG)) · G \(amount(strategy.onFatG))")
                Text("OFF · P \(amount(strategy.offProteinG)) · C \(amount(strategy.offCarbohydratesG)) · G \(amount(strategy.offFatG))")
            } else if strategy.strategyMode != "standard" {
                Divider().padding(.vertical, 6)
                Text("Aggiornamento ogni \(strategy.intervalDays) giorni per \(strategy.durationDays) giorni.")
                if strategy.carbohydrateStepG > 0 { Text("Passo carboidrati: \(GMFormat.quantity(strategy.carbohydrateStepG, unit: "g"))") }
                if strategy.fatStepG > 0 { Text("Passo grassi: \(GMFormat.quantity(strategy.fatStepG, unit: "g"))") }
            }
        }
    }

    private func strategyLabel(_ mode: String) -> String {
        switch mode {
        case "on_off": "Giorni ON/OFF"
        case "reverse": "Reverse"
        case "carb_to_fat": "Shift carboidrati → grassi"
        case "fat_to_carb": "Shift grassi → carboidrati"
        default: "Standard"
        }
    }

    private func amount(_ value: Double?) -> String { value.map { GMFormat.quantity($0, unit: "g") } ?? "—" }

    private func dayContent(_ detail: NutritionDayDetail) -> some View {
        VStack(spacing: GMSpacing.large) {
            GMCard {
                HStack {
                    VStack(alignment: .leading) { Text(detail.day.name).font(GMTypography.sectionTitle); if let notes = detail.day.notes { Text(notes).foregroundStyle(.secondary) } }
                    Spacer()
                    if detail.day.dayType.lowercased() == "on" || detail.day.dayType.lowercased() == "off" {
                        GMBadge(text: detail.day.dayType, tint: detail.day.dayType.lowercased() == "on" ? GMColors.success : GMColors.info)
                    }
                }
            }
            ForEach(detail.meals) { meal in
                GMCard {
                    Text(meal.meal.name).font(GMTypography.cardTitle)
                    if let notes = meal.meal.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary) }
                    Divider().padding(.vertical, 5)
                    if meal.items.isEmpty { Text("Nessun alimento").foregroundStyle(.secondary) }
                    ForEach(meal.items) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text(item.foodName).font(.subheadline.weight(.semibold)); Spacer(); Text(GMFormat.quantity(item.quantity, unit: item.unit)).font(.subheadline) }
                            HStack(spacing: GMSpacing.small) {
                                Text("\(item.caloriesKcal?.formatted(.number.precision(.fractionLength(0))) ?? "—") kcal")
                                Text("P \(item.proteinG?.formatted(.number.precision(.fractionLength(0...1))) ?? "—")")
                                Text("C \(item.carbohydratesG?.formatted(.number.precision(.fractionLength(0...1))) ?? "—")")
                                Text("G \(item.fatG?.formatted(.number.precision(.fractionLength(0...1))) ?? "—")")
                            }
                            .font(.caption).foregroundStyle(.secondary)
                            if let notes = item.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary) }
                        }
                        .padding(.vertical, 6)
                        if item.id != meal.items.last?.id { Divider() }
                    }
                }
            }
        }
    }
}
