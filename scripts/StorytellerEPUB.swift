import Foundation
import AppKit
import PDFKit
import Vision

let toolVersion = "1.0.0"
var visionUnavailable = false

enum ToolFailure: Error, LocalizedError {
    case message(String)
    var errorDescription: String? {
        if case .message(let value) = self { return value }
        return "Unknown error"
    }
}

struct OCRLine: Codable {
    var text: String
    var confidence: Float
    var alternatives: [String]
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var paragraphHint: String? = nil
}

struct OCRPage: Codable {
    var page: Int
    var sourceMode: String
    var lines: [OCRLine]
    var paragraphs: [String]
    var warnings: [String]
}

struct BookDraft: Codable {
    var toolVersion: String
    var sourcePDF: String
    var title: String
    var author: String
    var language: String
    var createdAt: String
    var pages: [OCRPage]
}

struct Options {
    var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("output")
    var language = "en-GB"
    var dpi: CGFloat = 300
    var reviewWidth: CGFloat = 1600
    var confidence: Float = 0.78
    var preferNativeText = false
    var recursive = false
    var title: String?
    var author: String?
    var rebuild: URL?
    var inputs: [URL] = []
}

func usage() -> String {
    """
    Storyteller EPUB \(toolVersion)

    Usage:
      storyteller-epub [options] <file.pdf|directory> [...]
      storyteller-epub --rebuild <book.ocr.json>

    Options:
      --output DIR              Output root (default: ./output)
      --language CODE           Apple Vision OCR language (default: en-GB)
      --dpi NUMBER              OCR render resolution (default: 300)
      --confidence NUMBER       Warning threshold from 0 to 1 (default: 0.78)
      --prefer-native-text      Use embedded PDF text when present
      --recursive               Search input directories recursively
      --title TEXT              Override title (single PDF only)
      --author TEXT             Override author (single PDF only)
      --rebuild FILE            Rebuild EPUB after editing OCR JSON
      --help                    Show this help
    """
}

func parseOptions() throws -> Options {
    var result = Options()
    let args = Array(CommandLine.arguments.dropFirst())
    var index = 0
    func value(after flag: String) throws -> String {
        guard index + 1 < args.count else { throw ToolFailure.message("Missing value after \(flag)") }
        index += 1
        return args[index]
    }
    while index < args.count {
        let arg = args[index]
        switch arg {
        case "--help", "-h": print(usage()); exit(0)
        case "--output", "-o": result.output = URL(fileURLWithPath: try value(after: arg)).standardizedFileURL
        case "--language": result.language = try value(after: arg)
        case "--dpi":
            guard let number = Double(try value(after: arg)), number >= 144, number <= 600 else {
                throw ToolFailure.message("--dpi must be between 144 and 600")
            }
            result.dpi = CGFloat(number)
        case "--confidence":
            guard let number = Float(try value(after: arg)), number >= 0, number <= 1 else {
                throw ToolFailure.message("--confidence must be between 0 and 1")
            }
            result.confidence = number
        case "--prefer-native-text": result.preferNativeText = true
        case "--recursive": result.recursive = true
        case "--title": result.title = try value(after: arg)
        case "--author": result.author = try value(after: arg)
        case "--rebuild": result.rebuild = URL(fileURLWithPath: try value(after: arg)).standardizedFileURL
        default:
            if arg.hasPrefix("-") { throw ToolFailure.message("Unknown option: \(arg)") }
            result.inputs.append(URL(fileURLWithPath: arg).standardizedFileURL)
        }
        index += 1
    }
    if result.rebuild == nil && result.inputs.isEmpty { throw ToolFailure.message(usage()) }
    if result.inputs.count > 1 && (result.title != nil || result.author != nil) {
        throw ToolFailure.message("--title and --author can only be used with one PDF")
    }
    return result
}

func cleanSpaces(_ value: String) -> String {
    value.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func slug(_ value: String) -> String {
    let folded = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    let replaced = folded.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression)
        .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        .lowercased()
    return replaced.isEmpty ? "book" : replaced
}

func html(_ value: String) -> String {
    value.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&quot;")
}

func isoNow() -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.string(from: Date())
}

