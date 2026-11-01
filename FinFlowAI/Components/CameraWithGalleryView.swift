import SwiftUI
import PhotosUI
import Photos

/// Cámara con acceso directo a la Galería en la esquina inferior izquierda (estilo Cámara nativa de iOS).
public struct CameraWithGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    public let onImagePicked: (UIImage) -> Void
    
    @State private var showingPhotosPicker = false
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var latestThumbnail: UIImage? = nil
    
    public init(onImagePicked: @escaping (UIImage) -> Void) {
        self.onImagePicked = onImagePicked
    }
    
    public var body: some View {
        ZStack(alignment: .bottomLeading) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                ImagePickerView(sourceType: .camera) { img in
                    onImagePicked(img)
                    dismiss()
                }
                .ignoresSafeArea()
            } else {
                // Respaldo en Simulador (sin cámara física): abre directamente la galería
                Color.black.ignoresSafeArea()
                VStack(spacing: 14) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 46))
                        .foregroundColor(.white.opacity(0.8))
                    Text("Cámara no disponible en este dispositivo")
                        .foregroundColor(.white)
                        .font(.headline)
                    Button("Abrir Galería de Fotos") {
                        showingPhotosPicker = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            
            // Botón en esquina inferior izquierda con la última foto de la galería
            Button(action: { showingPhotosPicker = true }) {
                Group {
                    if let thumb = latestThumbnail {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Color.black.opacity(0.65)
                            Image(systemName: "photo.on.rectangle")
                                .foregroundColor(.white)
                                .font(.title3)
                        }
                    }
                }
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white, lineWidth: 2)
                )
                .shadow(radius: 6)
            }
            .padding(.leading, 22)
            .padding(.bottom, 30)
        }
        .photosPicker(isPresented: $showingPhotosPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    await MainActor.run {
                        onImagePicked(img)
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            loadLatestGalleryThumbnail()
        }
    }
    
    private func loadLatestGalleryThumbnail() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return }
        
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        opts.fetchLimit = 1
        let assets = PHAsset.fetchAssets(with: .image, options: opts)
        guard let first = assets.firstObject else { return }
        
        let reqOpts = PHImageRequestOptions()
        reqOpts.deliveryMode = .fastFormat
        PHImageManager.default().requestImage(
            for: first,
            targetSize: CGSize(width: 120, height: 120),
            contentMode: .aspectFill,
            options: reqOpts
        ) { img, _ in
            DispatchQueue.main.async {
                self.latestThumbnail = img
            }
        }
    }
}
