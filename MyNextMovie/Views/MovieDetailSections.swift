import SwiftUI

private let maximumCastMembers = 15
private let castPortraitSize: CGFloat = 88
private let providerLogoSize: CGFloat = 44
private let recommendationCardWidth: CGFloat = 160

struct MovieDetailSections: View {
    let details: MovieDetails

    var body: some View {
        VStack(alignment: .leading, spacing: spacingExtraLarge) {
            trailerSection
            castSection
            WatchProvidersSection(countryProviders: watchProviders(details, regionCode: watchRegionCode))
            recommendationsSection
        }
    }

    @ViewBuilder
    private var trailerSection: some View {
        if let url = trailerURL(details) {
            Link(destination: url) {
                Label("Watch Trailer", systemImage: "play.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var castSection: some View {
        let cast = Array(details.credits.cast.prefix(maximumCastMembers))
        if !cast.isEmpty {
            VStack(alignment: .leading, spacing: spacingSmall) {
                Text("Cast")
                    .font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: spacingMedium) {
                        ForEach(cast) { member in
                            CastMemberCard(member: member)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }

    @ViewBuilder
    private var recommendationsSection: some View {
        let movies = details.recommendations.results
        if !movies.isEmpty {
            VStack(alignment: .leading, spacing: spacingSmall) {
                Text("More Like This")
                    .font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: spacingMedium) {
                        ForEach(movies) { movie in
                            NavigationLink(value: movie) {
                                MovieCardView(movie: movie)
                                    .frame(width: recommendationCardWidth)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }
}

private struct CastMemberCard: View {
    let member: CastMember

    var body: some View {
        VStack(alignment: .leading, spacing: spacingExtraSmall) {
            portrait
                .frame(width: castPortraitSize, height: castPortraitSize)
                .clipShape(Circle())
            Text(member.name)
                .font(.caption.weight(.semibold))
                .lineLimit(2)
            Text(member.character)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(width: castPortraitSize, alignment: .leading)
    }

    @ViewBuilder
    private var portrait: some View {
        if let url = profileURL(member) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image
                        .resizable()
                        .scaledToFill()
                } else {
                    portraitPlaceholder
                }
            }
        } else {
            portraitPlaceholder
        }
    }

    private var portraitPlaceholder: some View {
        Image(systemName: "person.fill")
            .resizable()
            .scaledToFit()
            .padding(spacingLarge)
            .foregroundStyle(.secondary)
            .background(.quaternary)
    }
}

private struct WatchProvidersSection: View {
    let countryProviders: CountryWatchProviders

    @ViewBuilder
    var body: some View {
        if hasWatchProviders(countryProviders) {
            VStack(alignment: .leading, spacing: spacingSmall) {
                Text("Where to Watch")
                    .font(.headline)
                providerRow(title: "Stream", providers: countryProviders.flatrate)
                providerRow(title: "Rent", providers: countryProviders.rent)
                providerRow(title: "Buy", providers: countryProviders.buy)
                Text("Streaming data from JustWatch")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func providerRow(title: String, providers: [WatchProvider]?) -> some View {
        if let providers, !providers.isEmpty {
            VStack(alignment: .leading, spacing: spacingExtraSmall) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: spacingMedium) {
                        ForEach(providers) { provider in
                            ProviderCard(provider: provider)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }
}

private struct ProviderCard: View {
    let provider: WatchProvider

    var body: some View {
        HStack(spacing: spacingSmall) {
            if let url = logoURL(provider) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFit()
                    } else {
                        providerPlaceholder
                    }
                }
                .frame(width: providerLogoSize, height: providerLogoSize)
                .clipShape(RoundedRectangle(cornerRadius: thumbnailCornerRadius))
            } else {
                providerPlaceholder
                    .frame(width: providerLogoSize, height: providerLogoSize)
            }
            Text(provider.providerName)
                .font(.caption)
                .lineLimit(2)
        }
        .frame(maxWidth: 180, alignment: .leading)
    }

    private var providerPlaceholder: some View {
        Image(systemName: "play.rectangle")
            .foregroundStyle(.secondary)
            .frame(width: providerLogoSize, height: providerLogoSize)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: thumbnailCornerRadius))
    }
}

#Preview {
    MovieDetailSections(details: emptyMovieDetails)
        .padding()
}