func render(_ page: PDFPage, dpi: CGFloat) throws -> CGImage {
    let bounds = page.bounds(for: .cropBox)
    let target = NSSize(width: max(1, bounds.width * dpi / 72), height: max(1, bounds.height * dpi / 72))
    let image = page.thumbnail(of: target, for: .cropBox)
    var rect = NSRect(origin: .zero, size: image.size)
    guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
        throw ToolFailure.message("Could not render PDF page")
    }
    return cgImage
}

func writeJPEG(_ page: PDFPage, to url: URL, maxDimension: CGFloat) throws {
    let bounds = page.bounds(for: .cropBox)
    let scale = maxDimension / max(bounds.width, bounds.height)
    let image = page.thumbnail(of: NSSize(width: bounds.width * scale, height: bounds.height * scale), for: .cropBox)
    var rect = NSRect(origin: .zero, size: image.size)
    guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil),
          let data = NSBitmapImageRep(cgImage: cgImage).representation(using: .jpeg, properties: [.compressionFactor: 0.84]) else {
        throw ToolFailure.message("Could not create review image")
    }
    try data.write(to: url, options: .atomic)
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw ToolFailure.message("Could not create OCR image")
    }
    try data.write(to: url, options: .atomic)
}

func readingOrder(_ input: [OCRLine]) -> ([OCRLine], Bool) {
    let left = input.filter { $0.x + $0.width / 2 < 0.47 && $0.width < 0.55 }
    let right = input.filter { $0.x + $0.width / 2 > 0.53 && $0.width < 0.55 }
    let spanning = input.filter { $0.width > 0.68 }
    let twoColumns = left.count >= 3 && right.count >= 3 && spanning.count <= 2
    func topFirst(_ a: OCRLine, _ b: OCRLine) -> Bool {
        let topA = a.y + a.height
        let topB = b.y + b.height
        if abs(topA - topB) > max(a.height, b.height) * 0.45 { return topA > topB }
        return a.x < b.x
    }
    if twoColumns {
        let headings = spanning.sorted(by: topFirst)
        let orderedLeft = input.filter { $0.width <= 0.68 && $0.x + $0.width / 2 < 0.5 }.sorted(by: topFirst)
        let orderedRight = input.filter { $0.width <= 0.68 && $0.x + $0.width / 2 >= 0.5 }.sorted(by: topFirst)
        return (headings + orderedLeft + orderedRight, true)
    }
    return (input.sorted(by: topFirst), false)
}

func paragraphs(from lines: [OCRLine]) -> [String] {
    guard !lines.isEmpty else { return [] }
    let heights = lines.map(\.height).sorted()
    let medianHeight = heights[heights.count / 2]
    var result: [String] = []
    var current = ""
    var previous: OCRLine?
    func appendLine(_ text: String) {
        guard !text.isEmpty else { return }
        if current.isEmpty { current = text; return }
        if current.hasSuffix("-") && text.first?.isLowercase == true {
            current.removeLast(); current += text
        } else { current += " " + text }
    }
    for line in lines {
        let text = cleanSpaces(line.text)
        guard !text.isEmpty else { continue }
        var newParagraph = false
        if let previous {
            let gap = previous.y - (line.y + line.height)
            let columnReset = line.y > previous.y + medianHeight * 2
            let indentedAfterGap = line.x - previous.x > 0.045 && gap > medianHeight * 0.9
            let hintedBreak = line.paragraphHint != nil && previous.paragraphHint != nil && line.paragraphHint != previous.paragraphHint
            newParagraph = hintedBreak || gap > medianHeight * 1.55 || columnReset || indentedAfterGap
        }
        if newParagraph && !current.isEmpty { result.append(current); current = "" }
        appendLine(text)
        previous = line
    }
    if !current.isEmpty { result.append(current) }
    return result
}

func nativeParagraphs(_ source: String) -> [String] {
    let normalized = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    let blocks = normalized.components(separatedBy: "\n\n").map {
        cleanSpaces($0.replacingOccurrences(of: "\n", with: " "))
    }.filter { !$0.isEmpty }
    return blocks.isEmpty ? [cleanSpaces(normalized)] : blocks
}

