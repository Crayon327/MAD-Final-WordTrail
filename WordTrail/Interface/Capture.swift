import SwiftUI
import UIKit
import CoreMotion
import Vision
import NaturalLanguage
import ImageIO

enum TextCapture {
    /// Downsample and orient the image before Vision. No image or OCR transcript
    /// is written to disk. Only the learner's confirmed term IDs are retained.
    static func recognize(_ image: Data) throws -> String {
        guard image.count <= 18 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(image as CFData, nil) else { throw WordTrailError.invalidPassage }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2400
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw WordTrailError.invalidPassage }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-GB", "en-US"]
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: thumbnail, options: [:]).perform([request])
        let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
        return String(text.prefix(Passage.maxCharacters))
    }

    static func extract(_ text: String, using lex: Lexicon) -> [Word] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        return lex.matches(in: text) { token in
            tagger.string = token
            tagger.setLanguage(.english, range: token.startIndex..<token.endIndex)
            return tagger.tag(at: token.startIndex, unit: .word, scheme: .lemma).0?.rawValue
        }
    }
}

/// The camera works with system controls. Gyroscope samples only change a
/// stability hint, so unavailable Motion data never disables the shutter.
struct CameraCapture: UIViewControllerRepresentable {
    let finished: @MainActor (Data?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finished: finished) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        picker.showsCameraControls = true
        let overlay = UIView(frame: picker.view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.isUserInteractionEnabled = false
        let label = context.coordinator.label
        label.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: overlay.safeAreaLayoutGuide.topAnchor, constant: 94),
            label.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: overlay.widthAnchor, multiplier: 0.95),
            label.heightAnchor.constraint(greaterThanOrEqualToConstant: 40)
        ])
        picker.cameraOverlayView = overlay
        context.coordinator.start()
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    static func dismantleUIViewController(_ uiViewController: UIImagePickerController, coordinator: Coordinator) {
        coordinator.stop()
        uiViewController.delegate = nil
    }

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finished: @MainActor (Data?) -> Void
        let label = UILabel()
        private let motion = CMMotionManager()
        private var steadyCount = 0
        private var active = false
        init(finished: @escaping @MainActor (Data?) -> Void) {
            self.finished = finished
            super.init()
            label.textColor = .white
            label.backgroundColor = UIColor.black.withAlphaComponent(0.68)
            label.layer.cornerRadius = 12
            label.clipsToBounds = true
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.text = "   将英文段落放在画面中央   "
        }
        func start() {
            guard motion.isGyroAvailable else { return }
            active = true
            motion.gyroUpdateInterval = 0.12
            motion.startGyroUpdates(to: .main) { [weak self] sample, _ in
                guard let rate = sample?.rotationRate else { return }
                let speed = sqrt(rate.x * rate.x + rate.y * rate.y + rate.z * rate.z)
                Task { @MainActor [weak self] in self?.show(speed) }
            }
        }
        func show(_ speed: Double) {
            guard active else { return }
            steadyCount = speed < 0.16 ? min(4, steadyCount + 1) : 0
            label.text = steadyCount >= 4 ? "   已稳定，可以拍摄   " : "   请保持手机稳定   "
        }
        func stop() {
            active = false
            motion.stopGyroUpdates()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            stop()
            finished(nil)
        }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            stop()
            let picture = info[.originalImage] as? UIImage
            finished(picture?.jpegData(compressionQuality: 0.93) ?? Data())
        }
    }
}
