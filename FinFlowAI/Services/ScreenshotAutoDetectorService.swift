import Foundation
import Photos
import UIKit
import Combine

public struct DetectedReceiptDraft: Identifiable {
    public let id = UUID()
    public let sourceLabel: String
    public let assetID: String?
    public let assetCreationDate: Date?
    public let previewImage: UIImage?
    public let pdfURL: URL?
    public let scanResult: ScannedReceiptResult
    public let windowSeconds: TimeInterval
    
    public init(
        sourceLabel: String,
        assetID: String? = nil,
        assetCreationDate: Date? = nil,
        previewImage: UIImage? = nil,
        pdfURL: URL? = nil,
        scanResult: ScannedReceiptResult,
        windowSeconds: TimeInterval = 120
    ) {
        self.sourceLabel = sourceLabel
        self.assetID = assetID
        self.assetCreationDate = assetCreationDate
        self.previewImage = previewImage
        self.pdfURL = pdfURL
        self.scanResult = scanResult
        self.windowSeconds = windowSeconds
    }
}

public final class ScreenshotAutoDetectorService: ObservableObject {
    public static let shared = ScreenshotAutoDetectorService()
    
    @Published public var pendingDraft: DetectedReceiptDraft? = nil
    @Published public var isScanning: Bool = false
    @Published public var authorizationStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published public var statusMessage: String? = nil
    @Published public var isErrorStatus: Bool = false
    
    private var isChecking = false
    private var inAppScreenshotDates: [Date] = []
    private var dismissedFingerprints: [String: Date] = [:]
    
    private init() {}
    
    public func recordInAppScreenshot(at date: Date = Date()) {
        inAppScreenshotDates.append(date)
        let cutoff = date.addingTimeInterval(-3600)
        inAppScreenshotDates.removeAll { $0 < cutoff }
    }
    
    public func recordDismissedFingerprint(_ fingerprint: String) {
        guard !fingerprint.isEmpty else { return }
        dismissedFingerprints[fingerprint] = Date()
    }
    
    private func isRecentlyDismissedFingerprint(_ fingerprint: String) -> Bool {
        guard !fingerprint.isEmpty, let dismissedAt = dismissedFingerprints[fingerprint] else { return false }
        return Date().timeIntervalSince(dismissedAt) <= 600
    }
    
    private func isFromOwnAppScreenshot(creationDate: Date?) -> Bool {
        guard let created = creationDate else { return false }
        return inAppScreenshotDates.contains { abs(created.timeIntervalSince($0)) <= 8.0 }
    }
    
    public func refreshAuthorizationStatus() {
        DispatchQueue.main.async {
            self.authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        }
    }
    