func recognize(_ image: CGImage, language: String, threshold: Float) throws -> ([OCRLine], [String], Bool) {
    func perform(languages: [String]) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = languages
        request.minimumTextHeight = 0.005
        try VNImageRequestHandler(cgImage: image, orientation: .up, options: [:]).perform([request])
        return request.results ?? []
    }
    let observations: [VNRecognizedTextObservation]
    do { observations = try perform(languages: [language]) }
    catch { observations = try perform(languages: ["en-US"]) }
    var raw: [OCRLine] = []
    var warnings: [String] = []
    for observation in observations {
        let candidates = observation.topCandidates(3)
        guard let best = candidates.first else { continue }
        let box = observation.boundingBox
        raw.append(OCRLine(text: best.string, confidence: best.confidence,
                           alternatives: candidates.dropFirst().map(\.string),
                           x: box.origin.x, y: box.origin.y, width: box.size.width, height: box.size.height))
        if best.confidence < threshold {
            warnings.append(String(format: "Low confidence %.2f: %@", best.confidence, best.string))
        }
        if box.minX < 0.006 || box.maxX > 0.994 { warnings.append("Text touches a horizontal page edge: \(best.string)") }
        if best.string.range(of: "[\\[\\]{}|�]", options: .regularExpression) != nil {
            warnings.append("Unusual OCR character: \(best.string)")
        }
    }
    let (ordered, columns) = readingOrder(raw)
    if columns { warnings.append("Possible two-column page: verify reading order") }
    return (ordered, warnings, columns)
}

func executable(named name: String) -> String? {
    let fm = FileManager.default
    let fixed = ["/opt/homebrew/bin/\(name)", "/usr/local/bin/\(name)", "/usr/bin/\(name)"]
    if let found = fixed.first(where: { fm.isExecutableFile(atPath: $0) }) { return found }
    for directory in (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":") {
        let candidate = String(directory) + "/" + name
        if fm.isExecutableFile(atPath: candidate) { return candidate }
    }
    return nil
}

func tesseractLanguage(_ visionLanguage: String) -> String {
    let prefix = visionLanguage.lowercased().split(separator: "-").first.map(String.init) ?? "en"
    return ["en":"eng", "fr":"fra", "de":"deu", "es":"spa", "it":"ita", "pt":"por", "nl":"nld"].first { $0.key == prefix }?.value ?? prefix
}

func recognizeWithTesseract(_ image: CGImage, language: String, threshold: Float, temporaryBase: URL) throws -> ([OCRLine], [String], Bool) {
    guard let binary = executable(named: "tesseract") else {
        throw ToolFailure.message("Apple Vision OCR failed and Tesseract is not installed. Install it once with: brew install tesseract")
    }
    let imageURL = temporaryBase.appendingPathExtension("png")
    let tsvURL = temporaryBase.appendingPathExtension("tsv")
    try writePNG(image, to: imageURL)
    defer {
        try? FileManager.default.removeItem(at: imageURL)
        try? FileManager.default.removeItem(at: tsvURL)
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: binary)
    process.arguments = [imageURL.path, temporaryBase.path, "-l", tesseractLanguage(language), "--psm", "3", "tsv"]
    let errorPipe = Pipe(); process.standardError = errorPipe
    try process.run(); process.waitUntilExit()
    if process.terminationStatus != 0 {
        let message = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        throw ToolFailure.message("Tesseract failed: \(message)")
    }
    let data = try String(contentsOf: tsvURL, encoding: .utf8)
    struct Aggregate { var words: [String] = []; var confidence: Float = 0; var count = 0; var left = Int.max; var top = Int.max; var right = 0; var bottom = 0; var paragraphKey = "" }
    var groups: [String: Aggregate] = [:]
    var order: [String] = []
    for row in data.split(separator: "\n").dropFirst() {
        let columns = row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard columns.count >= 12, columns[0] == "5", let left = Int(columns[6]), let top = Int(columns[7]),
              let width = Int(columns[8]), let height = Int(columns[9]), let confidence = Float(columns[10]) else { continue }
        let word = cleanSpaces(columns[11]); guard !word.isEmpty else { continue }
        let key = columns[1...4].joined(separator: ":")
        if groups[key] == nil {
            var created = Aggregate(); created.paragraphKey = columns[1...3].joined(separator: ":")
            groups[key] = created; order.append(key)
        }
        var group = groups[key]!
        group.words.append(word); group.confidence += max(0, confidence); group.count += 1
        group.left = min(group.left, left); group.top = min(group.top, top)
        group.right = max(group.right, left + width); group.bottom = max(group.bottom, top + height)
        groups[key] = group
    }
    let imageWidth = Double(image.width), imageHeight = Double(image.height)
    var lines: [OCRLine] = []
    var warnings: [String] = ["Apple Vision was unavailable; used the offline Tesseract fallback"]
    for key in order {
        guard let group = groups[key], group.count > 0 else { continue }
        let text = group.words.joined(separator: " ")
        let confidence = group.confidence / Float(group.count) / 100
        let line = OCRLine(text: text, confidence: confidence, alternatives: [],
                           x: Double(group.left) / imageWidth,
                           y: 1 - Double(group.bottom) / imageHeight,
                           width: Double(group.right - group.left) / imageWidth,
                           height: Double(group.bottom - group.top) / imageHeight,
                           paragraphHint: group.paragraphKey)
        lines.append(line)
        if confidence < threshold { warnings.append(String(format: "Low confidence %.2f: %@", confidence, text)) }
        if line.x < 0.006 || line.x + line.width > 0.994 { warnings.append("Text touches a horizontal page edge: \(text)") }
    }
    let (ordered, columns) = readingOrder(lines)
    if columns { warnings.append("Possible two-column page: verify reading order") }
    return (ordered, warnings, columns)
}

