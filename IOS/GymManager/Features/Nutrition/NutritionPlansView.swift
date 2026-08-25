import SwiftUI

@MainActor
final class NutritionPlansViewModel: ObservableObject {
    @Published var plans: [NutritionPlan] = []
    @Published var isLoading = false
    @Published var error: String?

    func load(clientID: UUID) async {
        isLoading = true; error = nil
        defer { isLoading = false }
        do { plans = try await GymManagerRepository.shared.nutritionPlans(clientID: clientID) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare i piani alimentari.").localizedDescription }
    }
}

struct NutritionPlansView: View {
    let client: Client
    @StateObject private var model = NutritionPlansViewModel()
    @State private var bucket: ClientPlanBucket = .active
    @State private var selectedPlanID: UUID?

    private var visiblePlans: [NutritionPlan] { model.plans.filter { bucket.includes(status: $0.status) } }
    private var selectedPlan: NutritionPlan? { visiblePlans.first { $0.id == selectedPlanID } ?? visiblePlans.first }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Archivio nutrizione", selection: $bucket) {
                ForEach(ClientPlanBucket.allCases) { item in
                    Text("\(item.rawValue) \(count(for: item))").tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, GMSpacing.large)
            .padding(.vertical, GMSpacing.medium)

            Group {
                if model.isLoading && model.plans.isEmpty { GMLoadingView() }
                else if let error = model.error, model.plans.isEmpty { GMErrorView(message: error) { reload() } }
                else if let plan = selectedPlan {
                    ScrollView {
                        VStack(spacing: GMSpacing.large) {
                            if visiblePlans.count > 1 { planSelector }
                            NutritionDocumentLoader(plan: plan).id(plan.id)
                        }
                        .padding(.horizontal, GMSpacing.medium)
                        .padding(.bottom, GMSpacing.xLarge)
                    }
                    .refreshable { await model.load(clientID: client.id) }
                } else {
                    GMEmptyState(
                        symbol: bucket == .active ? "fork.knife" : "archivebox",
                        title: emptyTitle,
                        message: "I piani vengono creati e assegnati dal gestionale Desktop."
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(GMColors.canvas)
        .task { if model.plans.isEmpty { await model.load(clientID: client.id) } }
        .onChange(of: bucket) { _, _ in selectedPlanID = visiblePlans.first?.id }
        .onChange(of: model.plans.map(\.id)) { _, _ in ensureSelection() }
    }

    private var planSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: GMSpacing.small) {
                ForEach(visiblePlans) { plan in
                    Button { selectedPlanID = plan.id } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plan.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(modeLabel(plan.scheduleMode)).font(.caption2).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(plan.id == selectedPlan?.id ? GMColors.brand.opacity(0.10) : Color(uiColor: .systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).stroke(plan.id == selectedPlan?.id ? GMColors.brand : GMColors.line) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptyTitle: String {
        switch bucket {
        case .active: "Nessun piano attivo"
        case .drafts: "Nessuna bozza"
        case .history: "Storico vuoto"
        }
    }

    private func count(for item: ClientPlanBucket) -> Int { model.plans.filter { item.includes(status: $0.status) }.count }
    private func ensureSelection() {
        if !visiblePlans.contains(where: { $0.id == selectedPlanID }) { selectedPlanID = visiblePlans.first?.id }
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
    private func reload() { Task { await model.load(clientID: client.id) } }
}

@MainActor
private final class NutritionDocumentViewModel: ObservableObject {
    @Published var tree: NutritionTree?
    @Published var isLoading = false
    @Published var error: String?

    func load(plan: NutritionPlan) async {
        isLoading = true; error = nil
        defer { isLoading = false }
        do { tree = try await GymManagerRepository.shared.nutritionTree(plan: plan) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile aprire il piano alimentare.").localizedDescription }
    }
}

private struct NutritionDocumentLoader: View {
    let plan: NutritionPlan
    @StateObject private var model = NutritionDocumentViewModel()

    var body: some View {
        GMAsyncContent(value: model.tree, isLoading: model.isLoading, error: model.error) {
            Task { await model.load(plan: plan) }
        } content: { tree in
            NutritionDocumentView(tree: tree)
        } empty: {
            GMEmptyState(symbol: "fork.knife", title: "Piano vuoto", message: "Non sono presenti giornate.")
        }
        .task { await model.load(plan: plan) }
    }
}

private struct NutritionDocumentView: View {
    let tree: NutritionTree

    var body: some View {
        VStack(alignment: .leading, spacing: GMSpacing.large) {
            documentHeader
            if let notes = tree.plan.notes, !notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("NOTE DEL TRAINER").font(.caption2.bold()).foregroundStyle(GMColors.brand)
                    Text(notes).font(.subheadline)
                }
                .padding(GMSpacing.medium).frame(maxWidth: .infinity, alignment: .leading)
                .background(GMColors.canvas).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            if let strategy = tree.strategy { NutritionStrategyDocument(strategy: strategy) }
            if tree.days.isEmpty {
                GMEmptyState(symbol: "fork.knife", title: "Piano vuoto", message: "Non sono presenti giornate.")
            } else {
                ForEach(tree.days) { NutritionDayDocument(day: $0) }
            }
        }
        .padding(GMSpacing.large)
        .background(Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: GMRadius.card))
        .shadow(color: Color.black.opacity(0.07), radius: 14, y: 6)
    }

    private var documentHeader: some View {
        VStack(alignment: .leading, spacing: GMSpacing.medium) {
            HStack(spacing: GMSpacing.small) {
                Image("GymManagerLogo").resizable().scaledToFit().frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text("GYMMANAGER").font(.caption.bold())
                    Text("PIANO ALIMENTARE").font(.caption2).foregroundStyle(GMColors.brand)
                }
                Spacer()
                GMBadge(text: tree.plan.status.uppercased(), tint: tree.plan.status == "active" ? GMColors.success : GMColors.warning)
            }
            Rectangle().fill(GMColors.brand).frame(height: 2)
            Text(tree.plan.name).font(.title2.bold())
            macroGrid
        }
    }

    private var macroGrid: some View {
        let kcal = tree.plan.calculatedTargetKcal ?? tree.plan.targetKcal
        return VStack(spacing: GMSpacing.small) {
            HStack {
                macro("Kcal", kcal.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "—", GMColors.brand)
                macro("Proteine", tree.plan.targetProteinG.map { GMFormat.quantity($0, unit: "g") } ?? "—", GMColors.brand)
            }
            HStack {
                macro("Carboidrati", tree.plan.targetCarbohydratesG.map { GMFormat.quantity($0, unit: "g") } ?? "—", GMColors.warning)
                macro("Grassi", tree.plan.targetFatG.map { GMFormat.quantity($0, unit: "g") } ?? "—", GMColors.ink)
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
}

private struct NutritionStrategyDocument: View {
    let strategy: NutritionStrategy

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("STRATEGIA").font(.caption2.bold()).foregroundStyle(GMColors.brand)
            Text(label).font(.headline)
            if strategy.strategyMode == "on_off" {
                Text("ON · P \(amount(strategy.onProteinG)) · C \(amount(strategy.onCarbohydratesG)) · G \(amount(strategy.onFatG))")
                Text("OFF · P \(amount(strategy.offProteinG)) · C \(amount(strategy.offCarbohydratesG)) · G \(amount(strategy.offFatG))")
            } else if strategy.strategyMode != "standard" {
                Text("Aggiornamento ogni \(strategy.intervalDays) giorni per \(strategy.durationDays) giorni.")
            }
        }
        .font(.subheadline)
        .padding(GMSpacing.medium).frame(maxWidth: .infinity, alignment: .leading)
        .background(GMColors.brand.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var label: String {
        switch strategy.strategyMode {
        case "on_off": "Giorni ON/OFF"
        case "reverse": "Reverse"
        case "carb_to_fat": "Shift carboidrati → grassi"
        case "fat_to_carb": "Shift grassi → carboidrati"
        default: "Standard"
        }
    }
    private func amount(_ value: Double?) -> String { value.map { GMFormat.quantity($0, unit: "g") } ?? "—" }
}

private struct NutritionDayDocument: View {
    let day: NutritionDayDetail

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GIORNO \(day.day.dayNumber)").font(.caption2.bold()).foregroundStyle(GMColors.brand)
                    Text(day.day.name).font(GMTypography.sectionTitle)
                    if let notes = day.day.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if ["on", "off"].contains(day.day.dayType.lowercased()) {
                    GMBadge(text: day.day.dayType.uppercased(), tint: day.day.dayType.lowercased() == "on" ? GMColors.success : GMColors.info)
                }
            }
            .padding(GMSpacing.medium).background(GMColors.brand.opacity(0.055))

            if day.meals.isEmpty {
                Text("Nessun pasto").foregroundStyle(.secondary).padding(GMSpacing.medium)
            } else {
                ForEach(day.meals) { meal in
                    VStack(alignment: .leading, spacing: GMSpacing.small) {
                        Text(meal.meal.name.uppercased()).font(.caption.bold()).foregroundStyle(GMColors.brand)
                        if let notes = meal.meal.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary) }
                        if meal.items.isEmpty { Text("Nessun alimento").font(.subheadline).foregroundStyle(.secondary) }
                        ForEach(meal.items) { item in
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.foodName).font(.subheadline.weight(.semibold))
                                    Text("\(item.caloriesKcal?.formatted(.number.precision(.fractionLength(0))) ?? "—") kcal · P \(macro(item.proteinG)) · C \(macro(item.carbohydratesG)) · G \(macro(item.fatG))")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(GMFormat.quantity(item.quantity, unit: item.unit)).font(.subheadline)
                            }
                        }
                    }
                    .padding(GMSpacing.medium)
                    if meal.id != day.meals.last?.id { Divider() }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(GMColors.line) }
    }

    private func macro(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "—"
    }
}
