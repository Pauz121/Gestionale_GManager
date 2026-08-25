import PhotosUI
import SwiftUI
import UIKit

@MainActor
final class ClientPhotosViewModel: ObservableObject {
    @Published var photos: [ClientPhoto] = []
    @Published var trainer: TrainerRow?
    @Published var isLoading = false
    @Published var error: String?

    func load(clientID: UUID, userID: UUID) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            async let photoRows = GymManagerRepository.shared.photos(clientID: clientID)
            async let trainerRow = GymManagerRepository.shared.trainer(for: userID)
            let result = try await (photoRows, trainerRow)
            photos = result.0
            trainer = result.1
        } catch {
            self.error = AppError.userFacing(error, fallback: "Impossibile caricare le foto.").localizedDescription
        }
    }

    func upload(data: Data, client: Client, title: String, date: Date, type: PhotoViewType, notes: String?) async throws {
        guard let trainer else { throw AppError.validation("Profilo Trainer non disponibile.") }
        let compressed = try ImageCompressor.progressJPEG(data: data)
        _ = try await GymManagerRepository.shared.uploadPhoto(
            data: compressed,
            clientID: client.id,
            trainerID: trainer.id,
            title: title,
            date: date,
            viewType: type,
            notes: notes
        )
    }
}

struct ClientPhotosView: View {
    let client: Client
    let user: GMUser
    @StateObject private var model = ClientPhotosViewModel()
    @State private var showingUpload = false
    @State private var selectedPhoto: ClientPhoto?
    @State private var compareMode = false
    @State private var comparisonIDs: [UUID] = []
    @State private var showingComparison = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            if model.isLoading && model.photos.isEmpty { GMLoadingView() }
            else if let error = model.error, model.photos.isEmpty { GMErrorView(message: error) { reload() } }
            else if model.photos.isEmpty { GMEmptyState(symbol: "photo.on.rectangle", title: "Nessuna foto", message: "Scatta o scegli una foto di progresso.") }
            else {
                LazyVGrid(columns: columns, spacing: GMSpacing.medium) {
                    ForEach(model.photos) { photo in
                        Button {
                            if compareMode { toggleComparison(photo.id) }
                            else { selectedPhoto = photo }
                        } label: {
                            PhotoThumbnail(photo: photo, isSelected: comparisonIDs.contains(photo.id))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(GMSpacing.large)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if !compareMode {
                VStack(spacing: GMSpacing.small) {
                    Button { compareMode = true; comparisonIDs.removeAll() } label: {
                        Image(systemName: "rectangle.split.2x1.fill").font(.title3).frame(width: 52, height: 52)
                    }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.circle).tint(GMColors.ink)
                    .disabled(model.photos.count < 2)
                    .accessibilityLabel("Confronta due foto")

                    Button { showingUpload = true } label: {
                        Image(systemName: "camera.fill").font(.title3).frame(width: 56, height: 56)
                    }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.circle).tint(GMColors.brand)
                    .accessibilityLabel("Aggiungi foto")
                }
                .padding(GMSpacing.xLarge)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if compareMode {
                HStack {
                    Button("Annulla") { compareMode = false; comparisonIDs.removeAll() }
                    Spacer()
                    Text("\(comparisonIDs.count) di 2").font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Confronta") { showingComparison = true }
                        .buttonStyle(.borderedProminent).tint(GMColors.brand)
                        .disabled(comparisonIDs.count != 2)
                }
                .padding(.horizontal, GMSpacing.large).padding(.vertical, GMSpacing.small)
                .background(.regularMaterial)
            }
        }
        .refreshable { await model.load(clientID: client.id, userID: user.id) }
        .task { await model.load(clientID: client.id, userID: user.id) }
        .sheet(isPresented: $showingUpload) {
            PhotoUploadSheet(client: client) { data, title, date, type, notes in
                try await model.upload(data: data, client: client, title: title, date: date, type: type, notes: notes)
                await model.load(clientID: client.id, userID: user.id)
            }
        }
        .fullScreenCover(item: $selectedPhoto) { photo in PhotoDetailView(photo: photo) }
        .fullScreenCover(isPresented: $showingComparison) {
            PhotoComparisonView(photos: model.photos.filter { comparisonIDs.contains($0.id) })
        }
    }

    private func reload() { Task { await model.load(clientID: client.id, userID: user.id) } }

    private func toggleComparison(_ id: UUID) {
        if let index = comparisonIDs.firstIndex(of: id) { comparisonIDs.remove(at: index) }
        else if comparisonIDs.count < 2 { comparisonIDs.append(id) }
    }
}

private struct PhotoThumbnail: View {
    let photo: ClientPhoto
    let isSelected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            AsyncImage(url: photo.signedURL) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill()
                case .failure: Image(systemName: "photo.badge.exclamationmark").font(.largeTitle).foregroundStyle(.secondary)
                default: ProgressView()
                }
            }
            .frame(maxWidth: .infinity).aspectRatio(0.78, contentMode: .fit)
            .background(GMColors.canvas).clipShape(RoundedRectangle(cornerRadius: 12))
            Text(photo.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            HStack { Text(GMDate.displayDate(photo.takenOn)); Spacer(); GMBadge(text: photo.viewType.label, tint: GMColors.info) }
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(10).background(Color(uiColor: .systemBackground)).clipShape(RoundedRectangle(cornerRadius: GMRadius.card))
        .overlay { RoundedRectangle(cornerRadius: GMRadius.card).stroke(isSelected ? GMColors.brand : GMColors.line, lineWidth: isSelected ? 3 : 1) }
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(GMColors.brand)
                    .background(Circle().fill(.white)).padding(7)
            }
        }
    }
}

