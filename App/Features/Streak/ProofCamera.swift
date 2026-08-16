import SwiftUI
import UIKit

/// The capture step of a check-in.
///
/// Falls back to the photo library when no camera exists, which is the entire Simulator, so the
/// flow stays testable and filmable on a Mac. On a real phone this is always the camera.
struct ProofCamera: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    /// The Simulator reports a camera and even shows a viewfinder, but its shutter never returns
    /// an image, so `isSourceTypeAvailable` alone leaves check-in as a dead end there. Force the
    /// library when we know we are simulated.
    static var cameraAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return UIImagePickerController.isSourceTypeAvailable(.camera)
        #endif
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = Self.cameraAvailable ? .camera : .photoLibrary
        if Self.cameraAvailable {
            picker.cameraDevice = .front
        }
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onFinish: (UIImage?) -> Void

        init(onFinish: @escaping (UIImage?) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
            onFinish(image)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}