func pdfFiles(from inputs: [URL], recursive: Bool) throws -> [URL] {
    let fm = FileManager.default
    var result: [URL] = []
    for input in inputs {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: input.path, isDirectory: &isDir) else { throw ToolFailure.message("Input not found: \(input.path)") }
        if !isDir.boolValue {
            if input.pathExtension.lowercased() == "pdf" { result.append(input) }
        } else if recursive, let iterator = fm.enumerator(at: input, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let file as URL in iterator where file.pathExtension.lowercased() == "pdf" { result.append(file) }
        } else {
            result += try fm.contentsOfDirectory(at: input, includingPropertiesForKeys: [.isRegularFileKey])
                .filter { $0.pathExtension.lowercased() == "pdf" }
        }
    }
    return Array(Set(result.map(\.standardizedFileURL))).sorted { $0.path < $1.path }
}

func writeJSON(_ draft: BookDraft, to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try encoder.encode(draft).write(to: url, options: .atomic)
}

func process(_ pdfURL: URL, options: Options) throws -> URL {
    guard let document = PDFDocument(url: pdfURL), document.pageCount > 0 else { throw ToolFailure.message("Could not open PDF: \(pdfURL.path)") }
    let attrs = document.documentAttributes ?? [:]
    let metadataTitle = attrs[PDFDocumentAttribute.titleAttribute] as? String
    let metadataAuthor = attrs[PDFDocumentAttribute.authorAttribute] as? String
    let title = cleanSpaces(options.title ?? metadataTitle ?? pdfURL.deletingPathExtension().lastPathComponent)
    let author = cleanSpaces(options.author ?? metadataAuthor ?? "")
    let bookDir = options.output.appendingPathComponent(slug(title))
    let pagesDir = bookDir.appendingPathComponent("pages")
    try FileManager.default.createDirectory(at: pagesDir, withIntermediateDirectories: true)
    var pages: [OCRPage] = []
    print("Processing \(pdfURL.lastPathComponent) (\(document.pageCount) pages)")
    for index in 0..<document.pageCount {
        guard let page = document.page(at: index) else { continue }
        let pageNumber = index + 1
        try writeJPEG(page, to: pagesDir.appendingPathComponent(String(format: "page-%03d.jpg", pageNumber)), maxDimension: options.reviewWidth)
        let embedded = cleanSpaces(page.string ?? "")
        let output: OCRPage
        if options.preferNativeText && embedded.count >= 40 {
            output = OCRPage(page: pageNumber, sourceMode: "embedded-text", lines: [], paragraphs: nativeParagraphs(page.string ?? ""), warnings: [])
        } else {
            let rendered = try render(page, dpi: options.dpi)
            let recognition: ([OCRLine], [String], Bool)
            do {
                if visionUnavailable { throw ToolFailure.message("Apple Vision unavailable in this execution environment") }
                recognition = try recognize(rendered, language: options.language, threshold: options.confidence)
            } catch {
                if !visionUnavailable {
                    visionUnavailable = true
                    fputs("Apple Vision OCR is unavailable here; switching this run to the offline Tesseract fallback.\n", stderr)
                }
                let tempBase = pagesDir.appendingPathComponent(String(format: ".ocr-%03d", pageNumber))
                recognition = try recognizeWithTesseract(rendered, language: options.language, threshold: options.confidence, temporaryBase: tempBase)
            }
            let (lines, foundWarnings, _) = recognition
            var warnings = foundWarnings
            let built = paragraphs(from: lines)
            if built.isEmpty && pageNumber > 1 { warnings.append("No text recognised on this page") }
            output = OCRPage(page: pageNumber, sourceMode: "apple-vision", lines: lines, paragraphs: built, warnings: warnings)
        }
        pages.append(output)
        print("  page \(pageNumber): \(output.paragraphs.count) paragraphs, \(output.warnings.count) warnings")
    }
    let draft = BookDraft(toolVersion: toolVersion, sourcePDF: pdfURL.path, title: title, author: author,
                          language: options.language, createdAt: isoNow(), pages: pages)
    let jsonURL = bookDir.appendingPathComponent("\(slug(title)).ocr.json")
    try writeJSON(draft, to: jsonURL)
    try buildOutputs(draft: draft, jsonURL: jsonURL, bookDir: bookDir)
    return bookDir
}

