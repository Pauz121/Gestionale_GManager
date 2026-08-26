import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import UIKit

@MainActor
private final class ExerciseLibraryViewModel: ObservableObject {
    @Published var exercises: [ExerciseLibraryItem] = []
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do { exercises = try await GymManagerRepository.shared.exerciseLibrary() }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare la Libreria Esercizi.").localizedDescription }
    }
}

struct ExerciseLibraryView: View {
    let user: GMUser
    @StateObject private var model = ExerciseLibraryViewModel()
    @State private var search = ""

    private var visibleExercises: [ExerciseLibraryItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.exercises }
        return model.exercises.filter {
            $0.name.localizedStandardContains(query)
                || ($0.muscleGroup?.localizedStandardContains(query) == true)
                || ($0.workLine?.name.localizedStandardContains(query) == true)
        }
    }

    var body: some View {
        Group {
            if model.isLoading && model.exercises.isEmpty {
                GMLoadingView()
            } else if let error = model.error, model.exercises.isEmpty {
                GMErrorView(message: error) { Task { await model.load() } }
            } else if visibleExercises.isEmpty {
                GMEmptyState(symbol: "dumbbell", title: "Nessun esercizio", message: "Prova una ricerca differente.")
            } else {
                List(visibleExercises) { exercise in
                    NavigationLink {
                        ExerciseVideoDetailView(user: user, exercise: exercise)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(exercise.name).font(.headline)
                            Text(exercise.workLine?.name ?? exercise.muscleGroup ?? "Esercizio")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.insetGrouped)
                .refreshable { await model.load() }
            }
        }
        .navigationTitle("Libreria esercizi")
        .searchable(text: $search, prompt: "Cerca esercizio")
        .gmPageBackground()
        .task { if model.exercises.isEmpty { await model.load() } }
    }
}

private struct SelectedExerciseVideo {
    let data: Data
    let filename: String
    let mimeType: String
    let previewURL: URL
}

@MainActor
private final class ExerciseVideoViewModel: ObservableObject {
    @Published var trainer: TrainerRow?
    @Published var video: ExerciseVideoRecord?
    @Published var isLoading = false
    @Published var isSaving = false
    @Published var error: String?

    func load(userID: UUID, exerciseID: UUID) async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            async let trainerRow = GymManagerRepository.shared.trainer(for: userID)
            async let videoRow = GymManagerRepository.shared.exerciseVideo(exerciseID: exerciseID)
            (trainer, video) = try await (trainerRow, videoRow)
        } catch {
            self.error = AppError.userFacing(error, fallback: "Impossibile caricare il video.").localizedDescription
        }
    }

    func upload(_ selected: SelectedExerciseVideo, exerciseID: UUID) async {
        guard let trainer else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            video = try await GymManagerRepository.shared.saveExerciseVideoFile(
                exerciseID: exerciseID,
                trainerID: trainer.id,
                data: selected.data,
                originalFilename: selected.filename,
                mimeType: selected.mimeType
            )
        } catch {
            self.error = AppError.userFacing(error, fallback: "Caricamento video non riuscito.").localizedDescription
        }
    }

    func saveLink(_ rawURL: String, exerciseID: UUID) async {
        guard let trainer else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            video = try await GymManagerRepository.shared.saveExerciseVideoLink(
                exerciseID: exerciseID,
                trainerID: trainer.id,
                rawURL: rawURL
            )
        } catch {
            self.error = AppError.userFacing(error, fallback: "Salvataggio link non riuscito.").localizedDescription
        }
    }

    func remove() async {
        guard let video else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            try await GymManagerRepository.shared.deleteExerciseVideo(video)
            self.video = nil
        } catch {
            self.error = AppError.userFacing(error, fallback: "Eliminazione video non riuscita.").localizedDescription
        }
    }
}

private enum PendingVideoAction {
    case upload
    case link
}

