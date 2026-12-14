//
//  BibleBrowserView.swift
//  Lampstand
//
//  Created by Israel Manzo on 6/10/26.
//

import SwiftUI

struct BibleBrowserView: View {
    @StateObject private var viewModel: BibleBrowserViewModel
    private let versions = ["en-asv", "en-kjv"]
    @State private var isShowingSearch = false
    @State private var pendingScrollToVerse: Int?
    @State private var highlightedVerse: Int?
    @State private var isShowingBookmarks = false
    @ObservedObject private var bookmarkStore = BookmarkStore.shared

    @AppStorage("lampstand.appearance")
    private var appearanceRawValue: String = LampstandAppearance.system.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(networkManager: NetworkManagerProtocol = NetworkManager(), verseStore: VerseStoreProtocol? = nil) {
        self._viewModel = StateObject(
            wrappedValue: BibleBrowserViewModel(
                networkManager: networkManager,
                verseStore: verseStore
            )
        )
    }

    init() {
        self.init(networkManager: NetworkManager(), verseStore: nil)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [
                        LampstandTheme.Palette.parchment,
                        LampstandTheme.Palette.parchmentTint
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading) {
                            BookVersionPicker(viewModel: viewModel)

                            if viewModel.selectedBook == nil {
                                unavailableContent()
                            } else {
                                SelectedChapterHeaderView(viewMode: viewModel, previous: {
                                    viewModel.goToPreviousChapter()
                                }, next: {
                                    viewModel.goToNextChapter()
                                })
                                .padding(.horizontal, 4)

                                if viewModel.isLoading {
                                    LoadingResultView(message: "Loading chapter…")
                                        .lampstandLoadingStatus("Loading chapter", isLoading: true)
                                        .frame(maxWidth: .infinity)
                                        .padding(.top, 24)
                                } else if let message = viewModel.errorMessage, viewModel.verses.isEmpty {
                                    ContentUnavailableView(
                                        "Couldn’t load chapter",
                                        systemImage: "exclamationmark.triangle",
                                        description: Text(message)
                                    )
                                    .padding(.top, 24)
                                } else {
                                    VStack(alignment: .leading, spacing: 2) {
                                        ForEach(viewModel.verses, id: \.id) { verse in
                                            VerseRow(
                                                bookName: viewModel.selectedBook?.name,
                                                chapter: viewModel.selectedChapter,
                                                verseNumber: verse.verse,
                                                text: verse.text,
                                                isHighlighted: highlightedVerse == verse.verse,
                                                isBookmarked: bookmarkStore.isBookmarked(
                                                    book: viewModel.selectedBook?.name ?? "",
                                                    chapter: viewModel.selectedChapter,
                                                    verse: verse.verse,
                                                    version: viewModel.version
                                                ),
                                                onToggleBookmark: {
                                                    guard let book = viewModel.selectedBook?.name else { return }
                                                    bookmarkStore.toggle(
                                                        BibleBookmark(
                                                            book: book,
                                                            chapter: viewModel.selectedChapter,
                                                            verse: verse.verse,
                                                            text: verse.text,
                                                            version: viewModel.version
                                                        )
                                                    )
                                                }
                                            )
                                            .id(verse.verse)
                                        }
                                    }
                                    .padding(.horizontal, 0)
                                    .padding(.bottom, 32)
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.top, 10)
                    }
                    .scrollContentBackground(.hidden)
                    .accessibilityRotor("Verses") {
                        ForEach(viewModel.verses, id: \.id) { verse in
                            AccessibilityRotorEntry("Verse \(verse.verse)", id: verse.verse) {
                                pendingScrollToVerse = verse.verse
                                highlightedVerse = verse.verse
                                scrollToVerse(verse.verse, proxy: proxy)
                            }
                        }
                    }
                    .onChange(of: viewModel.verses.count) { _, _ in
                        guard let target = pendingScrollToVerse else { return }
                        pendingScrollToVerse = nil
                        highlightedVerse = target
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            scrollToVerse(target, proxy: proxy)
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            if highlightedVerse == target {
                                highlightedVerse = nil
                            }
                        }
                    }
                }
            }
            .navigationTitle(viewModel.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isShowingSearch = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search")
                    .accessibilityHint("Find a specific Bible verse")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(
                            "Version",
                            selection: Binding(
                                get: { viewModel.version },
                                set: { viewModel.userSelectedVersion($0) }
                            )
                        ) {
                            ForEach(versions, id: \.self) { version in
                                Text(version.uppercased())
                                    .tag(version)
                                    .accessibilityLabel(LampstandAccessibility.spokenVersion(version))
                            }
                        }

                        Divider()

                        Picker("Appearance", selection: $appearanceRawValue) {
                            ForEach(LampstandAppearance.allCases, id: \.self) { option in
                                Label(option.title, systemImage: option.systemImage)
                                    .tag(option.rawValue)
                            }
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .lampstandSettingsMenuLabel()
                }

                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        viewModel.goToPreviousChapter()
                    } label: {
                        Label("Previous", systemImage: "chevron.left")
                    }
                    .disabled(viewModel.selectedChapter <= viewModel.chapterRange.lowerBound)

                    Spacer()

                    Text("\(viewModel.selectedBook?.name ?? "Lampstand") · Chapter \(viewModel.selectedChapter)")
                        .font(LampstandTheme.Typography.caption)
                        .foregroundStyle(LampstandTheme.Palette.inkSecondary)
                        .lineLimit(1)

                    Spacer()

                    Button {
                        viewModel.goToNextChapter()
                    } label: {
                        Label("Next", systemImage: "chevron.right")
                    }
                    .labelStyle(.titleAndIcon)
                    .disabled(viewModel.selectedChapter >= viewModel.chapterRange.upperBound)
                }

                ToolbarItem(placement: .bottomBar) {
                    Button {
                        isShowingBookmarks.toggle()
                    } label: {
                        Label("Bookmarks", systemImage: "bookmark")
                    }
                    .accessibilityLabel("Bookmarks")
                    .accessibilityHint("View and navigate to your saved verses")
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(LampstandTheme.Palette.parchment, for: .navigationBar)
            .onChange(of: viewModel.isLoading) { _, isLoading in
                if isLoading {
                    LampstandAccessibility.announce("Loading chapter")
                }
            }
            .onChange(of: highlightedVerse) { _, verse in
                guard let verse, let book = viewModel.selectedBook?.name else { return }
                LampstandAccessibility.announce(
                    "Highlighted \(LampstandAccessibility.verseReference(book: book, chapter: viewModel.selectedChapter, verse: verse))"
                )
            }
        }
        .task {
            viewModel.fetchSelectedChapter()
        }
        .sheet(isPresented: $isShowingSearch) {
            NavigationStack {
                SearchBookView(
                    initialBook: viewModel.selectedBook?.name ?? "",
                    initialChapter: viewModel.selectedChapter,
                    initialVerse: nil,
                    initialVersion: viewModel.version
                ) { book, chapter, verse, version in
                    viewModel.navigateTo(bookName: book, chapter: chapter, version: version)
                    pendingScrollToVerse = verse
                }
            }
        }
        .sheet(isPresented: $isShowingBookmarks) {
            BookmarksView(store: bookmarkStore) { bookmark in
                viewModel.navigateTo(
                    bookName: bookmark.book,
                    chapter: bookmark.chapter,
                    version: bookmark.version
                )
                pendingScrollToVerse = bookmark.verse
            }
        }
    }

    private func scrollToVerse(_ verse: Int, proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(verse, anchor: .top)
        } else {
            withAnimation(.easeInOut) {
                proxy.scrollTo(verse, anchor: .top)
            }
        }
    }
    
    private func unavailableContent() -> some View {
        ContentUnavailableView(
            "Select a book",
            systemImage: "book",
            description: Text("Pick a book from the menu to start reading.")
        )
    }
}