    public func requestAuthorization(completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            DispatchQueue.main.async {
                self.authorizationStatus = status
                completion(status == .authorized || status == .limited)
            }
        }
    }
    
    public func checkRecentScreenshots(
        settings: AutoCaptureSettings,
        processedAssetIDs: Set<String>,
        existingAssetIDs: Set<String>,
        forceManualScan: Bool = false,
        onIgnoreAsset: ((String) -> Void)? = nil
    ) {
        guard settings.isEnabled || forceManualScan else { return }
        guard !isChecking, pendingDraft == nil else { return }
        
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        DispatchQueue.main.async {
            self.authorizationStatus = status
        }
        
        guard status == .authorized || status == .limited else {
            if forceManualScan {
                DispatchQueue.main.async {
                    self.statusMessage = "Activa el permiso de Fotos en Ajustes de iOS para analizar capturas recientes."
                    self.isErrorStatus = true
                }
            }
            return
        }
        
        isChecking = true
        let windowMinutes = max(settings.detectionWindowMinutes, 1)
        let windowSeconds = TimeInterval(windowMinutes * 60)
        let cutoffDate = Date().addingTimeInterval(-windowSeconds)
        
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        if settings.screenshotsOnly {
            options.predicate = NSPredicate(
                format: "mediaType == %d AND creationDate >= %@ AND (mediaSubtype & %d) != 0",
                PHAssetMediaType.image.rawValue,
                cutoffDate as NSDate,
                PHAssetMediaSubtype.photoScreenshot.rawValue
            )
        } else {
            options.predicate = NSPredicate(
                format: "mediaType == %d AND creationDate >= %@",
                PHAssetMediaType.image.rawValue,
                cutoffDate as NSDate
            )
        }
        options.fetchLimit = 5
        
        let assets = PHAsset.fetchAssets(with: options)
        var targetAsset: PHAsset? = nil
        assets.enumerateObjects { asset, _, stop in
            if processedAssetIDs.contains(asset.localIdentifier) ||
               existingAssetIDs.contains(asset.localIdentifier) {
                return
            }
            if !forceManualScan && self.isFromOwnAppScreenshot(creationDate: asset.creationDate) {
                DispatchQueue.main.async {
                    onIgnoreAsset?(asset.localIdentifier)
                }
                return
            }
            targetAsset = asset
            stop.pointee = true
        }
        
        guard let asset = targetAsset else {
            isChecking = false
            if forceManualScan {
                DispatchQueue.main.async {
                    self.statusMessage = "No hay capturas nuevas en los últimos \(windowMinutes) minutos."
                    self.isErrorStatus = false
                }
            }
            return
        }
        
        DispatchQueue.main.async {
            self.isScanning = true
        }
        
        let reqOptions = PHImageRequestOptions()
        reqOptions.deliveryMode = .highQualityFormat
        reqOptions.isNetworkAccessAllowed = true
        reqOptions.isSynchronous = false
        
        let targetSize = CGSize(width: 1400, height: 2200)
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFit,
            options: reqOptions
        ) { image, _ in
            guard let image = image else {
                DispatchQueue.main.async {
                    self.isScanning = false
                    self.isChecking = false
                }
                return
            }
            
            let exactCreationDate = asset.creationDate ?? Date()
            ReceiptScannerService.shared.scanReceipt(image: image, fallbackDate: exactCreationDate) { scanResult in
                // Si se detectó automáticamente (no manual) y NO parece boleta/pago o su huella ya fue descartada recientemente, ignorar en silencio
                if !forceManualScan && (!scanResult.isLikelyFinancialDocument || self.isRecentlyDismissedFingerprint(scanResult.fingerprint)) {
                    DispatchQueue.main.async {
                        self.isScanning = false
                        self.isChecking = false
                        onIgnoreAsset?(asset.localIdentifier)
                    }
                    return
                }
                
                let isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)
                let label = isScreenshot ? "Captura detectada automáticamente" : "Imagen reciente detectada"
                let draft = DetectedReceiptDraft(
                    sourceLabel: label,
                    assetID: asset.localIdentifier,
                    assetCreationDate: exactCreationDate,
                    previewImage: image,
                    pdfURL: nil,
                    scanResult: scanResult,
                    windowSeconds: windowSeconds
                )
                DispatchQueue.main.async {
                    self.isScanning = false
                    self.isChecking = false
                    self.pendingDraft = draft
                }
            }
        }
    }
    
    public func createDraftFromPDF(url: URL, completion: @escaping (DetectedReceiptDraft) -> Void) {
        DispatchQueue.main.async { self.isScanning = true }
        ReceiptScannerService.shared.scanPDF(url: url, fallbackDate: Date()) { result in
            let draft = DetectedReceiptDraft(
                sourceLabel: "PDF importado (\(url.lastPathComponent))",
                assetID: nil,
                assetCreationDate: result.date,
                previewImage: nil,
                pdfURL: url,
                scanResult: result,
                windowSeconds: 0
            )
            DispatchQueue.main.async {
                self.isScanning = false
                self.pendingDraft = draft
                completion(draft)
            }
        }
    }
    
    public func createDraftFromImage(_ image: UIImage, sourceLabel: String = "Imagen importada") {
        DispatchQueue.main.async { self.isScanning = true }
        ReceiptScannerService.shared.scanReceipt(image: image, fallbackDate: Date()) { result in
            let draft = DetectedReceiptDraft(
                sourceLabel: sourceLabel,
                assetID: nil,
                assetCreationDate: result.date,
                previewImage: image,
                pdfURL: nil,
                scanResult: result,
                windowSeconds: 0
            )
            DispatchQueue.main.async {
                self.isScanning = false
                self.pendingDraft = draft
            }
        }
    }
    
    public func clearPendingDraft() {
        DispatchQueue.main.async {
            self.pendingDraft = nil
        }
    }
    
    public func clearStatus() {
        DispatchQueue.main.async {
            self.statusMessage = nil
            self.isErrorStatus = false
        }
    }
}