private struct PhotoComparisonView: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [ClientPhoto]

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(photos.prefix(2)) { photo in
                        VStack(spacing: 0) {
                            AsyncImage(url: photo.signedURL) { phase in
                                switch phase {
                                case .success(let image): image.resizable().scaledToFit()
                                case .failure: ContentUnavailableView("Foto non disponibile", systemImage: "photo.badge.exclamationmark")
                                default: ProgressView()
                                }
                            }
                            .frame(width: (proxy.size.width - 2) / 2)
                            .frame(maxHeight: .infinity)
                            .background(Color.black)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(photo.title).font(.caption.weight(.semibold)).lineLimit(1)
                                Text(GMDate.displayDate(photo.takenOn)).font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(Color(uiColor: .systemBackground))
                        }
                    }
                }
                .background(Color.black)
            }
            .navigationTitle("Confronto foto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi") { dismiss() } } }
        }
    }
}

private struct PhotoDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let photo: ClientPhoto
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                AsyncImage(url: photo.signedURL) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFit()
                    case .failure: ContentUnavailableView("Foto non disponibile", systemImage: "photo.badge.exclamationmark")
                    default: ProgressView().tint(.white)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(photo.title).font(.headline)
                    Text("\(GMDate.displayDate(photo.takenOn)) · \(photo.viewType.label)").font(.subheadline).foregroundStyle(.secondary)
                    if let notes = photo.notes { Text(notes).font(.subheadline) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding().background(.ultraThinMaterial)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Chiudi") { dismiss() }.foregroundStyle(.white) }
            }
        }
    }
}

private struct PhotoUploadSheet: View {
    @Environment(\.dismiss) private var dismiss
    let client: Client
    let upload: (Data, String, Date, PhotoViewType, String?) async throws -> Void
    @State private var pickerItem: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var cameraImage: UIImage?
    @State private var showCamera = false
    @State private var title = "Foto progresso"
    @State private var date = Date()
    @State private var type: PhotoViewType = .front
    @State private var notes = ""
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Immagine") {
                    PhotosPicker(selection: $pickerItem, matching: .images) { Label("Scegli dalla libreria", systemImage: "photo") }
                    Button { showCamera = true } label: { Label("Scatta foto", systemImage: "camera") }
                        .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                    if let imageData, let image = UIImage(data: imageData) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                Section("Dati foto") {
                    LabeledContent("Cliente", value: client.fullName)
                    TextField("Titolo", text: $title)
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    Picker("Tipo", selection: $type) { ForEach(PhotoViewType.allCases, id: \.self) { Text($0.label).tag($0) } }
                    TextField("Note", text: $notes, axis: .vertical).lineLimit(3...6)
                }
                if let error { Text(error).foregroundStyle(GMColors.brand) }
            }
            .navigationTitle("Nuova foto")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(isSaving ? "Caricamento…" : "Carica") { submit() }.disabled(isSaving || imageData == nil) }
            }
            .onChange(of: pickerItem) { _, item in
                Task { imageData = try? await item?.loadTransferable(type: Data.self) }
            }
            .onChange(of: showCamera) { _, isShowing in
                if !isShowing, let cameraImage { imageData = cameraImage.jpegData(compressionQuality: 0.92) }
            }
            .sheet(isPresented: $showCamera) { CameraPicker(image: $cameraImage) }
        }
    }

    private func submit() {
        guard let imageData else { error = "Seleziona una foto."; return }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { error = "Inserisci un titolo."; return }
        isSaving = true
        Task {
            do { try await upload(imageData, title, date, type, notes.isEmpty ? nil : notes); dismiss() }
            catch { self.error = AppError.userFacing(error, fallback: "Caricamento non riuscito.").localizedDescription }
            isSaving = false
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    @Binding var image: UIImage?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var parent: CameraPicker
        init(parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.image = info[.originalImage] as? UIImage
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

private enum ImageCompressor {
    static func progressJPEG(data: Data, maxDimension: CGFloat = 2_000) throws -> Data {
        guard let source = UIImage(data: data) else { throw AppError.storage("Formato immagine non supportato.") }
        let longest = max(source.size.width, source.size.height)
        let scale = min(1, maxDimension / longest)
        let size = CGSize(width: max(1, source.size.width * scale), height: max(1, source.size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in source.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = resized.jpegData(compressionQuality: 0.82) else { throw AppError.storage("Impossibile preparare la foto.") }
        return jpeg
    }
}