struct ExerciseVideoDetailView: View {
    let user: GMUser
    let exercise: ExerciseLibraryItem
    @StateObject private var model = ExerciseVideoViewModel()
    @State private var pickerItem: PhotosPickerItem?
    @State private var selectedVideo: SelectedExerciseVideo?
    @State private var showCamera = false
    @State private var cameraURL: URL?
    @State private var showLink = false
    @State private var link = ""
    @State private var pendingAction: PendingVideoAction?
    @State private var showReplaceConfirmation = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        List {
            Section("Esercizio") {
                LabeledContent("Nome", value: exercise.name)
                if let line = exercise.workLine?.name { LabeledContent("Linea", value: line) }
                if let group = exercise.muscleGroup { LabeledContent("Gruppo", value: group) }
            }

            Section("Video esercizio") {
                if model.isLoading {
                    ProgressView("Caricamento video…")
                } else if let video = model.video {
                    ExerciseVideoPlaybackView(video: video)
                    Text(video.sourceType == "storage" ? "Caricato dal Trainer" : videoProvider(video.externalURL))
                        .font(.caption).foregroundStyle(.secondary)
                } else if let legacy = GymManagerRepository.safeHTTPSURL(exercise.videoURL) {
                    Link(destination: legacy) { Label("Apri video esistente", systemImage: "play.rectangle.fill") }
                } else {
                    ContentUnavailableView("Nessun video", systemImage: "video", description: Text("Aggiungi una dimostrazione tecnica per questo esercizio."))
                }

                PhotosPicker(selection: $pickerItem, matching: .videos) {
                    Label(model.video == nil ? "Scegli dalla libreria" : "Sostituisci dalla libreria", systemImage: "photo.on.rectangle")
                }
                Button { showCamera = true } label: {
                    Label("Registra video", systemImage: "video.fill")
                }
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                Button {
                    link = model.video?.externalURL ?? exercise.videoURL ?? ""
                    showLink = true
                } label: {
                    Label("Inserisci link", systemImage: "link")
                }
                if model.video != nil {
                    Button(role: .destructive) { showDeleteConfirmation = true } label: {
                        Label("Elimina video", systemImage: "trash")
                    }
                }
            }

            if let selectedVideo {
                Section("Anteprima da caricare") {
                    VideoURLPlayer(url: selectedVideo.previewURL).frame(minHeight: 210)
                    LabeledContent("File", value: selectedVideo.filename)
                    LabeledContent("Dimensione", value: ByteCountFormatter.string(fromByteCount: Int64(selectedVideo.data.count), countStyle: .file))
                    Button(model.isSaving ? "Caricamento…" : "Carica video") { request(.upload) }
                        .disabled(model.isSaving)
                    Button("Annulla", role: .cancel) { clearSelectedVideo() }
                        .disabled(model.isSaving)
                }
            }

            if model.isSaving {
                Section { ProgressView("Caricamento video…") }
            }
            if let error = model.error {
                Section { Text(error).foregroundStyle(GMColors.brand) }
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load(userID: user.id, exerciseID: exercise.id) }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await preparePickerItem(item) }
        }
        .onChange(of: cameraURL) { _, url in
            guard let url else { return }
            Task { await prepareVideo(url: url, mimeType: "video/quicktime") }
        }
        .sheet(isPresented: $showCamera) { VideoCameraPicker(videoURL: $cameraURL) }
        .sheet(isPresented: $showLink) { linkSheet }
        .alert("Sostituire il video?", isPresented: $showReplaceConfirmation) {
            Button("Annulla", role: .cancel) { pendingAction = nil }
            Button("Sostituisci", role: .destructive) { performPendingAction() }
        } message: {
            Text("L’esercizio possiede già un video. Il nuovo contenuto sostituirà quello attuale.")
        }
        .alert("Eliminare il video?", isPresented: $showDeleteConfirmation) {
            Button("Annulla", role: .cancel) {}
            Button("Elimina", role: .destructive) { Task { await model.remove() } }
        } message: {
            Text("L’esercizio resterà nella libreria; verrà rimossa solo la dimostrazione video.")
        }
    }

    private var linkSheet: some View {
        NavigationStack {
            Form {
                Section("Link HTTPS") {
                    TextField("https://…", text: $link).textInputAutocapitalization(.never).keyboardType(.URL)
                    Text("Sono supportati YouTube, Vimeo e link video HTTPS compatibili.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Link video")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { showLink = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        showLink = false
                        request(.link)
                    }
                    .disabled(GymManagerRepository.safeHTTPSURL(link) == nil)
                }
            }
        }
    }

    private func request(_ action: PendingVideoAction) {
        pendingAction = action
        if model.video != nil { showReplaceConfirmation = true }
        else { performPendingAction() }
    }

    private func performPendingAction() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        Task {
            switch action {
            case .upload:
                guard let selectedVideo else { return }
                await model.upload(selectedVideo, exerciseID: exercise.id)
                if model.error == nil { clearSelectedVideo() }
            case .link:
                await model.saveLink(link, exerciseID: exercise.id)
            }
        }
    }

    private func preparePickerItem(_ item: PhotosPickerItem) async {
        let contentType = item.supportedContentTypes.first { $0.conforms(to: .movie) }
        let mimeType = contentType == .quickTimeMovie ? "video/quicktime" : "video/mp4"
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            model.error = "Impossibile leggere il video selezionato."
            return
        }
        await prepareVideo(data: data, mimeType: mimeType)
    }

    private func prepareVideo(url: URL, mimeType: String) async {
        do {
            let data = try await Task.detached { try Data(contentsOf: url, options: .mappedIfSafe) }.value
            await prepareVideo(data: data, mimeType: mimeType, existingURL: url)
        } catch {
            model.error = "Impossibile leggere il video registrato."
        }
    }

    private func prepareVideo(data: Data, mimeType: String, existingURL: URL? = nil) async {
        guard data.count <= GymManagerRepository.maximumExerciseVideoBytes else {
            model.error = "Il video supera il limite di 50 MB."
            return
        }
        let fileExtension = mimeType == "video/quicktime" ? "mov" : "mp4"
        let filename = "video-\(UUID().uuidString.lowercased()).\(fileExtension)"
        do {
            let previewURL: URL
            if let existingURL { previewURL = existingURL }
            else {
                previewURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
                try data.write(to: previewURL, options: .atomic)
            }
            clearSelectedVideo()
            selectedVideo = SelectedExerciseVideo(data: data, filename: filename, mimeType: mimeType, previewURL: previewURL)
            model.error = nil
        } catch {
            model.error = "Impossibile preparare l’anteprima video."
        }
    }

    private func clearSelectedVideo() {
        if let url = selectedVideo?.previewURL,
           url.path.hasPrefix(FileManager.default.temporaryDirectory.path) {
            try? FileManager.default.removeItem(at: url)
        }
        selectedVideo = nil
        pickerItem = nil
        cameraURL = nil
    }

    private func videoProvider(_ rawURL: String?) -> String {
        guard let host = GymManagerRepository.safeHTTPSURL(rawURL)?.host?.lowercased() else { return "Link esterno" }
        if host.contains("youtube") || host == "youtu.be" { return "YouTube" }
        if host.contains("vimeo") { return "Vimeo" }
        return host
    }
}