func stylesheet() -> String {
    """
    @charset "UTF-8";
    html{-webkit-text-size-adjust:100%}body{margin:5%;font-family:serif;line-height:1.5;color:#111;background:#fff}main{max-width:42em;margin:0 auto}header{margin:18vh 0 3em;text-align:center;break-after:page;page-break-after:always}h1{margin:0 0 .4em;font-size:2.2em;line-height:1.15}.byline{font-style:italic;text-indent:0}p{margin:0 0 .8em;orphans:2;widows:2}section p+p{text-indent:1.2em}[epub|type~="pagebreak"]{display:block;height:0;overflow:hidden}.cover-page{margin:0;padding:0}.cover{position:relative;width:100%;margin:0 auto;text-align:center}.cover img{display:block;width:100%;height:auto}.cover-title{position:absolute;top:4%;left:6%;right:6%;padding:.7em;color:#2d1607;background:rgba(255,245,214,.86);border-radius:.25em}.cover-title h1{font-size:2em}.cover-title p{margin:0;font-size:1.15em}@media(prefers-color-scheme:dark){body{color:#eee;background:#111}}
    """
}

func run(_ executable: String, _ arguments: [String], cwd: URL? = nil) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.currentDirectoryURL = cwd
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run(); process.waitUntilExit()
    let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    if process.terminationStatus != 0 { throw ToolFailure.message("Command failed: \(output)") }
}

func validateEPUB(_ epub: URL) -> String {
    let env = ProcessInfo.processInfo.environment
    guard let jar = env["STORYTELLER_EPUBCHECK_JAR"], FileManager.default.fileExists(atPath: jar) else {
        return "Structural ZIP validation passed. EPUBCheck not run because its bundled JAR was unavailable."
    }
    let candidates = [env["JAVA_HOME"].map { "\($0)/bin/java" }, "/opt/homebrew/opt/openjdk/bin/java", "/usr/bin/java"].compactMap { $0 }
    guard let java = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
        return "Structural ZIP validation passed. EPUBCheck not run because Java was unavailable."
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: java)
    process.arguments = ["-jar", jar, epub.path]
    let pipe = Pipe(); process.standardOutput = pipe; process.standardError = pipe
    do {
        try process.run(); process.waitUntilExit()
        let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return "EPUBCheck exit status: \(process.terminationStatus)\n\(text)"
    } catch { return "Structural ZIP validation passed. EPUBCheck failed to launch: \(error.localizedDescription)" }
}

