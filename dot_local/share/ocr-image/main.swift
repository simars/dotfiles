// ocr-image: print the text macOS's own text recognition (the Vision framework, as Live Text) finds in an image, one
// line per line of text, top to bottom. chezmoi builds it into ~/.local/bin/ocr-image (run_after_93_macos_ocr_image);
// screen-text (Caps+X on a Mac without CleanShot X) runs it on the area you select.
//   ocr-image IMAGE     exit 0 with the text (nothing when there is none); 2 when the image cannot be read
import Foundation
import Vision

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

let args = CommandLine.arguments
guard args.count == 2, !args[1].hasPrefix("-") else { fail("usage: ocr-image IMAGE") }
guard FileManager.default.isReadableFile(atPath: args[1]) else { fail("ocr-image: cannot read \(args[1])") }

let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.usesLanguageCorrection = true
if #available(macOS 13.0, *) { request.automaticallyDetectsLanguage = true }
do {
    try VNImageRequestHandler(url: URL(fileURLWithPath: args[1]), options: [:]).perform([request])
} catch {
    fail("ocr-image: \(error.localizedDescription)")
}
// Vision's boxes have their origin at the bottom left: higher first, then left to right on the same line.
let found = (request.results ?? []).sorted { a, b in
    abs(a.boundingBox.midY - b.boundingBox.midY) > a.boundingBox.height / 2
        ? a.boundingBox.midY > b.boundingBox.midY : a.boundingBox.minX < b.boundingBox.minX
}
let lines = found.compactMap { $0.topCandidates(1).first?.string }
if !lines.isEmpty { print(lines.joined(separator: "\n")) }