#if DEBUG
private final class BibleBrowserPreviewNetworkManager: NetworkManagerProtocol {
    func fetchChapter(book: String, chapter: Int, version: String) async throws -> [Verse] {
        let verses = [
            Verse(book: book, chapter: chapter, verse: 1, text: "In the beginning God created the heavens and the earth."),
            Verse(book: book, chapter: chapter, verse: 2, text: "And the earth was without form and void."),
            Verse(book: book, chapter: chapter, verse: 3, text: "And God said, Let there be light: and there was light."),
            Verse(book: book, chapter: chapter, verse: 4, text: "And God saw the light, that it was good."),
            Verse(book: book, chapter: chapter, verse: 5, text: "And God called the light Day, and the darkness he called Night.")
        ]
        return verses
    }

    func fetchChapterPage(book: String, chapter: Int, totalChapters: Int, version: String) async throws -> ChapterPage {
        let verses = try await fetchChapter(book: book, chapter: chapter, version: version)
        return ChapterPage(
            book: book,
            chapter: chapter,
            verses: verses,
            previousChapter: chapter > 1 ? chapter - 1 : nil,
            nextChapter: chapter < totalChapters ? chapter + 1 : nil
        )
    }

    func fetchVerse(book: String, chapter: Int, verse: Int, version: String) async throws -> Verse {
        Verse(book: book, chapter: chapter, verse: verse, text: "Preview verse text")
    }
}

private final class BibleBrowserPreviewVerseStore: VerseStoreProtocol {
    func fetchVerse(book: String, chapter: Int, verse: Int, version: String) async -> Verse? { nil }
    func fetchChapter(book: String, chapter: Int, version: String) async -> [Verse] { [] }
    func upsert(verse: Verse, bookFallback: String, version: String) async {}
    func upsert(verses: [Verse], bookFallback: String, chapter: Int, version: String) async {}
}

struct BibleBrowserView_Previews: PreviewProvider {
    static var previews: some View {
        BibleBrowserView(
            networkManager: BibleBrowserPreviewNetworkManager(),
            verseStore: BibleBrowserPreviewVerseStore()
        )
        .previewDisplayName("Bible Reader")
    }
}
#endif