func reviewHTML(draft: BookDraft, validation: String, to url: URL) throws {
    let blocks = draft.pages.map { page -> String in
        let warnings = page.warnings.isEmpty ? "<p class=\"ok\">No automatic warnings.</p>" : "<ul>" + page.warnings.map { "<li>\(html($0))</li>" }.joined() + "</ul>"
        let text = page.paragraphs.map(html).joined(separator: "\n\n")
        return "<section><h2>Page \(page.page)</h2><div class=\"grid\"><img src=\"pages/\(String(format: "page-%03d.jpg", page.page))\" alt=\"Page \(page.page)\"/><div>\(warnings)<pre>\(text)</pre></div></div></section>"
    }.joined(separator: "\n")
    let content = """
    <!doctype html><html lang="en"><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/><title>OCR review - \(html(draft.title))</title><style>body{font:16px/1.45 system-ui;margin:2rem;color:#1d1d1f}main{max-width:1200px;margin:auto}.grid{display:grid;grid-template-columns:minmax(300px,1fr) minmax(300px,1fr);gap:1.5rem;align-items:start}img{width:100%;height:auto;border:1px solid #bbb}section{border-top:2px solid #ddd;padding:1.5rem 0}pre{white-space:pre-wrap;font:16px/1.5 Georgia,serif;background:#f6f6f6;padding:1rem}.ok{color:#176b2c}li{color:#8a3300}@media(max-width:750px){.grid{grid-template-columns:1fr}}</style></head><body><main><h1>OCR review: \(html(draft.title))</h1><p>Source: \(html(draft.sourcePDF))</p><h2>Validation</h2><pre>\(html(validation))</pre>\(blocks)</main></body></html>
    """
    try content.write(to: url, atomically: true, encoding: .utf8)
}

