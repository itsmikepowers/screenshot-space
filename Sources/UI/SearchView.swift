import SwiftUI

private struct ScreenshotSearchResult: Identifiable {
    var id: URL { item.url }
    let item: ScreenshotItem
    let extractedText: String?
}

struct SearchView: View {
    @ObservedObject private var store = ScreenshotStore.shared
    @State private var query = ""
    @State private var results: [ScreenshotSearchResult] = []
    @State private var isSearching = false
    @AppStorage("searchViewMode") private var viewMode: String = "list"

    private var mode: ViewMode { ViewMode(rawValue: viewMode) ?? .list }
    private let columns = [GridItem(.adaptive(minimum: 200, maximum: 280), spacing: 16)]

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)

                TextField("Search screenshot text...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.headline)

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.borderless)
                }

                Button {
                    viewMode = mode == .grid ? "list" : "grid"
                } label: {
                    Image(systemName: mode == .grid ? "list.bullet" : "square.grid.2x2")
                }
                .buttonStyle(.borderless)
                .help(mode == .grid ? "Switch to list view" : "Switch to grid view")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Divider()

            // Results
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                emptyPrompt
            } else if isSearching {
                searchingState
            } else if results.isEmpty {
                noResults
            } else {
                resultsList
            }
        }
        .task(id: query) {
            await updateResults()
        }
        .onReceive(store.$totalScreenshotCount.dropFirst()) { _ in
            Task { await updateResults(skipDelay: true) }
        }
    }

    private func updateResults(skipDelay: Bool = false) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            isSearching = false
            return
        }

        isSearching = true
        if !skipDelay {
            do {
                try await Task.sleep(nanoseconds: 150_000_000)
            } catch {
                return
            }
        }
        let directory = ScreenshotManager.saveDirectory
        let matches = await Task.detached(priority: .userInitiated) {
            OCRProcessor.searchMatches(trimmed, in: directory)
        }.value
        guard !Task.isCancelled else { return }

        var matched = matches.compactMap { match -> ScreenshotSearchResult? in
            guard let item = store.item(forCanonicalPath: match.path, wordCount: match.wordCount) else { return nil }
            return ScreenshotSearchResult(item: item, extractedText: match.extractedText)
        }

        // Newly captured files can be searched by filename while OCR is pending.
        let existing = Set(matches.map(\.path))
        let filenameMatches = store.filenameMatches(trimmed, excluding: existing).map {
            ScreenshotSearchResult(item: $0, extractedText: nil)
        }
        matched.append(contentsOf: filenameMatches)
        results = matched
        isSearching = false
    }

    private var searchingState: some View {
        VStack(spacing: 12) {
            Spacer()
            ProgressView()
            Text("Searching…")
                .foregroundColor(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Empty Prompt

    private var emptyPrompt: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary.opacity(0.4))
            Text("Search Your Screenshots")
                .font(.title2.bold())
                .foregroundColor(.secondary)
            Text("Type to search text found inside your screenshots.\nNew images are indexed on-device while this window is open.")
                .font(.body)
                .foregroundColor(.secondary.opacity(0.7))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - No Results

    private var noResults: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary.opacity(0.4))
            Text("No Matches")
                .font(.title2.bold())
                .foregroundColor(.secondary)
            Text("No screenshots contain \"\(query)\".\nNew screenshots are indexed while this window is open.")
                .font(.body)
                .foregroundColor(.secondary.opacity(0.7))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Results List

    private var resultsList: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(results.count) result\(results.count == 1 ? "" : "s")")
                    .font(.headline)
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            Divider()

            ScrollView {
                if mode == .grid {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(results) { result in
                            searchGridItem(for: result)
                        }
                    }
                    .padding(20)
                } else {
                    LazyVStack(spacing: 1) {
                        ForEach(results) { result in
                            searchListItem(for: result)
                        }
                    }
                }
            }
        }
    }

    private func searchGridItem(for result: ScreenshotSearchResult) -> some View {
        ScreenshotCard(item: result.item, isSelected: false)
            .contentShape(Rectangle())
            .contextMenu {
                searchContextMenu(for: result)
            }
            .onTapGesture {
                ScreenshotPreviewWindowPresenter.present(item: result.item, store: store)
            }
            .draggable(result.item.url)
    }

    private func searchListItem(for result: ScreenshotSearchResult) -> some View {
        SearchResultRow(item: result.item, extractedText: result.extractedText, query: query)
            .contentShape(Rectangle())
            .contextMenu {
                searchContextMenu(for: result)
            }
            .onTapGesture {
                ScreenshotPreviewWindowPresenter.present(item: result.item, store: store)
            }
            .draggable(result.item.url)
    }

    @ViewBuilder
    private func searchContextMenu(for result: ScreenshotSearchResult) -> some View {
        Button("Copy to Clipboard") {
            store.copyToClipboard(result.item)
        }
        Button("Reveal in Finder") {
            store.revealInFinder(result.item)
        }
        if let text = result.extractedText, !text.isEmpty {
            Button("Copy Extracted Text") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
        }
    }
}

// MARK: - Search Result Row

struct SearchResultRow: View {
    let item: ScreenshotItem
    let extractedText: String?
    let query: String
    @State private var isHovering = false

    /// Find a snippet of extracted text around the first match.
    private var matchSnippet: String? {
        guard let text = extractedText else { return nil }
        let lowered = text.lowercased()
        let queryLowered = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard !queryLowered.isEmpty,
              let range = lowered.range(of: queryLowered) else { return nil }

        let matchStart = text.distance(from: text.startIndex, to: range.lowerBound)
        let snippetStart = max(0, matchStart - 40)
        let snippetEnd = min(text.count, matchStart + queryLowered.count + 60)

        let startIdx = text.index(text.startIndex, offsetBy: snippetStart)
        let endIdx = text.index(text.startIndex, offsetBy: snippetEnd)
        var snippet = String(text[startIdx..<endIdx])
            .replacingOccurrences(of: "\n", with: " ")

        if snippetStart > 0 { snippet = "..." + snippet }
        if snippetEnd < text.count { snippet = snippet + "..." }

        return snippet
    }

    var body: some View {
        HStack(spacing: 14) {
            // Thumbnail
            ThumbnailImage(url: item.url, maxPixelSize: 112)
                .aspectRatio(contentMode: .fill)
                .frame(width: 56, height: 42)
                .cornerRadius(6)
                .clipped()

            // Info
            VStack(alignment: .leading, spacing: 4) {
                Text(item.filename)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let snippet = matchSnippet {
                    Text(highlightedSnippet(snippet))
                        .font(.system(size: 12))
                        .lineLimit(2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // Metadata
            VStack(alignment: .trailing, spacing: 4) {
                Text(item.dateString)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                if let wc = item.wordCount, wc > 0 {
                    Text("\(wc) words")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary.opacity(0.7))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(isHovering ? Color(nsColor: .controlBackgroundColor) : Color.clear)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.1)) {
                isHovering = hovering
            }
        }
    }

    /// Returns an AttributedString with the query highlighted in bold + accent color.
    private func highlightedSnippet(_ snippet: String) -> AttributedString {
        var attributed = AttributedString(snippet)
        let queryLowered = query.lowercased().trimmingCharacters(in: .whitespaces)

        if let range = attributed.range(of: queryLowered, options: .caseInsensitive) {
            attributed[range].foregroundColor = .accentColor
            attributed[range].font = .system(size: 12, weight: .semibold)
        }

        return attributed
    }
}
