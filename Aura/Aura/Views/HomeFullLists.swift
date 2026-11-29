import SwiftUI

// MARK: - Full Albums List

struct AlbumsFullListView: View {
    let title: String
    let listType: String

    @EnvironmentObject private var serverManager: ServerManager
    @State private var albums: [Album] = []
    @State private var isLoading = true
    @State private var offset = 0
    private let pageSize = 40

    let columns = [AuraGridItem(.adaptive(minimum: 160 * Pad.scale), spacing: 16)]

    var body: some View {
        ScrollView {
            if isLoading && albums.isEmpty {
                SkeletonAlbumGrid(count: 8)
                    .padding(.top, 16)
            } else {
                AuraLazyVGrid(columns: columns, spacing: 16) {
                    ForEach(albums) { album in
                        AlbumCardView(album: album)
                        .onAppear {
                            if album.id == albums.last?.id {
                                Task { await loadMore() }
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 80 + BottomChrome.shared.cardInset)
            }
        }
        .auraScrollIndicatorsHidden()
        .auraNavigationTitle(LocalizedStringKey(title))
        .auraNavigationBarTitleDisplayMode(.inline)
        .auraTask { await loadAlbums() }
    }

    private func loadAlbums() async {
        guard let server = serverManager.currentServer else { return }
        // The first page drawn from the phone at once; the server's page below replaces it.
        if listType != "random", let local = LibraryIndex.shared.albums(sortedBy: listType), !local.isEmpty {
            albums = Array(local.prefix(pageSize))
            isLoading = false
        }
        do {
            let result = try await SubsonicClient.shared.getAlbumList2(server: server, type: listType, size: pageSize, offset: 0)
            await MainActor.run {
                albums = result
                offset = result.count
                isLoading = false
            }
        } catch {
            await MainActor.run { isLoading = false }
        }
    }

    private func loadMore() async {
        guard let server = serverManager.currentServer else { return }
        do {
            let result = try await SubsonicClient.shared.getAlbumList2(server: server, type: listType, size: pageSize, offset: offset)
            if !result.isEmpty {
                await MainActor.run {
                    albums.append(contentsOf: result)
                    offset += result.count
                }
            }
        } catch { AppLogger.shared.log("❌ Load more albums failed: \(error.localizedDescription)") }
    }
}

// MARK: - Full Artists List

struct ArtistsListView: View {
    @EnvironmentObject private var serverManager: ServerManager
    @State private var artists: [Artist] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                List {
                    ForEach(0..<12, id: \.self) { _ in
                        SkeletonArtistRow()
                    }
                }
                .listStyle(.plain)
                .auraScrollContentBackgroundHidden()
                .background(Color.themeBg)
                .auraScrollIndicatorsHidden()
            } else {
                List(artists) { artist in
                    auraNavigationLink(value: artist, destination: {
                        ArtistDetailView(artistId: $0.id, artistName: $0.name, coverArt: $0.coverArt)
                    }) {
                        HStack(spacing: 12) {
                            CoverArtImage(coverArt: artist.coverArt, size: 44 * Pad.scale, cornerRadius: 22 * Pad.scale)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(artist.name).font(.subheadline.weight(.medium))
                                if let count = artist.albumCount {
                                    Text("\(count) albums").font(.caption).auraForegroundColor(.secondary)
                                }
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .auraScrollContentBackgroundHidden()
                .background(Color.themeBg)
                .auraScrollIndicatorsHidden()
                .endsAboveBottomChrome()
            }
        }
        .auraNavigationTitle("Favorite Artists")
        .auraNavigationBarTitleDisplayMode(.inline)
        .auraTask { await loadArtists() }
    }

    private func loadArtists() async {
        guard let server = serverManager.currentServer else { return }
        // The favourites the phone holds show at once; the server's list replaces them.
        if artists.isEmpty, let local = LibraryIndex.shared.artists?.filter({ $0.starred != nil }), !local.isEmpty {
            artists = local
            isLoading = false
        }
        do {
            let starred = try await SubsonicClient.shared.getStarred2(server: server)
            await MainActor.run {
                artists = starred.artist ?? []
                isLoading = false
            }
        } catch {
            await MainActor.run { isLoading = false }
        }
    }
}