func buildOutputs(draft: BookDraft, jsonURL: URL, bookDir: URL) throws {
    let fm = FileManager.default
    let stem = slug(draft.title)
    let stage = bookDir.appendingPathComponent(".epub-stage")
    if fm.fileExists(atPath: stage.path) { try fm.removeItem(at: stage) }
    let metaInf = stage.appendingPathComponent("META-INF")
    let epub = stage.appendingPathComponent("EPUB")
    let textDir = epub.appendingPathComponent("text")
    let styleDir = epub.appendingPathComponent("styles")
    let imageDir = epub.appendingPathComponent("images")
    for dir in [metaInf, textDir, styleDir, imageDir] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
    try Data("application/epub+zip".utf8).write(to: stage.appendingPathComponent("mimetype"))
    let container = """
    <?xml version="1.0" encoding="UTF-8"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="EPUB/package.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
    """
    try container.write(to: metaInf.appendingPathComponent("container.xml"), atomically: true, encoding: .utf8)
    let coverSource = bookDir.appendingPathComponent("pages/page-001.jpg")
    guard fm.fileExists(atPath: coverSource.path) else { throw ToolFailure.message("Missing cover page image") }
    try fm.copyItem(at: coverSource, to: imageDir.appendingPathComponent("cover.jpg"))
    let pageItems = draft.pages.map { "<li><a href=\"text/story.xhtml#page-\($0.page)\">\($0.page)</a></li>" }.joined()
    let nav = """
    <?xml version="1.0" encoding="UTF-8"?><!DOCTYPE html><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="\(html(draft.language))" xml:lang="\(html(draft.language))"><head><title>Contents</title><link rel="stylesheet" href="styles/stylesheet.css" type="text/css"/></head><body><nav epub:type="toc"><h1>Contents</h1><ol><li><a href="text/story.xhtml">\(html(draft.title))</a></li></ol></nav><nav epub:type="page-list" hidden="hidden"><h2>Original pages</h2><ol>\(pageItems)</ol></nav></body></html>
    """
    try nav.write(to: epub.appendingPathComponent("nav.xhtml"), atomically: true, encoding: .utf8)
    let authorMarkup = draft.author.isEmpty ? "" : "<p>\(html(draft.author))</p>"
    let cover = """
    <?xml version="1.0" encoding="UTF-8"?><!DOCTYPE html><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="\(html(draft.language))" xml:lang="\(html(draft.language))"><head><title>\(html(draft.title))</title><link rel="stylesheet" href="../styles/stylesheet.css" type="text/css"/></head><body class="cover-page" epub:type="cover"><div class="cover"><img src="../images/cover.jpg" alt="First page of \(html(draft.title))"/><div class="cover-title"><h1>\(html(draft.title))</h1>\(authorMarkup)</div></div></body></html>
    """
    try cover.write(to: textDir.appendingPathComponent("cover.xhtml"), atomically: true, encoding: .utf8)
    let sections = draft.pages.map { page in
        let ps = page.paragraphs.map { "<p>\(html($0))</p>" }.joined()
        return "<section aria-label=\"Original page \(page.page)\"><span id=\"page-\(page.page)\" epub:type=\"pagebreak\" role=\"doc-pagebreak\" aria-label=\"\(page.page)\"></span>\(ps)</section>"
    }.joined()
    let byline = draft.author.isEmpty ? "" : "<p class=\"byline\">\(html(draft.author))</p>"
    let story = """
    <?xml version="1.0" encoding="UTF-8"?><!DOCTYPE html><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="\(html(draft.language))" xml:lang="\(html(draft.language))"><head><title>\(html(draft.title))</title><link rel="stylesheet" href="../styles/stylesheet.css" type="text/css"/></head><body epub:type="bodymatter"><main epub:type="chapter"><header><h1>\(html(draft.title))</h1>\(byline)</header>\(sections)</main></body></html>
    """
    try story.write(to: textDir.appendingPathComponent("story.xhtml"), atomically: true, encoding: .utf8)
    try stylesheet().write(to: styleDir.appendingPathComponent("stylesheet.css"), atomically: true, encoding: .utf8)
    let creator = draft.author.isEmpty ? "" : "<dc:creator>\(html(draft.author))</dc:creator>"
    let opf = """
    <?xml version="1.0" encoding="UTF-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="pub-id" xml:lang="\(html(draft.language))"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="pub-id">urn:uuid:\(UUID().uuidString.lowercased())</dc:identifier><dc:title>\(html(draft.title))</dc:title>\(creator)<dc:language>\(html(draft.language))</dc:language><dc:source>\(html(draft.sourcePDF))</dc:source><meta property="dcterms:modified">\(isoNow())</meta><meta property="schema:accessMode">textual</meta><meta property="schema:accessModeSufficient">textual</meta><meta property="schema:accessibilityFeature">readingOrder</meta><meta property="schema:accessibilityFeature">structuralNavigation</meta><meta property="schema:accessibilityFeature">displayTransformability</meta><meta name="cover" content="cover-image"/></metadata><manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="cover" href="text/cover.xhtml" media-type="application/xhtml+xml"/><item id="story" href="text/story.xhtml" media-type="application/xhtml+xml"/><item id="css" href="styles/stylesheet.css" media-type="text/css"/><item id="cover-image" href="images/cover.jpg" media-type="image/jpeg" properties="cover-image"/></manifest><spine><itemref idref="cover"/><itemref idref="story"/></spine></package>
    """
    try opf.write(to: epub.appendingPathComponent("package.opf"), atomically: true, encoding: .utf8)
    let epubURL = bookDir.appendingPathComponent("\(stem).epub")
    if fm.fileExists(atPath: epubURL.path) { try fm.removeItem(at: epubURL) }
    try run("/usr/bin/zip", ["-X0", epubURL.path, "mimetype"], cwd: stage)
    try run("/usr/bin/zip", ["-Xr9D", epubURL.path, "META-INF", "EPUB"], cwd: stage)
    try run("/usr/bin/unzip", ["-t", epubURL.path], cwd: bookDir)
    let validation = validateEPUB(epubURL)
    try reviewHTML(draft: draft, validation: validation, to: bookDir.appendingPathComponent("\(stem).review.html"))
    try validation.write(to: bookDir.appendingPathComponent("\(stem).validation.txt"), atomically: true, encoding: .utf8)
    try writeJSON(draft, to: jsonURL)
    try fm.removeItem(at: stage)
    print("Created \(epubURL.path)")
    print(validation.trimmingCharacters(in: .whitespacesAndNewlines))
}

func rebuild(_ jsonURL: URL) throws {
    let draft = try JSONDecoder().decode(BookDraft.self, from: Data(contentsOf: jsonURL))
    try buildOutputs(draft: draft, jsonURL: jsonURL, bookDir: jsonURL.deletingLastPathComponent())
}

do {
    let options = try parseOptions()
    if let rebuildURL = options.rebuild { try rebuild(rebuildURL) }
    else {
        try FileManager.default.createDirectory(at: options.output, withIntermediateDirectories: true)
        let files = try pdfFiles(from: options.inputs, recursive: options.recursive)
        guard !files.isEmpty else { throw ToolFailure.message("No PDF files found") }
        var failures = 0
        for file in files {
            do { _ = try process(file, options: options) }
            catch { failures += 1; fputs("Failed \(file.lastPathComponent): \(error.localizedDescription)\n", stderr) }
        }
        if failures > 0 { exit(1) }
    }
} catch {
    fputs("Error: \(error.localizedDescription)\n", stderr)
    exit(1)
}