struct ExerciseVideoPlaybackView: View {
    let video: ExerciseVideoRecord

    var body: some View {
        if video.sourceType == "storage", let url = video.signedURL {
            VideoURLPlayer(url: url).frame(minHeight: 210)
        } else if let url = GymManagerRepository.safeHTTPSURL(video.externalURL) {
            Link(destination: url) { Label("Guarda video", systemImage: "play.rectangle.fill") }
                .font(.headline).foregroundStyle(GMColors.brand)
        }
    }
}

private struct VideoURLPlayer: View {
    @State private var player: AVPlayer

    init(url: URL) { _player = State(initialValue: AVPlayer(url: url)) }

    var body: some View {
        VideoPlayer(player: player)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onDisappear { player.pause() }
    }
}

private struct VideoCameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    @Binding var videoURL: URL?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.movie.identifier]
        picker.cameraCaptureMode = .video
        picker.videoQuality = .typeMedium
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var parent: VideoCameraPicker
        init(parent: VideoCameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.videoURL = info[.mediaURL] as? URL
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

struct WorkoutExerciseVideoButton: View {
    let exerciseID: UUID
    let legacyURL: String?
    @State private var video: ExerciseVideoRecord?

    var body: some View {
        Group {
            if let video {
                NavigationLink { ExerciseVideoPlaybackView(video: video).padding().navigationTitle("Video esercizio") } label: {
                    Label("Guarda video", systemImage: "play.rectangle.fill")
                }
            } else if let url = GymManagerRepository.safeHTTPSURL(legacyURL) {
                Link(destination: url) { Label("Guarda video", systemImage: "play.rectangle.fill") }
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(GMColors.brand)
        .task(id: exerciseID) { video = try? await GymManagerRepository.shared.exerciseVideo(exerciseID: exerciseID) }
    }
}
